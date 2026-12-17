#!/usr/bin/env bash
# Assesses with FOOPS! the AgroPortal ontologies selected in ../agroportal_iris_<date>.csv,
# by their version IRIs, and converts the results into OQUO-compliant RDF.
#
# Usage: ./evaluate.sh [agroportal_iris_<date>.csv]
#   By default, the most recent agroportal_iris_<date>.csv of AGROPORTAL_FAIR/, created by
#   ../selectOntologiesFromAgroportal.py. Only the ontologies with selected=true are assessed:
#   the same ones whose O'FAIRe assessments are obtained in ../OFAIRE.
#
# Requires the services to be running:
#   cd services && docker compose up -d --build --wait foops to-oquo-converter
#
# Environment variables:
#   SKIP_ASSESSMENT=1   do not assess the ontologies: only convert the results already in
#                       source_results/ (the conversion of the published results)
#   FOOPS_TIMEOUT       maximum time of each assessment, in seconds (default 1800)
#
# Outputs:
#   source_results/<acronym>.json           FOOPS! results, as returned by the service
#   source_results/assessments.csv          for each ontology: time of the assessment, result
#                                           (and the error returned by FOOPS!, if any), size of
#                                           the content of its version IRI, and whether it is
#                                           still the one recorded in the list (sha256)
#
# FOOPS! 0.4.0 does not assess ontologies larger than 50 MB (a limit fixed in its code). The
# selection already excludes them; if FOOPS! receives a larger file (e.g. in another format),
# it is recorded with the error returned by FOOPS!.
#   source_results/environment.txt          date, list of ontologies and FOOPS! image
#   oquo_compliant_results/oquo_model.ttl   results as OQUO-compliant RDF, with the oquo-foops
#                                           module and the converted values
#   oquo_compliant_results/conversion.txt   date, inputs and images of the conversion
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
SERVICES="$ROOT/services"

SOURCE_RESULTS="$HERE/source_results"
OQUO_RESULTS="$HERE/oquo_compliant_results"
ASSESSMENTS="$SOURCE_RESULTS/assessments.csv"
SKIP_ASSESSMENT="${SKIP_ASSESSMENT:-0}"
FOOPS_TIMEOUT="${FOOPS_TIMEOUT:-1800}"

# Same Accept header as the OWL API, used to check the version IRIs in the list
OWLAPI_ACCEPT="application/rdf+xml, application/xml; q=0.7, text/xml; q=0.6, text/plain; q=0.1, */*; q=0.09"

# Ports published by the services (services/.env), with their default values
env_value() {
  grep -E "^$1=" "$SERVICES/.env" 2>/dev/null | cut -d= -f2 || true
}
FOOPS_PORT="$(env_value FOOPS_PORT)"; FOOPS_PORT="${FOOPS_PORT:-8002}"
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

# Selected ontologies (tab-separated: acronym, version IRI, sha256 of its content when the
# list was made)
python3 - "$IRIS_CSV" >"$SELECTION" <<'PY'
import csv, sys
with open(sys.argv[1], newline="", encoding="utf-8") as f:
    for r in csv.DictReader(f):
        if r.get("selected") == "true":
            print(f"{r['acronym']}\t{r['versionIRI']}\t{r.get('sha256', '')}")
PY
N_SELECTED="$(wc -l <"$SELECTION" | tr -d ' ')"
[[ "$N_SELECTED" -gt 0 ]] || { echo "[!] No ontology selected in $(basename "$IRIS_CSV")" >&2; exit 1; }
echo "[+] $N_SELECTED ontologies selected in $(basename "$IRIS_CSV")"

