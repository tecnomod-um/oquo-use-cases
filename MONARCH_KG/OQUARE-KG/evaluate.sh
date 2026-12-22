#!/usr/bin/env bash
# Evaluates the quality of a knowledge graph with OQuaRE-KG, saves the results of the
# framework and converts them into OQUO-compliant RDF with the module oquo-oquarekg.
#
# Usage: ./evaluate.sh [graph IRI]
#   By default, the graph evaluated is version 1.0.0 of the "pheno" graph extracted
#   from the Monarch KG in the evaluation of OQuaRE-KG
#   (https://purl.org/oquo-oquarekg/graphs/monarch-pheno/v1.0.0).
#
# OQuaRE-KG does not accept IRIs, so the graph is first downloaded to a temporary file,
# which is removed at the end. Graphs can be large: the download may take time and
# disk space. The checksum of the content evaluated is recorded in
# source_results/environment.txt.
#
# OQuaRE-KG is a Python package. It is run in a Docker container (PYTHON_IMAGE), in a
# virtual environment with the versions pinned in requirements.txt. The environment is
# kept in a Docker volume, so it is installed only the first time, or when
# requirements.txt changes.
#
# Some metrics, such as the dereferenceability of the URIs, access the URIs of the
# graph on the Web, so the evaluation needs Internet access and its results may change
# over time. The dereferenceability metric sends a request to each distinct URI of the
# graph, one after another, with a timeout of 1 second, so the evaluation of the default
# graph (3,679 distinct URIs) takes from a few minutes to about an hour, depending on how fast the servers of the URIs answer.
#
# Environment variables:
#   DOMAIN_URI     namespace of the graph, used by the reuse of existing terms metric to
#                  tell its own terms from the reused ones (https://monarchinitiative.org/)
#   GRAPH_NAME     name of the graph, used for the downloaded file and in the results
#                  of OQuaRE-KG (monarch-pheno)
#   GRAPH_FORMAT   extension of the downloaded file, from which OQuaRE-KG guesses the RDF
#                  syntax (ttl)
#   PYTHON_IMAGE   Docker image in which OQuaRE-KG is run (python:3.12-slim, fixed by its digest)
#
# Outputs:
#   source_results/oquareKG_results.csv   values of the OQuaRE-KG metrics, as generated
#                                         by the framework (one column per metric)
#   source_results/oquareKG_log.txt       output of OQuaRE-KG
#   source_results/environment.txt        versions used (graph, OQuaRE-KG, Python)
#   oquo_compliant_results/oquo_model.ttl  results as OQUO-compliant RDF, with the module
#                                         oquo-oquarekg, the ontologies it imports and the
#                                         values converted to the scale of the OQuaRE-KG
#                                         quality model
#
# The conversion needs the to-oquo-converter and oquo-instance-creator services:
#   cd ../../services && docker compose up -d --build --wait to-oquo-converter
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

GRAPH_IRI="${1:-https://purl.org/oquo-oquarekg/graphs/monarch-pheno/v1.0.0}"
DOMAIN_URI="${DOMAIN_URI:-https://monarchinitiative.org/}"
GRAPH_NAME="${GRAPH_NAME:-monarch-pheno}"
GRAPH_FORMAT="${GRAPH_FORMAT:-ttl}"
PYTHON_IMAGE="${PYTHON_IMAGE:-python:3.12-slim@sha256:5b5fe805d367f8f5a359ded6ab2652b7f9a206453ee6ee789c0045ba6ec15016}"
REQUIREMENTS="$HERE/requirements.txt"

SOURCE_RESULTS="$HERE/source_results"
OQUO_RESULTS="$HERE/oquo_compliant_results"
mkdir -p "$SOURCE_RESULTS" "$OQUO_RESULTS"

# Port published by the converter (services/.env), with its default value
SERVICES="$HERE/../../services"
env_value() {
  grep -E "^$1=" "$SERVICES/.env" 2>/dev/null | cut -d= -f2 || true
}
CONVERTER_PORT="$(env_value TO_OQUO_CONVERTER_PORT)"; CONVERTER_PORT="${CONVERTER_PORT:-8001}"

if ! command -v docker >/dev/null 2>&1; then
  echo "[!] Docker is needed to run OQuaRE-KG" >&2
  exit 1
fi

# The evaluation takes long, so check first that the converter is running
if ! curl -fsS -o /dev/null "http://localhost:$CONVERTER_PORT/docs"; then
  echo "[!] to-oquo-converter is not running on port $CONVERTER_PORT; start it with:" >&2
  echo "    cd $SERVICES && docker compose up -d --build --wait to-oquo-converter" >&2
  exit 1
