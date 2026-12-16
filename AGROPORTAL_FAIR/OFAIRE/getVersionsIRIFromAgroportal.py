#!/usr/bin/env python3
"""List the version IRIs in AgroPortal, check which ones return an OWL ontology,
and download the O'FAIRe results for those ontologies.

Requirements:  pip install -r requirements.txt
Usage:         AGROPORTAL_API_KEY=<your key> python3 getVersionsIRIFromAgroportal.py

Outputs (in this folder):
  agroportal_submissions_<date>.json  submissions as returned by the AgroPortal API
  agroportal_iris_<date>.csv          version IRIs, whether they resolve to an OWL ontology,
                                      and the sha256 of the content they returned
  source_results/<acronym>.json       O'FAIRe results, as returned by AgroPortal
  source_results/downloads.csv        time of each download and submission assessed
  source_results/environment.txt      date, services and versions used
"""
import csv
import datetime
import hashlib
import importlib.metadata
import json
import os
import re
import sys
import tempfile
import time
from concurrent.futures import ThreadPoolExecutor, as_completed
from pathlib import Path
from urllib.parse import quote
from xml.etree import ElementTree

import requests
from rdflib import Graph
from rdflib.namespace import OWL, RDF

API_KEY = os.environ.get("AGROPORTAL_API_KEY")  # personal key: never in the code
API_URL = "https://data.agroportal.eu/submissions"
OFAIRE_URL = "https://services.agroportal.eu/ofaire/"
HERE = Path(__file__).resolve().parent
TODAY = datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%d')
CSV_FILE = HERE / f"agroportal_iris_{TODAY}.csv"
SUBMISSIONS_FILE = HERE / f"agroportal_submissions_{TODAY}.json"
RESULTS_DIR = HERE / "source_results"

WORKERS = 8                   # version IRIs checked in parallel
TIMEOUT = (60, 60)            # seconds: connect, wait between data
MAX_SECONDS = 600             # maximum download time per ontology
MAX_BYTES = 5 * (1024 ** 3)   # maximum size per ontology (5 GB)
ATTEMPTS = 3                  # attempts on timeouts, 429 and 5xx

USER_AGENT = "agroportal-version-iri-check/1.0 (python-requests)"
# Same Accept header as OWL API, the library used by Protégé
OWLAPI_ACCEPT = ("application/rdf+xml, application/xml; q=0.7, text/xml; q=0.6, "
                 "text/plain; q=0.1, */*; q=0.09")

OWL_NS = "{http://www.w3.org/2002/07/owl#}"
RDF_NS = "{http://www.w3.org/1999/02/22-rdf-syntax-ns#}"


def get_with_retries(url, **kwargs):
    """GET with retries on transient errors."""
    kwargs.setdefault("timeout", TIMEOUT)
    for attempt in range(1, ATTEMPTS + 1):
        last = attempt == ATTEMPTS
        try:
            r = requests.get(url, **kwargs)
            if last or (r.status_code != 429 and r.status_code < 500):
                return r
            r.close()
        except (requests.ConnectionError, requests.Timeout):
            if last:
                raise
        time.sleep(2 ** attempt)


# --- 1. Ontology list ---------------------------------------------------------

def now():
    return datetime.datetime.now(datetime.timezone.utc).isoformat(timespec="seconds")


def get_submissions():
    if not API_KEY:
        sys.exit("Set the environment variable AGROPORTAL_API_KEY with your AgroPortal API key")
    r = get_with_retries(
        API_URL,
        params={
            "display": "ontology,submissionId,URI,versionIRI,version",
            "include_status": "RDF",
            "display_links": "false",
            "display_context": "false",
        },
        headers={"Authorization": f"apikey token={API_KEY}"},
        timeout=(10, 300),
        allow_redirects=False,
    )
    r.raise_for_status()
    if r.status_code != 200:
        sys.exit(f"Unexpected response from AgroPortal: HTTP {r.status_code} "
                 f"-> {r.headers.get('Location')}")
    return sorted(r.json(), key=lambda s: s["ontology"]["acronym"])


