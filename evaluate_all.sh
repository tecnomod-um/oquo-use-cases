#!/usr/bin/env bash
# Runs the evaluate.sh script of every use case, one after another, validates the
# OQUO-compliant results with shacl_validation.sh, and then compresses the Turtle files
# generated with compress_results.sh (the results are published as *.ttl.gz).
#
# Usage: ./evaluate_all.sh [use case folder...]
#   By default, it runs every use case (*/*/evaluate.sh), from the fastest to the
#   slowest. To run only some of them, give their folders, e.g.
#   ./evaluate_all.sh OQUO_EVALUATION/FOOPS D3FEND/HURON
#
# The use cases need the services of the services folder (OntoPortal for O'FAIRe, FOOPS!,
# to-oquo-converter and oquo-instance-creator). With START_SERVICES=1, the script starts
# them first (docker compose up -d --build --wait); otherwise they must be running.
#
# A failed use case does not stop the others. The output of each use case is shown and
# also saved in evaluate_all_logs/<folder>.log, and a summary is printed at the end. The
# script ends with an error if any use case or validation failed.
#
# The evaluation of the OQUO core comes first (OQUO_EVALUATION), and then the use cases.
# The use cases of the knowledge graph (MONARCH_KG) access the Web and could take long
# depending on the network.
#
# The AgroPortal use cases (AGROPORTAL_FAIR) assess the ontologies selected in the most recent
# AGROPORTAL_FAIR/agroportal_iris_<date>.csv. The selection is not repeated by default, since it
# needs an AgroPortal API key and gives a new list; with RUN_SELECTION=1, it is repeated first
# with AGROPORTAL_FAIR/selectOntologiesFromAgroportal.py (needs AGROPORTAL_API_KEY and the
# Python packages of AGROPORTAL_FAIR/requirements.txt).
#
# Environment variables:
#   START_SERVICES   1 to start the services before the evaluations (0)
#   SKIP_VALIDATION  1 not to validate the results with SHACL at the end (0)
#   SKIP_COMPRESSION 1 not to compress the Turtle files generated at the end (0)
#   RUN_SELECTION    1 to select again the AgroPortal ontologies before their use cases (0)
#   SKIP_ASSESSMENT  1 to only convert the results already downloaded in the AgroPortal use
#                    cases, without assessing the ontologies again (0); passed to their
#                    evaluate.sh scripts, ignored by the other use cases
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
START_SERVICES="${START_SERVICES:-0}"
SKIP_VALIDATION="${SKIP_VALIDATION:-0}"
SKIP_COMPRESSION="${SKIP_COMPRESSION:-0}"
RUN_SELECTION="${RUN_SELECTION:-0}"
LOG_DIR="$HERE/evaluate_all_logs"

# The evaluation of the OQUO core, and then the use cases, from the fastest to the slowest
DEFAULT_USE_CASES=(
  OQUO_EVALUATION/OQUARE
  OQUO_EVALUATION/HURON
  OQUO_EVALUATION/FOOPS
  OQUO_EVALUATION/OFAIRE
  D3FEND/OQUARE
  D3FEND/HURON
  AGROPORTAL_FAIR/OFAIRE
  AGROPORTAL_FAIR/FOOPS
  MONARCH_KG/OQUARE-KG
  MONARCH_KG/KGHEARTBEAT
)
if [ "$#" -gt 0 ]; then
  USE_CASES=()
  for folder in "$@"; do USE_CASES+=("${folder%/}"); done
else
  USE_CASES=("${DEFAULT_USE_CASES[@]}")
fi

for folder in "${USE_CASES[@]}"; do
  if [ ! -x "$HERE/$folder/evaluate.sh" ]; then
    echo "[!] $folder/evaluate.sh not found or not executable" >&2
    exit 1
  fi
done

if [ "$START_SERVICES" = "1" ]; then
  echo "[+] Starting the services (the first start of OntoPortal takes several minutes)"
  (cd "$HERE/services" && docker compose up -d --build --wait) || {
    echo "[!] The services could not be started" >&2
    exit 1
  }
fi

mkdir -p "$LOG_DIR"
declare -A STATUS DURATION
failed=0