fi

# Temporary folder for the downloaded graph and the results, removed on exit
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT
GRAPH_FILE="$TMP_DIR/$GRAPH_NAME.$GRAPH_FORMAT"
cp "$REQUIREMENTS" "$TMP_DIR/requirements.txt"

echo "[+] Downloading $GRAPH_IRI (this may take a while for large graphs)"
curl -fSL --progress-bar -H "Accept: text/turtle, application/n-triples;q=0.9, */*;q=0.5" \
     "$GRAPH_IRI" -o "$GRAPH_FILE"
echo "[+] Graph saved in a temporary file ($(du -h "$GRAPH_FILE" | cut -f1))"

# The Docker volume is named after the checksum of requirements.txt, so that a change
# in the pinned versions creates a new environment
VENV_VOLUME="oquo-oquarekg-$(sha256sum "$REQUIREMENTS" | cut -c1-12)"
docker volume create "$VENV_VOLUME" >/dev/null

echo "[+] Evaluating the graph with OQuaRE-KG in $PYTHON_IMAGE (this may take from a few minutes to about an hour, depending on how fast the servers of the URIs answer)"
# --init forwards Ctrl+C to OQuaRE-KG, so that interrupting the script also stops the
# container. The files written by the container are given back to the current user,
# so that the temporary folder can be removed.
docker run --rm --init -e PYTHONUNBUFFERED=1 -e PIP_DISABLE_PIP_VERSION_CHECK=1 \
  -v "$VENV_VOLUME:/venv" -v "$TMP_DIR:/data" "$PYTHON_IMAGE" sh -c '
  set -e
  if [ ! -x /venv/bin/oquarekg-evaluate ]; then
    echo "[+] Installing OQuaRE-KG and its dependencies (only the first time)"
    python -m venv /venv
    /venv/bin/pip install -q --no-cache-dir -r /data/requirements.txt
  fi
  trap "chown -R $3:$4 /data" EXIT
  /venv/bin/oquarekg-evaluate "/data/$1" --domain-uri "$2" --output-dir /data/results
' sh "$(basename "$GRAPH_FILE")" "$DOMAIN_URI" "$(id -u)" "$(id -g)" | tee "$SOURCE_RESULTS/oquareKG_log.txt"

cp "$TMP_DIR/results/oquareKG_results.csv" "$SOURCE_RESULTS/oquareKG_results.csv"
echo "[+] Results of OQuaRE-KG saved in $SOURCE_RESULTS/oquareKG_results.csv"

oquarekg_version="$(docker run --rm -v "$VENV_VOLUME:/venv" "$PYTHON_IMAGE" /venv/bin/pip show oquarekg | grep '^Version:' | cut -d' ' -f2)"
python_version="$(docker run --rm "$PYTHON_IMAGE" python --version)"
image_digest="$(docker image inspect --format '{{index .RepoDigests 0}}' "$PYTHON_IMAGE" 2>/dev/null || echo unknown)"
{
  echo "date: $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  echo "graph: $GRAPH_IRI"
  echo "graph sha256: $(sha256sum "$GRAPH_FILE" | cut -d' ' -f1)"
  echo "graph triples: $(grep -m1 -oE 'with [0-9]+ triples' "$SOURCE_RESULTS/oquareKG_log.txt" | grep -oE '[0-9]+' || echo unknown)"
  echo "domain URI: $DOMAIN_URI"
  echo "OQuaRE-KG: oquarekg $oquarekg_version"
  echo "Python: $python_version ($image_digest)"
  echo "requirements sha256: $(sha256sum "$REQUIREMENTS" | cut -d' ' -f1)"
} >"$SOURCE_RESULTS/environment.txt"
echo "[+] Versions saved in $SOURCE_RESULTS/environment.txt"

echo "[+] Converting the results into OQUO-compliant RDF"
curl -fsS -X POST "http://localhost:$CONVERTER_PORT/oquarekgToOquoModel" \
     --url-query "graphIRI=$GRAPH_IRI" \
     -H "Content-Type: text/csv" \
     --data-binary @"$SOURCE_RESULTS/oquareKG_results.csv" \
     -o "$OQUO_RESULTS/oquo_model.ttl"
echo "[+] OQUO-compliant results saved in $OQUO_RESULTS/oquo_model.ttl"