def latest_submissions():
    """Submission id of each ontology, as AgroPortal reports it now."""
    return {s["ontology"]["acronym"]: str(s["submissionId"]) for s in get_submissions()}


# --- 2. Version IRI check -----------------------------------------------------

def xml_format(path):
    """OWL format of an XML file, or None. Reads it all to validate the XML."""
    found = root = None
    for event, el in ElementTree.iterparse(path, events=("start", "end")):
        if event == "end":
            root.clear()  # free memory on large files
            continue
        if root is None:
            root = el
            if el.tag == OWL_NS + "Ontology":
                found = "OWL/XML"
        elif not found and root.tag == RDF_NS + "RDF" and (
            el.tag == OWL_NS + "Ontology"
            or (el.tag == RDF_NS + "type"
                and el.get(RDF_NS + "resource") == str(OWL.Ontology))
        ):
            found = "RDF/XML"
    return found


def owl_format(path, content_type):
    """Return the format if the file contains an OWL ontology, or None."""
    with open(path, "rb") as f:
        head = f.read(65536).decode("utf-8", errors="replace").lstrip("﻿ \t\r\n")

    if re.search(r"<!doctype html|<html[\s>]", head[:2000], re.I):
        return None
    if head.startswith("<?xml") or re.match(r"<(!--|!DOCTYPE|[\w.-]+:?[\w.-]*[\s>])", head):
        try:
            return xml_format(path)
        except ElementTree.ParseError:
            return None

    # Syntaxes rdflib cannot read: recognised by their header
    body = re.sub(r"^\s*#.*$", "", head, flags=re.M)
    if re.search(r"^\s*Ontology\s*\(", body, re.M):
        return "OWL Functional"
    if re.search(r"^\s*Ontology:", body, re.M):
        return "Manchester"
    if re.match(r"\s*format-version:", body):
        return "OBO"

    is_json = "json" in content_type or head[:1] in "{["
    fmt, name = ("json-ld", "JSON-LD") if is_json else ("turtle", "Turtle")
    try:
        graph = Graph().parse(path, format=fmt)
    except Exception:  # rdflib raises very different exceptions per format
        return None
    return name if (None, RDF.type, OWL.Ontology) in graph else None


def check_version_iri(iri):
    """Return (resolvable, detail, sha256 of the content returned)."""
    if not iri:
        return False, "no version IRI", ""
    if not re.match(r"https?://", iri, re.I):
        return False, "not an http(s) IRI", ""

    fd, tmp = tempfile.mkstemp(suffix=".owl")
    try:
        with os.fdopen(fd, "wb") as f, get_with_retries(
            iri, stream=True,
            headers={"Accept": OWLAPI_ACCEPT, "User-Agent": USER_AGENT},
        ) as r:
            if r.status_code != 200:
                return False, f"HTTP {r.status_code}", ""
            content_type = r.headers.get("Content-Type", "").split(";")[0].strip().lower()
            start, size, sha256 = time.monotonic(), 0, hashlib.sha256()
            for chunk in r.iter_content(1 << 16):
                f.write(chunk)
                sha256.update(chunk)
                size += len(chunk)
                if size > MAX_BYTES:
                    return False, "not checked: exceeds MAX_BYTES", ""
                if time.monotonic() - start > MAX_SECONDS:
                    return False, "not checked: exceeds MAX_SECONDS", ""
        fmt = owl_format(tmp, content_type)
        if fmt:
            return True, fmt, sha256.hexdigest()
        return False, f"not OWL (Content-Type: {content_type or 'unknown'})", sha256.hexdigest()
    except Exception as e:  # one problematic IRI must not stop the rest
        return False, f"error: {type(e).__name__}", ""
    finally:
        os.unlink(tmp)


def check_all(iris):
    results = {}
    with ThreadPoolExecutor(WORKERS) as pool:
        futures = {pool.submit(check_version_iri, iri): iri for iri in iris}
        for n, future in enumerate(as_completed(futures), 1):
            iri = futures[future]
            results[iri] = future.result()
            print(f"[{n}/{len(iris)}] {iri}: {results[iri][1]}")
    return results


# --- 3. O'FAIRe results -------------------------------------------------------

