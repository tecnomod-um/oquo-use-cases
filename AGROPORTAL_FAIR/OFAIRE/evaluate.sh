#!/usr/bin/env bash
# Converts into OQUO-compliant RDF the O'FAIRe assessments of the AgroPortal ontologies
# downloaded by getVersionsIRIFromAgroportal.py.
#
# It does not access AgroPortal: it only reads the files in this folder, so the conversion
# can be repeated on the published results. To download new results, run
# getVersionsIRIFromAgroportal.py first.
#
# Requires the converter and the instance creator to be running:
#   cd services && docker compose up -d --wait to-oquo-converter
#
# Inputs:
#   agroportal_iris_<date>.csv       ontologies, version IRIs and whether they resolve
#                                    (the most recent one, or the file given as first argument)
#   source_results/<acronym>.json    O'FAIRe results, as returned by AgroPortal
#   source_results/downloads.csv     (optional) time of download of each result
#
# Each ontology is identified by its version IRI, the same one used to assess it with FOOPS!.
#
# Outputs:
#   oquo_compliant_results/oquo_model.ttl     results as OQUO-compliant RDF, with the module
#                                             oquo-ofaire and the converted values
#   oquo_compliant_results/conversion.txt     date, inputs and versions of the conversion
#
# Environment variables:
#   OFAIRE_AGENT_VERSION   version of O'FAIRe to which the results are attributed. Empty by
#                          default: AgroPortal does not report it, so the results are attributed
#                          to the agent of O'FAIRe.
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
SERVICES="$ROOT/services"

RESULTS="$HERE/source_results"
OQUO_RESULTS="$HERE/oquo_compliant_results"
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
  IRIS_CSV="$(ls -1 "$HERE"/agroportal_iris_*.csv 2>/dev/null | sort | tail -1 || true)"
fi
[[ -f "$IRIS_CSV" ]] || { echo "[!] No agroportal_iris_<date>.csv: run getVersionsIRIFromAgroportal.py first" >&2; exit 1; }
[[ -d "$RESULTS" ]] || { echo "[!] No $RESULTS: run getVersionsIRIFromAgroportal.py first" >&2; exit 1; }

mkdir -p "$OQUO_RESULTS"
BATCH="$(mktemp)"
trap 'rm -f "$BATCH"' EXIT

echo "[+] Preparing the O'FAIRe results listed in $(basename "$IRIS_CSV")"
# Builds the request: one assessment per ontology with a resolvable version IRI and O'FAIRe
# results. Prints a summary on stderr and the number of assessments on stdout.
MODULE="$ROOT/FAIR/OFAIRE/oquo_module/oquo-ofaire.owl"
N_ASSESSMENTS="$(python3 - "$IRIS_CSV" "$RESULTS" "$OFAIRE_AGENT_VERSION" "$BATCH" "$MODULE" <<'PY'
import collections, csv, json, re, sys
from pathlib import Path
from urllib.parse import quote

iris_csv, results, agent_version, batch_path = Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3], sys.argv[4]
module = Path(sys.argv[5])

def log(message):
    print(message, file=sys.stderr)

# Time of download of each result (downloads.csv); otherwise, the date of the list
downloads = {}
if (results / "downloads.csv").exists():
    with open(results / "downloads.csv", newline="", encoding="utf-8") as f:
        downloads = {row["acronym"]: row for row in csv.DictReader(f)}
date = re.search(r"(\d{4})(\d{2})(\d{2})", iris_csv.name)
default_timestamp = f"{date[1]}-{date[2]}-{date[3]}T00:00:00Z" if date else None

with open(iris_csv, newline="", encoding="utf-8") as f:
    rows = [r for r in csv.DictReader(f) if r["version IRI resolvable"] == "true"]

assessments, acronyms, missing, failed, timestamps_from_list = [], [], [], [], 0
for row in rows:
    acronym, version_iri = row["acronym"], row["versionIRI"]
    path = results / f"{quote(acronym, safe='')}.json"
    if not path.exists():
        missing.append(acronym)
        continue
    data = json.loads(path.read_text(encoding="utf-8"))
    if not data.get("status", {}).get("success") or not data.get("ontologies", {}).get(acronym):
        failed.append(acronym)
        continue
    download = downloads.get(acronym, {})
    if download.get("submission") and download["submission"] != row["submission"]:
        log(f"[!] {acronym}: O'FAIRe assessed submission {download['submission']}, "
            f"not {row['submission']}; skipped")
        failed.append(acronym)
        continue
    timestamp = download.get("downloaded") or default_timestamp
    if not download.get("downloaded"):
        timestamps_from_list += 1
    assessments.append({"ontologyIRI": version_iri, "timestamp": timestamp, "results": data})
    acronyms.append(acronym)

# Questions of the current O'FAIRe of AgroPortal that the module oquo-ofaire does not define:
# their values would have no metric, scale or conversion in the module
if module.exists():
    known = set(re.findall(r"oquo-ofaire#(\w+)Metric\b", module.read_text(encoding="utf-8")))
    unknown = collections.Counter()
    for a in assessments:
        for category in ("Findable", "Accessible", "Interoperable", "Reusable"):
            for principle in a["results"]["ontologies"][next(iter(a["results"]["ontologies"]))].get(category, {}).values():
                if isinstance(principle, dict):
                    for qid in principle.get("results", {}):
                        if qid.replace(".", "_") not in known:
                            unknown[qid] += 1
    if unknown:
        log(f"[!] Questions not defined in oquo-ofaire: {', '.join(sorted(unknown))}")
else:
    log(f"[!] {module} not found: questions not checked against the module")

# Different AgroPortal entries with the same version IRI would be the same evaluated subject,
# although O'FAIRe assesses each entry with its own metadata: they are skipped
by_iri = collections.defaultdict(list)
for acronym, a in zip(acronyms, assessments):
    by_iri[a["ontologyIRI"]].append(acronym)
shared = {iri: acs for iri, acs in by_iri.items() if len(acs) > 1}
for iri, acs in shared.items():
    log(f"[!] {', '.join(acs)} share the version IRI {iri}; skipped")
    failed += acs
assessments = [a for a in assessments if a["ontologyIRI"] not in shared]

batch = {"assessments": assessments, "agentVersion": agent_version or None}
Path(batch_path).write_text(json.dumps(batch, ensure_ascii=False), encoding="utf-8")

log(f"    {len(rows)} ontologies with a resolvable version IRI")
log(f"    {len(assessments)} with O'FAIRe results, converted")
if missing:
    log(f"    {len(missing)} without a results file: {', '.join(missing)}")
if failed:
    log(f"    {len(failed)} skipped (failed, mismatched or shared version IRI): {', '.join(failed)}")
if timestamps_from_list:
    log(f"    {timestamps_from_list} dated with the date of the list ({default_timestamp}), "
        "for lack of source_results/downloads.csv")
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
  (cd "$RESULTS" && sha256sum -- *.json | sed 's/^/  /')
  echo "O'FAIRe version: ${OFAIRE_AGENT_VERSION:-not reported by AgroPortal}"
  echo "images:"
  (cd "$SERVICES" && docker compose config --images) | sort -u | while read -r image; do
    digest="$(docker image inspect --format '{{range .RepoDigests}}{{.}} {{end}}' "$image" 2>/dev/null | awk '{print $1}')"
    echo "  $image -> ${digest:-built locally}"
  done
} >"$OQUO_RESULTS/conversion.txt"
echo "[+] Conversion details saved in $OQUO_RESULTS/conversion.txt"