# Selection of the AgroPortal ontologies, only if asked and if an AgroPortal use case is run
if [ "$RUN_SELECTION" = "1" ] && printf '%s\n' "${USE_CASES[@]}" | grep -q '^AGROPORTAL_FAIR/'; then
  echo
  echo "================================================================"
  echo "[+] Selection of the AgroPortal ontologies ($(date '+%Y-%m-%d %H:%M:%S'))"
  echo "================================================================"
  if [ -z "${AGROPORTAL_API_KEY:-}" ]; then
    echo "[!] RUN_SELECTION=1 needs the AgroPortal API key in AGROPORTAL_API_KEY" >&2
    exit 1
  fi
  (cd "$HERE/AGROPORTAL_FAIR" && python3 selectOntologiesFromAgroportal.py) 2>&1 \
    | tee "$LOG_DIR/AGROPORTAL_FAIR_selection.log"
  if [ "${PIPESTATUS[0]}" -ne 0 ]; then
    echo "[!] The selection of the AgroPortal ontologies failed (see ${LOG_DIR#$HERE/}/AGROPORTAL_FAIR_selection.log)" >&2
    exit 1
  fi
fi
for folder in "${USE_CASES[@]}"; do
  log="$LOG_DIR/${folder//\//_}.log"
  echo
  echo "================================================================"
  echo "[+] $folder ($(date '+%Y-%m-%d %H:%M:%S'))"
  echo "================================================================"
  start=$(date +%s)
  # Each script is run from its own folder; its output is also saved in the log
  (cd "$HERE/$folder" && ./evaluate.sh) 2>&1 | tee "$log"
  code=${PIPESTATUS[0]}
  DURATION[$folder]=$(( $(date +%s) - start ))
  if [ "$code" -eq 0 ]; then
    STATUS[$folder]="OK"
  else
    STATUS[$folder]="FAILED (exit code $code, see ${log#$HERE/})"
    failed=1
  fi
done

validation="skipped"
if [ "$SKIP_VALIDATION" != "1" ]; then
  echo
  echo "================================================================"
  echo "[+] SHACL validation of the results"
  echo "================================================================"
  # The files are given relative to the root folder: shacl_validation.sh mounts it in
  # the pySHACL container and expects the paths of the files relative to it
  results=()
  for folder in "${USE_CASES[@]}"; do
    file="$folder/oquo_compliant_results/oquo_model.ttl"
    if [ "${STATUS[$folder]}" = "OK" ] && [ -f "$HERE/$file" ]; then
      results+=("$file")
    fi
  done
  if [ "${#results[@]}" -eq 0 ]; then
    validation="nothing to validate"
  elif (cd "$HERE" && ./shacl_validation.sh "${results[@]}") 2>&1 | tee "$LOG_DIR/shacl_validation.log"; [ "${PIPESTATUS[0]}" -eq 0 ]; then
    validation="OK (${#results[@]} files)"
  else
    validation="FAILED (see ${LOG_DIR#$HERE/}/shacl_validation.log)"
    failed=1
  fi
fi

compression="skipped"
if [ "$SKIP_COMPRESSION" != "1" ]; then
  echo
  echo "================================================================"
  echo "[+] Compression of the Turtle files"
  echo "================================================================"
  if (cd "$HERE" && ./compress_results.sh "${USE_CASES[@]}") 2>&1 | tee "$LOG_DIR/compression.log"; [ "${PIPESTATUS[0]}" -eq 0 ]; then
    compression="OK ($(grep -oE 'Compressed [0-9]+' "$LOG_DIR/compression.log" | grep -oE '[0-9]+') files)"
  else
    compression="FAILED (see ${LOG_DIR#$HERE/}/compression.log)"
    failed=1
  fi
fi

echo
echo "================================================================"
echo "Summary"
echo "================================================================"
for folder in "${USE_CASES[@]}"; do
  d=${DURATION[$folder]}
  printf '%-24s %-10s %s\n' "$folder" "$(printf '%dh%02dm%02ds' $((d/3600)) $((d%3600/60)) $((d%60)))" "${STATUS[$folder]}"
done
printf '%-24s %-10s %s\n' "SHACL validation" "" "$validation"
printf '%-24s %-10s %s\n' "Compression" "" "$compression"
exit "$failed"