# --- 1. Assessment ------------------------------------------------------------------------
if [[ "$SKIP_ASSESSMENT" != "1" ]]; then
  echo "acronym,versionIRI,assessed,status,detail,resource_found,bytes,sha256,same_content" >"$ASSESSMENTS"
  n=0
  while IFS=$'\t' read -r acronym iri listed_sha256; do
    n=$((n + 1))
    file="$SOURCE_RESULTS/$(python3 -c 'import sys, urllib.parse; print(urllib.parse.quote(sys.argv[1], safe=""))' "$acronym").json"

    # Content of the version IRI now, compared with the one recorded in the list
    content="$(mktemp)"
    if curl -fsSL --max-time 600 -H "Accept: $OWLAPI_ACCEPT" "$iri" -o "$content" 2>/dev/null; then
      sha256="$(sha256sum "$content" | cut -d' ' -f1)"
      bytes="$(wc -c <"$content" | tr -d ' ')"
    else
      sha256=""; bytes=""
    fi
    rm -f "$content"
    if [[ -z "$sha256" || -z "$listed_sha256" ]]; then
      same="unknown"
    elif [[ "$sha256" == "$listed_sha256" ]]; then
      same="true"
    else
      same="false"
    fi

    assessed="$(date -u +%Y-%m-%dT%H:%M:%S+00:00)"
    http_code="$(curl -sS --max-time "$FOOPS_TIMEOUT" -X POST "http://localhost:$FOOPS_PORT/assessOntology" \
                   -H "Content-Type: application/json;charset=UTF-8" \
                   -d "$(python3 -c 'import json, sys; print(json.dumps({"ontologyUri": sys.argv[1]}))' "$iri")" \
                   -o "$file.tmp" -w '%{http_code}' 2>/dev/null || true)"
    found=""; detail=""
    if [[ "$http_code" == "200" ]] && python3 -c 'import json, sys; json.load(open(sys.argv[1]))["checks"]' "$file.tmp" 2>/dev/null; then
      mv "$file.tmp" "$file"
      status="ok"
      found="$(python3 -c 'import json, sys; print(json.load(open(sys.argv[1])).get("resource_found", ""))' "$file")"
    else
      status="error"
      # Message returned by FOOPS!, on one line and without commas or quotes (CSV)
      detail="HTTP ${http_code:-000}: $(head -c 300 "$file.tmp" 2>/dev/null | tr '\n\r,"' '    ' | sed 's/  */ /g')"
      rm -f "$file.tmp" "$file"
    fi
    echo "$acronym,$iri,$assessed,$status,$detail,$found,$bytes,$sha256,$same" >>"$ASSESSMENTS"
    echo "[$n/$N_SELECTED] $acronym: $status${found:+ ($found)}${detail:+ ($detail)}, ${bytes:-?} bytes, same content: $same"
  done <"$SELECTION"

  {
    echo "date: $(date -u +%Y-%m-%dT%H:%M:%SZ)"
    echo "ontology list: $(basename "$IRIS_CSV") (sha256 $(sha256sum "$IRIS_CSV" | cut -d' ' -f1))"
    echo "ontologies selected: $N_SELECTED"
    echo "FOOPS! service: http://localhost:$FOOPS_PORT/assessOntology"
    echo "images:"
    (cd "$SERVICES" && docker compose config --images) | sort -u | while read -r image; do
      digest="$(docker image inspect --format '{{range .RepoDigests}}{{.}} {{end}}' "$image" 2>/dev/null | awk '{print $1}')"
      echo "  $image -> ${digest:-built locally}"
    done
  } >"$SOURCE_RESULTS/environment.txt"
  echo "[+] FOOPS! results saved in $SOURCE_RESULTS"
fi

# --- 2. Conversion ------------------------------------------------------------------------
[[ -f "$ASSESSMENTS" ]] || { echo "[!] No $ASSESSMENTS: run without SKIP_ASSESSMENT first" >&2; exit 1; }

N_ASSESSMENTS="$(python3 - "$SELECTION" "$ASSESSMENTS" "$SOURCE_RESULTS" "$BATCH" <<'PY'
import csv, json, sys
from pathlib import Path
from urllib.parse import quote

selection, assessments_csv, results, batch_path = sys.argv[1:]
selected = {line.split("\t")[0]: line.split("\t")[1] for line in open(selection, encoding="utf-8") if line.strip()}
with open(assessments_csv, newline="", encoding="utf-8") as f:
    assessed = {r["acronym"]: r for r in csv.DictReader(f)}

assessments, skipped, changed = [], [], []
for acronym, iri in selected.items():
    row = assessed.get(acronym)
    path = Path(results) / f"{quote(acronym, safe='')}.json"
    if not row or row["status"] != "ok" or not path.exists():
        skipped.append(acronym)
        continue
    data = json.loads(path.read_text(encoding="utf-8"))
    if not data.get("checks"):
        skipped.append(acronym)
        continue
    if row["same_content"] == "false":
        changed.append(acronym)
    assessments.append({"ontologyIRI": iri, "timestamp": row["assessed"], "results": data})

Path(batch_path).write_text(json.dumps({"assessments": assessments}, ensure_ascii=False), encoding="utf-8")
print(f"    {len(assessments)} with FOOPS! results, converted", file=sys.stderr)
if skipped:
    print(f"    {len(skipped)} without results: {', '.join(skipped)}", file=sys.stderr)
if changed:
    print(f"[!] {len(changed)} whose version IRI returned a content different from the one in the list: "
          f"{', '.join(changed)}", file=sys.stderr)
print(len(assessments))
PY
)"
[[ "$N_ASSESSMENTS" -gt 0 ]] || { echo "[!] No FOOPS! results to convert" >&2; exit 1; }

echo "[+] Converting $N_ASSESSMENTS assessments into OQUO-compliant RDF"
curl -fsS -X POST "http://localhost:$CONVERTER_PORT/foopsBatchToOquoModel" \
     -H "Content-Type: application/json" \
     --data-binary @"$BATCH" \
     -o "$OQUO_RESULTS/oquo_model.ttl"
echo "[+] OQUO-compliant results saved in $OQUO_RESULTS/oquo_model.ttl"

{
  echo "date: $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  echo "ontology list: $(basename "$IRIS_CSV") (sha256 $(sha256sum "$IRIS_CSV" | cut -d' ' -f1))"
  echo "FOOPS! results: $N_ASSESSMENTS ontologies converted; sha256 of all the result files:"
  (cd "$SOURCE_RESULTS" && sha256sum -- *.json | sed 's/^/  /')
  echo "images:"
  (cd "$SERVICES" && docker compose config --images) | sort -u | while read -r image; do
    digest="$(docker image inspect --format '{{range .RepoDigests}}{{.}} {{end}}' "$image" 2>/dev/null | awk '{print $1}')"
    echo "  $image -> ${digest:-built locally}"
  done
} >"$OQUO_RESULTS/conversion.txt"
echo "[+] Conversion details saved in $OQUO_RESULTS/conversion.txt"
