#!/usr/bin/env bash
# Obtains from AgroPortal the O'FAIRe assessments of the ontologies selected in
# ../agroportal_iris_<date>.csv and converts them into OQUO-compliant RDF.
#
# Usage: ./evaluate.sh [agroportal_iris_<date>.csv]
#   By default, the most recent agroportal_iris_<date>.csv of AGROPORTAL_FAIR/, created by
#   ../selectOntologiesFromAgroportal.py. Only the ontologies with selected=true are assessed.
#
# AgroPortal assesses its ontologies with its own deployment of O'FAIRe, which always assesses
# the latest submission of an ontology. The results are kept only if the version IRI that
# O'FAIRe reports for the submission it assessed (F1Q4) is the one selected. Each ontology is
# identified in the OQUO-compliant results by that version IRI, the same one assessed by FOOPS!.
#
# Requires the converter and the instance creator to be running:
#   cd services && docker compose up -d --build --wait to-oquo-converter
#
# Environment variables:
#   SKIP_ASSESSMENT=1      do not download the assessments: only convert the results already in
#                          source_results/ (the conversion of the published results)
#   OFAIRE_AGENT_VERSION   version of O'FAIRe to which the results are attributed. Empty by
#                          default: AgroPortal does not report it, so the results are attributed
#                          to the agent of O'FAIRe.
#
# Outputs:
#   source_results/<acronym>.json           O'FAIRe results, as returned by AgroPortal
#   source_results/downloads.csv            for each ontology: time of the download, result,
#                                           version IRI assessed by O'FAIRe and sha256 of the file
#   source_results/environment.txt          date, list of ontologies and O'FAIRe service
#   source_results/errors/<acronym>.txt     response of the service, when it could not be used
#   oquo_compliant_results/oquo_model.ttl   results as OQUO-compliant RDF, with the module
#                                           oquo-ofaire and the converted values
#   oquo_compliant_results/conversion.txt   date, inputs and images of the conversion
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
SERVICES="$ROOT/services"
MODULE="$ROOT/FAIR/OFAIRE/oquo_module/oquo-ofaire.owl"

OFAIRE_URL="${OFAIRE_URL:-https://services.agroportal.eu/ofaire/}"
SOURCE_RESULTS="$HERE/source_results"
OQUO_RESULTS="$HERE/oquo_compliant_results"
DOWNLOADS="$SOURCE_RESULTS/downloads.csv"
SKIP_ASSESSMENT="${SKIP_ASSESSMENT:-0}"
OFAIRE_AGENT_VERSION="${OFAIRE_AGENT_VERSION:-}"

# Port published by the converter (services/.env), with its default value
env_value() {
  grep -E "^$1=" "$SERVICES/.env" 2>/dev/null | cut -d= -f2 || true
}
CONVERTER_PORT="$(env_value TO_OQUO_CONVERTER_PORT)"; CONVERTER_PORT="${CONVERTER_PORT:-8001}"

