#!/usr/bin/env bash
# Assesses the FAIRness of the OQUO core with O'FAIRe.
#
# Requires the services to be running, with the OQUO core loaded in OntoPortal:
#   cd services && docker compose up -d --wait
#
# Outputs:
#   source_results/ofaire_results.json       O'FAIRe results, as returned by the service
#   source_results/environment.txt          versions used (ontology, appliance, O'FAIRe, images)
#   oquo_compliant_results/oquo_model.ttl   results as OQUO-compliant RDF, with the module
#                                           oquo-ofaire and the converted values
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
SERVICES="$ROOT/services"
ONTOPORTAL="$SERVICES/ontoportal"

ACRONYM="OQUO-CORE"
DATA="$HERE/ontoportal_data"
RESULTS="$HERE/source_results"
OQUO_RESULTS="$HERE/oquo_compliant_results"
API_PORT="$(grep -E '^NGINX_API_PORT=' "$ONTOPORTAL/ontoportal.env" | cut -d= -f2)"
OFAIRE_COMMIT="$(grep -E '^FAIRNESS_COMMIT=' "$ONTOPORTAL/ontoportal.env" | cut -d= -f2)"

# Port published by the converter (services/.env), with its default value
env_value() {
  grep -E "^$1=" "$SERVICES/.env" 2>/dev/null | cut -d= -f2 || true
}
CONVERTER_PORT="$(env_value TO_OQUO_CONVERTER_PORT)"; CONVERTER_PORT="${CONVERTER_PORT:-8001}"

mkdir -p "$RESULTS" "$OQUO_RESULTS"

echo "[+] Assessing $ACRONYM with O'FAIRe"
curl -fsS "http://localhost:$API_PORT/ofaire?ontologies=$ACRONYM&sync" \
  | python3 -m json.tool >"$RESULTS/ofaire_results.json"
echo "[+] Results saved in $RESULTS/ofaire_results.json"

# Ontology assessed: its pullLocation (or local file) and the checksum of its content
read -r ontology_source ontology_sha256 < <(python3 - "$DATA/$ACRONYM.json" <<'PY'
import hashlib, json, os, sys, urllib.request
path = sys.argv[1]
metadata = json.load(open(path))
if metadata.get("file"):
    source = os.path.join(os.path.dirname(path), metadata["file"])
    content = open(source, "rb").read()
else:
    source = metadata["submission"]["pullLocation"]
    request = urllib.request.Request(source, headers={"Accept": "application/rdf+xml, text/turtle;q=0.9, */*;q=0.5"})
    content = urllib.request.urlopen(request).read()
print(source, hashlib.sha256(content).hexdigest())
PY
)
{
  echo "date: $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  echo "ontology: $ontology_source"
  echo "ontology sha256: $ontology_sha256"
  echo "ontoportal_docker commit: $(grep -oE '[0-9a-f]{40}' "$ONTOPORTAL/ontoportal_docker/UPSTREAM.md" | head -1)"
  echo "O'FAIRe commit: $OFAIRE_COMMIT"
  echo "images:"
  (cd "$SERVICES" && docker compose config --images) | sort -u | while read -r image; do
    digest="$(docker image inspect --format '{{range .RepoDigests}}{{.}} {{end}}' "$image" 2>/dev/null | awk '{print $1}')"
    echo "  $image -> ${digest:-built locally}"
  done
} >"$RESULTS/environment.txt"
echo "[+] Versions saved in $RESULTS/environment.txt"

echo "[+] Converting the results into OQUO-compliant RDF"
# The results are attributed to the version of O'FAIRe built in the appliance (its commit)
curl -fsS -X POST "http://localhost:$CONVERTER_PORT/ofaireToOquoModel?agentVersion=$OFAIRE_COMMIT" \
     -H "Content-Type: application/json" \
     -d @"$RESULTS/ofaire_results.json" \
     -o "$OQUO_RESULTS/oquo_model.ttl"
echo "[+] OQUO-compliant results saved in $OQUO_RESULTS/oquo_model.ttl"
