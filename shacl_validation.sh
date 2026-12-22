#!/usr/bin/env bash
# Validates the OQUO-compliant results of the use cases with the SHACL shapes of OQUO
# and prints the result of each validation to the console.
#
# Usage: ./shacl_validation.sh [results file...]
#   By default, it validates the results of every use case
#   (*/*/oquo_compliant_results/oquo_model.ttl or, if it is compressed, oquo_model.ttl.gz).
#   Compressed files (*.ttl.gz) are decompressed to a temporary file before validating them.
#
# Each oquo_model.ttl file is self-contained: it includes the results, the OQUO module
# of the framework and the ontologies it imports (quality model and OQUO core), so the
# rdfs:subClassOf axioms needed by sh:targetClass and sh:class are in the data graph.
#
# The validation is run with pySHACL: with the local pyshacl command if there is one,
# or else in a Docker container in which the version given in PYSHACL_VERSION is
# installed.
#
# Environment variables:
#   SHAPES           IRI or path of the shapes (by default, those of OQUO version
#                    v2.2.2 in the oquo repository)
#   PYSHACL_VERSION  version of pySHACL installed in the container (0.40.2)
#   PYTHON_IMAGE     Docker image used when pyshacl is not installed (python:3.12-slim,
#                    fixed by its digest)
#   INFERENCE        inference applied by pySHACL before validating: none (default),
#                    rdfs, owlrl or both. With inference, the validation of HURON
#                    takes a few minutes.
#   REPORT           set to 1 to print the full validation report of each file
#
# Exit code: 0 if all the files conform to the shapes, 1 otherwise.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SHAPES="${SHAPES:-https://raw.githubusercontent.com/tecnomod-um/oquo/v2.2.2/SHACL/oquo-shapes.ttl}"
PYSHACL_VERSION="${PYSHACL_VERSION:-0.40.2}"
PYTHON_IMAGE="${PYTHON_IMAGE:-python:3.12-slim@sha256:5b5fe805d367f8f5a359ded6ab2652b7f9a206453ee6ee789c0045ba6ec15016}"
INFERENCE="${INFERENCE:-none}"
REPORT="${REPORT:-0}"

cd "$ROOT"
if [ "$#" -gt 0 ]; then
  FILES=("$@")
else
  # The results of each use case, uncompressed (oquo_model.ttl) or compressed with gzip
  # (oquo_model.ttl.gz); if both exist, the uncompressed one, which is the most recent
  FILES=()
  for dir in */*/oquo_compliant_results; do
    if [ -f "$dir/oquo_model.ttl" ]; then
      FILES+=("$dir/oquo_model.ttl")
    elif [ -f "$dir/oquo_model.ttl.gz" ]; then
      FILES+=("$dir/oquo_model.ttl.gz")
    fi
  done
fi

# Temporary folder for the shapes, removed on exit
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT
SHAPES_FILE="$TMP_DIR/oquo-shapes.ttl"
if [ -f "$SHAPES" ]; then
  cp "$SHAPES" "$SHAPES_FILE"
else
  echo "[+] Downloading the shapes from $SHAPES"
  curl -fsSL "$SHAPES" -o "$SHAPES_FILE"
fi

if command -v pyshacl >/dev/null 2>&1; then
  echo "[+] Using the local $(pyshacl --version 2>&1)"
  run_pyshacl() { pyshacl "$@"; }
  SHAPES_ARG="$SHAPES_FILE"
  data_arg() { case "$1" in /*) echo "$1" ;; *) echo "$ROOT/$1" ;; esac; }
else
  echo "[+] No local pyshacl: running pySHACL $PYSHACL_VERSION in $PYTHON_IMAGE"
  docker volume create oquo-pyshacl >/dev/null
  docker run --rm -v oquo-pyshacl:/venv "$PYTHON_IMAGE" sh -c \
    "[ -x /venv/bin/pyshacl ] && /venv/bin/pip show pyshacl 2>/dev/null | grep '^Version: $PYSHACL_VERSION\$' >/dev/null \
     || { python -m venv /venv && /venv/bin/pip install -q pyshacl==$PYSHACL_VERSION; }"
  run_pyshacl() {
    docker run --rm -v oquo-pyshacl:/venv -v "$ROOT:/data:ro" -v "$TMP_DIR:/shapes:ro" \
      "$PYTHON_IMAGE" /venv/bin/pyshacl "$@"
  }
  SHAPES_ARG="/shapes/oquo-shapes.ttl"
  # Files in the root folder are mounted in /data, and the decompressed ones in /shapes
  data_arg() { case "$1" in "$TMP_DIR"/*) echo "/shapes/${1#$TMP_DIR/}" ;; *) echo "/data/$1" ;; esac; }
fi

failed=0
for file in "${FILES[@]}"; do
  echo
  echo "[+] Validating $file (inference: $INFERENCE)"
  start=$(date +%s)
  data="$file"
  if [[ "$file" == *.gz ]]; then
    # pySHACL does not read gzip files: the file is decompressed to the temporary folder
    data="$TMP_DIR/data.ttl"
    gzip -dc "$file" >"$data"
  fi
  set +e
  report="$(run_pyshacl --shacl "$SHAPES_ARG" --shacl-file-format turtle \
                        --data-file-format turtle --inference "$INFERENCE" \
                        --format human "$(data_arg "$data")" 2>&1)"
  code=$?
  set -e
  seconds=$(( $(date +%s) - start ))
  if [ "$REPORT" = "1" ]; then
    echo "$report"
  fi
  if [ "$code" -eq 0 ]; then
    echo "    Conforms: True (${seconds} s)"
  elif [ "$code" -eq 1 ]; then
    results="$(echo "$report" | grep -m1 -oE 'Results \([0-9]+\)' || true)"
    echo "    Conforms: False, ${results:-see the report} (${seconds} s)"
    [ "$REPORT" = "1" ] || echo "    Run with REPORT=1 to see the full report."
    failed=1
  else
    echo "$report" >&2
    echo "    [!] pySHACL failed with exit code $code" >&2
    failed=1
  fi
done

echo
if [ "$failed" -eq 0 ]; then
  echo "[+] All the results conform to the shapes of OQUO"
else
  echo "[!] Some results do not conform to the shapes of OQUO"
fi
exit "$failed"
