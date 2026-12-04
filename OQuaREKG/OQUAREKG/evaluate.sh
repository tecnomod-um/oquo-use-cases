#!/usr/bin/env bash
# Evaluates the quality of a knowledge graph with OQuaRE-KG and saves the results of
# the framework.
#
# Usage: ./evaluate.sh [graph IRI]
#   By default, the graph evaluated is version 1.0.0 of the "pheno" graph extracted
#   from the Monarch KG in the evaluation of OQuaRE-KG
#   (https://purl.org/oquarekg-monarch-pheno/v1.0.0).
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
# over time.
#
# Environment variables:
#   DOMAIN_URI     namespace of the graph, used by the reuse of existing terms metric to
#                  tell its own terms from the reused ones (https://monarchinitiative.org/)
#   GRAPH_NAME     name of the graph, used for the downloaded file and in the results
#                  of OQuaRE-KG (monarch-pheno)
#   GRAPH_FORMAT   extension of the downloaded file, from which OQuaRE-KG guesses the RDF
#                  syntax (ttl)
#   PYTHON_IMAGE   Docker image in which OQuaRE-KG is run (python:3.12-slim)
#
# Outputs:
#   source_results/oquareKG_results.csv   values of the OQuaRE-KG metrics, as generated
#                                         by the framework (one column per metric)
#   source_results/oquareKG_log.txt       output of OQuaRE-KG
#   source_results/environment.txt        versions used (graph, OQuaRE-KG, Python)
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

GRAPH_IRI="${1:-https://purl.org/oquo-oquarekg/graphs/monarch-pheno/v1.0.0}"
DOMAIN_URI="${DOMAIN_URI:-https://monarchinitiative.org/}"
GRAPH_NAME="${GRAPH_NAME:-monarch-pheno}"
GRAPH_FORMAT="${GRAPH_FORMAT:-ttl}"
PYTHON_IMAGE="${PYTHON_IMAGE:-python:3.12-slim}"
REQUIREMENTS="$HERE/requirements.txt"

SOURCE_RESULTS="$HERE/source_results"
mkdir -p "$SOURCE_RESULTS"

if ! command -v docker >/dev/null 2>&1; then
  echo "[!] Docker is needed to run OQuaRE-KG" >&2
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

echo "[+] Evaluating the graph with OQuaRE-KG in $PYTHON_IMAGE"
docker run --rm -e PYTHONUNBUFFERED=1 -e PIP_DISABLE_PIP_VERSION_CHECK=1 \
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