def download_ofaire(acronym):
    r = get_with_retries(
        OFAIRE_URL,
        params={"portal": "agroportal", "ontologies": acronym},
        headers={"User-Agent": USER_AGENT},
        timeout=(10, 300),
    )
    r.raise_for_status()
    data = r.json()
    # The service may answer 200 even if the assessment failed
    if not data.get("status", {}).get("success") or not data.get("ontologies", {}).get(acronym):
        raise ValueError("O'FAIRe returned no results")
    path = RESULTS_DIR / f"{quote(acronym, safe='')}.json"
    path.write_text(json.dumps(data, ensure_ascii=False, indent=2), encoding="utf-8")
    return hashlib.sha256(path.read_bytes()).hexdigest()


def main():
    started = now()
    submissions = get_submissions()
    # Snapshot of the list, so that the selection of ontologies can be checked later
    SUBMISSIONS_FILE.write_text(json.dumps(submissions, ensure_ascii=False, indent=2), encoding="utf-8")
    iris = sorted({s["versionIRI"] for s in submissions if s.get("versionIRI")})
    print(f"{len(submissions)} ontologies, {len(iris)} distinct version IRIs")

    checks = check_all(iris)
    checks[None] = check_version_iri(None)

    resolvable = []
    with CSV_FILE.open("w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow(["acronym", "submission", "URI", "versionIRI", "version",
                    "version IRI resolvable", "detail", "sha256"])
        for s in submissions:
            acronym = s["ontology"]["acronym"]
            ok, detail, sha256 = checks[s.get("versionIRI") or None]
            w.writerow([acronym, s["submissionId"], s.get("URI"), s.get("versionIRI"),
                        s.get("version"), str(ok).lower(), detail, sha256])
            if ok:
                resolvable.append(acronym)
    print(f"\n{len(resolvable)} ontologies with a resolvable version IRI -> {CSV_FILE}")

    RESULTS_DIR.mkdir(exist_ok=True)
    failed, downloads = [], {}
    for n, acronym in enumerate(resolvable, 1):
        try:
            sha256 = download_ofaire(acronym)
            downloads[acronym] = {"downloaded": now(), "sha256": sha256}
            print(f"[{n}/{len(resolvable)}] O'FAIRe {acronym}: ok")
        except (requests.RequestException, ValueError, OSError) as e:
            failed.append(acronym)
            print(f"[{n}/{len(resolvable)}] O'FAIRe {acronym}: {e}", file=sys.stderr)

    # O'FAIRe assesses the latest submission. If it changed during the run, the result may
    # not correspond to the version IRI listed: evaluate.sh skips those ontologies.
    latest = latest_submissions()
    submitted = {s["ontology"]["acronym"]: str(s["submissionId"]) for s in submissions}
    with (RESULTS_DIR / "downloads.csv").open("w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow(["acronym", "submission", "downloaded", "sha256"])
        for acronym, d in downloads.items():
            w.writerow([acronym, latest.get(acronym, ""), d["downloaded"], d["sha256"]])
            if latest.get(acronym) != submitted.get(acronym):
                print(f"[!] {acronym}: new submission during the run", file=sys.stderr)

    versions = {p: importlib.metadata.version(p) for p in ("requests", "rdflib")}
    (RESULTS_DIR / "environment.txt").write_text(
        f"started: {started}\nfinished: {now()}\n"
        f"AgroPortal API: {API_URL}\nO'FAIRe service: {OFAIRE_URL}\n"
        f"ontology list: {CSV_FILE.name}\n"
        f"ontologies: {len(submissions)}, with a resolvable version IRI: {len(resolvable)}, "
        f"with O'FAIRe results: {len(downloads)}\n"
        f"python: {sys.version.split()[0]}, "
        + ", ".join(f"{p} {v}" for p, v in versions.items()) + "\n",
        encoding="utf-8")

    print(f"{len(downloads)} JSON files -> {RESULTS_DIR}/")
    if failed:
        print("No O'FAIRe results for:", ", ".join(failed), file=sys.stderr)


if __name__ == "__main__":
    main()