# List of ontologies: the one given, or the most recent one
if [[ $# -ge 1 ]]; then
  IRIS_CSV="$1"
else
  IRIS_CSV="$(ls -1 "$HERE"/../agroportal_iris_*.csv 2>/dev/null | sort | tail -1 || true)"
fi
[[ -f "$IRIS_CSV" ]] || { echo "[!] No agroportal_iris_<date>.csv: run ../selectOntologiesFromAgroportal.py first" >&2; exit 1; }
IRIS_CSV="$(cd "$(dirname "$IRIS_CSV")" && pwd)/$(basename "$IRIS_CSV")"

mkdir -p "$SOURCE_RESULTS" "$OQUO_RESULTS"
SELECTION="$(mktemp)"; BATCH="$(mktemp)"
trap 'rm -f "$SELECTION" "$BATCH"' EXIT

# Selected ontologies (tab-separated: acronym, version IRI)
python3 - "$IRIS_CSV" >"$SELECTION" <<'PY'
import csv, sys
with open(sys.argv[1], newline="", encoding="utf-8") as f:
    for r in csv.DictReader(f):
        if r.get("selected") == "true":
            print(f"{r['acronym']}\t{r['versionIRI']}")
PY
N_SELECTED="$(wc -l <"$SELECTION" | tr -d ' ')"
[[ "$N_SELECTED" -gt 0 ]] || { echo "[!] No ontology selected in $(basename "$IRIS_CSV")" >&2; exit 1; }
echo "[+] $N_SELECTED ontologies selected in $(basename "$IRIS_CSV")"

# --- 1. O'FAIRe assessments ---------------------------------------------------------------
if [[ "$SKIP_ASSESSMENT" != "1" ]]; then
  echo "acronym,versionIRI,downloaded,status,detail,assessed_versionIRI,sha256" >"$DOWNLOADS"
  rm -rf "$SOURCE_RESULTS/errors"
  n=0
  while IFS=$'\t' read -r acronym iri; do
    n=$((n + 1))
    downloaded="$(date -u +%Y-%m-%dT%H:%M:%S+00:00)"
    # Downloads the assessment, checks it and saves it as UTF-8 JSON. Prints the result, the
    # detail of an error and the version IRI assessed, separated by the unit separator (\x1f).
    result="$(python3 - "$OFAIRE_URL" "$acronym" "$iri" "$SOURCE_RESULTS" <<'PY'
import hashlib, json, sys, time, urllib.error, urllib.parse, urllib.request
from pathlib import Path

url, acronym, iri, results = sys.argv[1], sys.argv[2], sys.argv[3], Path(sys.argv[4])
name = urllib.parse.quote(acronym, safe="")
request = urllib.request.Request(
    url + "?" + urllib.parse.urlencode({"portal": "agroportal", "ontologies": acronym}),
    headers={"User-Agent": "agroportal-version-iri-check/1.0 (python-requests)",
             "Accept": "application/json"})

def decode(body):
    """The service does not always answer in UTF-8: try the usual encodings."""
    for encoding in ("utf-8-sig", "cp1252", "latin-1"):
        try:
            return json.loads(body.decode(encoding))
        except (UnicodeDecodeError, ValueError):
            continue
    return None

def end(status, detail="", assessed=""):
    print(f"{status}\x1f{detail}\x1f{assessed}")
    sys.exit()

body, error = b"", ""
for attempt in range(1, 4):
    try:
        with urllib.request.urlopen(request, timeout=600) as response:
            body = response.read()
        data = decode(body)
        if data is not None:
            break
        error = "not JSON"
    except urllib.error.HTTPError as e:
        body, error = e.read(), f"HTTP {e.code}"
    except Exception as e:  # timeouts, connection errors
        body, error = b"", type(e).__name__
    time.sleep(10 * attempt)
else:
    # Keep the last response, to see what the service returned
    errors = results / "errors"
    errors.mkdir(exist_ok=True)
    (errors / f"{name}.txt").write_bytes(body)
    start = body[:80].decode("utf-8", "replace").replace("\n", " ").replace(",", " ")
    end("error", f"{error}: {start}" if start else error)

assessment = data.get("ontologies", {}).get(acronym) if isinstance(data, dict) else None
if not isinstance(data, dict) or not data.get("status", {}).get("success") or not assessment:
    end("error", "no results")
assessed = (assessment.get("Findable", {}).get("F1", {}).get("results", {})
            .get("F1Q4", {}).get("properties", {}).get("owl:versionIRI", ""))
if assessed != iri:
    end("error", "another version assessed", assessed)
(results / f"{name}.json").write_text(json.dumps(data, ensure_ascii=False, indent=2), encoding="utf-8")
end("ok", "", assessed)
PY
)"
    IFS=$'\x1f' read -r status detail assessed_iri <<<"$result"
    file="$SOURCE_RESULTS/$(python3 -c 'import sys, urllib.parse; print(urllib.parse.quote(sys.argv[1], safe=""))' "$acronym").json"
    if [[ "$status" == "ok" ]]; then
      sha256="$(sha256sum "$file" | cut -d' ' -f1)"
    else
      rm -f "$file"; sha256=""
    fi
    echo "$acronym,$iri,$downloaded,$status,$detail,$assessed_iri,$sha256" >>"$DOWNLOADS"
    echo "[$n/$N_SELECTED] $acronym: $status${detail:+ ($detail)}"
  done <"$SELECTION"

  {
    echo "date: $(date -u +%Y-%m-%dT%H:%M:%SZ)"
    echo "ontology list: $(basename "$IRIS_CSV") (sha256 $(sha256sum "$IRIS_CSV" | cut -d' ' -f1))"
    echo "ontologies selected: $N_SELECTED"
    echo "O'FAIRe service: $OFAIRE_URL (portal=agroportal)"
    echo "O'FAIRe version: ${OFAIRE_AGENT_VERSION:-not reported by AgroPortal}"
  } >"$SOURCE_RESULTS/environment.txt"
  echo "[+] O'FAIRe results saved in $SOURCE_RESULTS"
fi

# --- 2. Conversion ------------------------------------------------------------------------
[[ -f "$DOWNLOADS" ]] || { echo "[!] No $DOWNLOADS: run without SKIP_ASSESSMENT first" >&2; exit 1; }

N_ASSESSMENTS="$(python3 - "$SELECTION" "$DOWNLOADS" "$SOURCE_RESULTS" "$OFAIRE_AGENT_VERSION" "$BATCH" "$MODULE" <<'PY'
import collections, csv, json, re, sys
from pathlib import Path
from urllib.parse import quote

selection, downloads_csv, results, agent_version, batch_path, module = sys.argv[1:]
selected = dict(line.rstrip("\n").split("\t") for line in open(selection, encoding="utf-8") if line.strip())
with open(downloads_csv, newline="", encoding="utf-8") as f:
    downloads = {r["acronym"]: r for r in csv.DictReader(f)}

def log(message):
    print(message, file=sys.stderr)

assessments, skipped = [], []
for acronym, iri in selected.items():
    row = downloads.get(acronym)
    path = Path(results) / f"{quote(acronym, safe='')}.json"
    if not row or row["status"] != "ok" or not path.exists():
        skipped.append(f"{acronym} ({row['detail'] if row else 'not downloaded'})")
        continue
    data = json.loads(path.read_text(encoding="utf-8"))
    assessments.append({"ontologyIRI": iri, "timestamp": row["downloaded"], "results": data})

# Questions of the current O'FAIRe of AgroPortal that the module oquo-ofaire does not define:
# their values would have no metric, scale or conversion in the module
if Path(module).exists():
    known = set(re.findall(r"oquo-ofaire#(\w+)Metric\b", Path(module).read_text(encoding="utf-8")))
    unknown = collections.Counter()
    for a in assessments:
        assessment = next(iter(a["results"]["ontologies"].values()))
        for category in ("Findable", "Accessible", "Interoperable", "Reusable"):
            for principle in assessment.get(category, {}).values():
                if isinstance(principle, dict):
                    for qid in principle.get("results", {}):
                        if qid.replace(".", "_") not in known:
                            unknown[qid] += 1
    if unknown:
        log(f"[!] Questions not defined in oquo-ofaire: {', '.join(sorted(unknown))}")
else:
    log(f"[!] {module} not found: questions not checked against the module")

Path(batch_path).write_text(json.dumps({"assessments": assessments, "agentVersion": agent_version or None},
                                       ensure_ascii=False), encoding="utf-8")
log(f"    {len(assessments)} with O'FAIRe results, converted")
if skipped:
    log(f"    {len(skipped)} without results: {', '.join(skipped)}")
print(len(assessments))
PY
)"
[[ "$N_ASSESSMENTS" -gt 0 ]] || { echo "[!] No O'FAIRe results to convert" >&2; exit 1; }

