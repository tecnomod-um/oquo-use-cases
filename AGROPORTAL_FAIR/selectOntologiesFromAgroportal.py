#!/usr/bin/env python3
"""Select the AgroPortal ontologies of the use case: those whose version IRI returns an OWL
ontology that both FOOPS! and O'FAIRe can assess.

An ontology is selected if:
  - its latest submission in AgroPortal declares a version IRI;
  - the version IRI returns an OWL ontology (requested as the OWL API does);
  - the content is not larger than 50 MB, the largest file that FOOPS! 0.4.0 assesses;
  - no other ontology of AgroPortal declares the same version IRI (otherwise the results of
    both, identified by the version IRI, would describe the same subject).

Requirements:  pip install -r requirements.txt
Usage:         AGROPORTAL_API_KEY=<your key> python3 selectOntologiesFromAgroportal.py

Outputs (in this folder):
  agroportal_submissions_<date>.json   submissions as returned by the AgroPortal API
  agroportal_iris_<date>.csv           one row per ontology: version IRI, whether it returns an
                                       OWL ontology, size and sha256 of its content, and whether
                                       the ontology is selected, and why not
  agroportal_environment_<date>.txt    date, services and versions used
The O'FAIRe and FOOPS! assessments of the selected ontologies are obtained by the evaluate.sh
scripts of the OFAIRE and FOOPS folders.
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
from xml.etree import ElementTree

import requests
from rdflib import Graph
from rdflib.namespace import OWL, RDF

API_KEY = os.environ.get("AGROPORTAL_API_KEY")  # personal key: never in the code
API_URL = "https://data.agroportal.eu/submissions"
HERE = Path(__file__).resolve().parent
TODAY = datetime.datetime.now(datetime.timezone.utc).strftime('%Y%m%d')
CSV_FILE = HERE / f"agroportal_iris_{TODAY}.csv"
SUBMISSIONS_FILE = HERE / f"agroportal_submissions_{TODAY}.json"
ENVIRONMENT_FILE = HERE / f"agroportal_environment_{TODAY}.txt"

WORKERS = 8                   # version IRIs checked in parallel
TIMEOUT = (60, 60)            # seconds: connect, wait between data
MAX_SECONDS = 600             # maximum download time per ontology
MAX_BYTES = 52428800          # 50 MB: largest file assessed by FOOPS! 0.4.0 (MAX_ONTOLOGY_SIZE)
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
    """Return (resolvable, detail, size in bytes and sha256 of the content returned)."""
    if not iri:
        return False, "no version IRI", "", ""
    if not re.match(r"https?://", iri, re.I):
        return False, "not an http(s) IRI", "", ""

    fd, tmp = tempfile.mkstemp(suffix=".owl")
    try:
        with os.fdopen(fd, "wb") as f, get_with_retries(
            iri, stream=True,
            headers={"Accept": OWLAPI_ACCEPT, "User-Agent": USER_AGENT},
        ) as r:
            if r.status_code != 200:
                return False, f"HTTP {r.status_code}", "", ""
            content_type = r.headers.get("Content-Type", "").split(";")[0].strip().lower()
            start, size, sha256 = time.monotonic(), 0, hashlib.sha256()
            for chunk in r.iter_content(1 << 16):
                f.write(chunk)
                sha256.update(chunk)
                size += len(chunk)
                if size > MAX_BYTES:
                    return False, "not checked: larger than 50 MB", f">{MAX_BYTES}", ""
                if time.monotonic() - start > MAX_SECONDS:
                    return False, "not checked: download longer than MAX_SECONDS", "", ""
        fmt = owl_format(tmp, content_type)
        if fmt:
            return True, fmt, str(size), sha256.hexdigest()
        return False, f"not OWL (Content-Type: {content_type or 'unknown'})", str(size), sha256.hexdigest()
    except Exception as e:  # one problematic IRI must not stop the rest
        return False, f"error: {type(e).__name__}", "", ""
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


def main():
    started = now()
    submissions = get_submissions()
    # Snapshot of the list, so that the selection of ontologies can be checked later
    SUBMISSIONS_FILE.write_text(json.dumps(submissions, ensure_ascii=False, indent=2), encoding="utf-8")
    iris = sorted({s["versionIRI"] for s in submissions if s.get("versionIRI")})
    print(f"{len(submissions)} ontologies, {len(iris)} distinct version IRIs")

    checks = check_all(iris)
    checks[None] = check_version_iri(None)

    # Version IRIs that return an OWL ontology and are declared by several ontologies
    owners = {}
    for s in submissions:
        if checks[s.get("versionIRI") or None][0]:
            owners.setdefault(s["versionIRI"], []).append(s["ontology"]["acronym"])

    selected = 0
    with CSV_FILE.open("w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow(["acronym", "submission", "URI", "versionIRI", "version",
                    "version IRI resolvable", "detail", "bytes", "sha256", "selected", "reason"])
        for s in submissions:
            acronym = s["ontology"]["acronym"]
            ok, detail, size, sha256 = checks[s.get("versionIRI") or None]
            others = [a for a in owners.get(s.get("versionIRI"), []) if a != acronym]
            if not ok:
                reason = detail
            elif others:
                reason = f"version IRI shared with {' '.join(others)}"
            else:
                reason = ""
            selected += not reason
            w.writerow([acronym, s["submissionId"], s.get("URI"), s.get("versionIRI"),
                        s.get("version"), str(ok).lower(), detail, size, sha256,
                        str(not reason).lower(), reason])

    versions = {p: importlib.metadata.version(p) for p in ("requests", "rdflib")}
    ENVIRONMENT_FILE.write_text(
        f"started: {started}\nfinished: {now()}\n"
        f"AgroPortal API: {API_URL}\n"
        f"ontologies: {len(submissions)}, selected: {selected}\n"
        f"maximum size: {MAX_BYTES} bytes\n"
        f"python: {sys.version.split()[0]}, "
        + ", ".join(f"{p} {v}" for p, v in versions.items()) + "\n",
        encoding="utf-8")
    print(f"\n{selected} ontologies selected -> {CSV_FILE.name}")


if __name__ == "__main__":
    main()
