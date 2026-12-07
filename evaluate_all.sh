#!/usr/bin/env bash
# Runs the evaluate.sh script of every use case, one after another, and then validates
# the OQUO-compliant results with shacl_validation.sh.
#
# Usage: ./evaluate_all.sh [use case folder...]
#   By default, it runs every use case (*/*/evaluate.sh), from the fastest to the
#   slowest. To run only some of them, give their folders, e.g.
#   ./evaluate_all.sh FAIR/FOOPS OQuaRE/HURON
#
# The use cases need the services of the services folder (OntoPortal for O'FAIRe, FOOPS!,
# to-oquo-converter and oquo-instance-creator). With START_SERVICES=1, the script starts
# them first (docker compose up -d --build --wait); otherwise they must be running.
#
# A failed use case does not stop the others. The output of each use case is shown and
# also saved in evaluate_all_logs/<folder>.log, and a summary is printed at the end. The
# script ends with an error if any use case or validation failed.
#
# The use cases of knowledge graphs (OQuaRE-KG) access the Web and take long: about an
# hour each with the default graph.
#
# Environment variables:
#   START_SERVICES   1 to start the services before the evaluations (0)
#   SKIP_VALIDATION  1 not to validate the results with SHACL at the end (0)
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
START_SERVICES="${START_SERVICES:-0}"
SKIP_VALIDATION="${SKIP_VALIDATION:-0}"
LOG_DIR="$HERE/evaluate_all_logs"

# From the fastest to the slowest
DEFAULT_USE_CASES=(
  OQuaRE/OQUARE
  OQuaRE/HURON
  FAIR/FOOPS
  FAIR/OFAIRE
  OQuaRE-KG/OQUARE-KG
  OQuaRE-KG/KGHEARTBEAT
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

echo
echo "================================================================"
echo "Summary"
echo "================================================================"
for folder in "${USE_CASES[@]}"; do
  d=${DURATION[$folder]}
  printf '%-24s %-10s %s\n' "$folder" "$(printf '%dh%02dm%02ds' $((d/3600)) $((d%3600/60)) $((d%60)))" "${STATUS[$folder]}"
done
printf '%-24s %-10s %s\n' "SHACL validation" "" "$validation"
exit "$failed"