echo "[+] Converting $N_ASSESSMENTS assessments into OQUO-compliant RDF"
curl -fsS -X POST "http://localhost:$CONVERTER_PORT/ofaireBatchToOquoModel" \
     -H "Content-Type: application/json" \
     --data-binary @"$BATCH" \
     -o "$OQUO_RESULTS/oquo_model.ttl"
echo "[+] OQUO-compliant results saved in $OQUO_RESULTS/oquo_model.ttl"

{
  echo "date: $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  echo "ontology list: $(basename "$IRIS_CSV") (sha256 $(sha256sum "$IRIS_CSV" | cut -d' ' -f1))"
  echo "O'FAIRe results: $N_ASSESSMENTS ontologies converted; sha256 of all the result files:"
  (cd "$SOURCE_RESULTS" && sha256sum -- *.json | sed 's/^/  /')
  echo "O'FAIRe version: ${OFAIRE_AGENT_VERSION:-not reported by AgroPortal}"
  echo "images:"
  (cd "$SERVICES" && docker compose config --images) | sort -u | while read -r image; do
    digest="$(docker image inspect --format '{{range .RepoDigests}}{{.}} {{end}}' "$image" 2>/dev/null | awk '{print $1}')"
    echo "  $image -> ${digest:-built locally}"
  done
} >"$OQUO_RESULTS/conversion.txt"
echo "[+] Conversion details saved in $OQUO_RESULTS/conversion.txt"
