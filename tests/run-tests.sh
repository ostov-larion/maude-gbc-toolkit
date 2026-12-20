#!/usr/bin/env bash
# ---------------------------------------------------------------------------
#  GBC TOOLKIT -- proof-suite runner
#
#  The acceptance suites are intentionally made of Maude search commands, not
#  reduce assertions. Positive obligations must reach `proved` or their named
#  good observer; counterexample obligations must report `No solution` within
#  their explicit bounded search.
#
#  Usage:
#      tests/run-tests.sh [path-to-maude]
# ---------------------------------------------------------------------------
set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MAUDE_BIN="${1:-${MAUDE:-maude}}"

if ! command -v "$MAUDE_BIN" >/dev/null 2>&1 && [ ! -x "$MAUDE_BIN" ]; then
  echo "ERROR: Maude binary not found ('$MAUDE_BIN')." >&2
  echo "Pass a Maude 3.x binary: tests/run-tests.sh /path/to/maude" >&2
  exit 127
fi

# ROM-sized equational normalization can exceed Maude's default stack.
ulimit -s unlimited 2>/dev/null || true

run_suite() {
  local suite="$1"
  local expect_no_solution="${2:-0}"
  local out status expected_search expected_narrow expected solutions no_solution
  local extra_solutions warn fatal

  out="$(cd "$SCRIPT_DIR" && MAUDE_LIB="$SCRIPT_DIR/../maude" \
          "$MAUDE_BIN" "$suite" 2>&1)"
  status=$?

  expected_search=$(grep -c '^search ' "$SCRIPT_DIR/$suite")
  expected_narrow=$(grep -c '^vu-narrow ' "$SCRIPT_DIR/$suite")
  expected=$((expected_search + expected_narrow))
  solutions=$(printf '%s\n' "$out" | grep -c '^Solution 1' || true)
  no_solution=$(printf '%s\n' "$out" | grep -c '^No solution' || true)
  extra_solutions=$(printf '%s\n' "$out" | grep -cE '^Solution [2-9][0-9]*' || true)
  warn=$(printf '%s\n' "$out" | grep -c 'Warning' || true)
  fatal=$(printf '%s\n' "$out" | grep -cE 'Fatal error|stack overflow' || true)

  printf '%s\n' '----------------------------------------------------------'
  printf '  suite:                     %s\n' "$suite"
  printf '  search obligations:        %s\n' "$expected_search"
  printf '  vu-narrow obligations:     %s\n' "$expected_narrow"
  if [ "$expect_no_solution" -eq 1 ]; then
    printf '  expected counterexamples:  %s\n' "$expected"
    printf '  expected `No solution`:    %s\n' "$expected"
  else
    printf '  expected proof witnesses:  %s\n' "$expected"
    printf '  reached proof endpoints:   %s\n' "$solutions"
  fi
  printf '  no-solution results:       %s\n' "$no_solution"
  printf '  extra solutions:           %s\n' "$extra_solutions"
  printf '  warnings:                  %s\n' "$warn"
  printf '  fatal errors:              %s\n' "$fatal"
  printf '%s\n' '----------------------------------------------------------'

  if [ "$expect_no_solution" -eq 1 ]; then
    if [ "$status" -ne 0 ] || \
       [ "$solutions" -ne 0 ] || [ "$no_solution" -ne "$expected" ] || \
       [ "$extra_solutions" -ne 0 ] || [ "$warn" -ne 0 ] || [ "$fatal" -ne 0 ]; then
      printf '%s\n' 'RESULT: FAIL (counterexample found or harness error)'
      printf '%s\n' "$out" \
        | awk 'BEGIN{RS="=========================================="}
               /Solution|Warning|Fatal error|stack overflow/ {print}' \
        | head -100
      return 1
    fi
    printf 'RESULT: OK (%s bounded no-solution checks)\n' "$expected"
    return 0
  fi

  if [ "$status" -ne 0 ] || \
     [ "$solutions" -ne "$expected" ] || [ "$no_solution" -ne 0 ] || \
     [ "$extra_solutions" -ne 0 ] || [ "$warn" -ne 0 ] || [ "$fatal" -ne 0 ]; then
    printf '%s\n' 'RESULT: FAIL'
    printf '%s\n' "$out" \
      | awk 'BEGIN{RS="=========================================="}
             /No solution|Warning|Fatal error|stack overflow|Solution [2-9]/ {print}' \
      | head -100
    return 1
  fi

  printf 'RESULT: OK (%s proof witnesses)\n' "$expected"
  return 0
}

run_file_suite() {
  local suite="rom-file-tests.maude"
  local out status tiny chunk missing forced warn fatal

  out="$(cd "$SCRIPT_DIR" && MAUDE_LIB="$SCRIPT_DIR/../maude" \
          "$MAUDE_BIN" -allow-files -no-banner "$suite" 2>&1)"
  status=$?

  tiny=$(printf '%s\n' "$out" \
    | grep -F -c 'result Configuration: <> fileCheck(10, 0, 62, 254, true, true)' \
    || true)
  chunk=$(printf '%s\n' "$out" \
    | grep -F -c 'result Configuration: <> fileCheck(65537, 0, 0, 195, true, true)' \
    || true)
  missing=$(printf '%s\n' "$out" \
    | grep -F -c 'result Configuration: <> errorCheck("No such file or directory")' \
    || true)
  forced=$(printf '%s\n' "$out" \
    | grep -F -c 'result Configuration: <> errorCheck("forced read error")' \
    || true)
  warn=$(printf '%s\n' "$out" | grep -c 'Warning' || true)
  fatal=$(printf '%s\n' "$out" | grep -cE 'Fatal error|stack overflow' || true)

  printf '%s\n' '----------------------------------------------------------'
  printf '  suite:                     %s\n' "$suite"
  printf '  tiny binary checks:        %s/1\n' "$tiny"
  printf '  chunked binary checks:     %s/1\n' "$chunk"
  printf '  open-error checks:         %s/1\n' "$missing"
  printf '  read-error checks:         %s/1\n' "$forced"
  printf '  warnings:                  %s\n' "$warn"
  printf '  fatal errors:              %s\n' "$fatal"
  printf '%s\n' '----------------------------------------------------------'

  if [ "$status" -ne 0 ] || [ "$tiny" -ne 1 ] || [ "$chunk" -ne 1 ] || \
     [ "$missing" -ne 1 ] || [ "$forced" -ne 1 ] || \
     [ "$warn" -ne 0 ] || [ "$fatal" -ne 0 ]; then
    printf '%s\n' 'RESULT: FAIL (binary FILE loader)'
    printf '%s\n' "$out" \
      | awk 'BEGIN{RS="=========================================="}
             /result Configuration|Warning|Fatal error|stack overflow/ {print}' \
      | head -120
    return 1
  fi

  printf '%s\n' 'RESULT: OK (binary FILE loader, EOF/chunk/CFG/error checks)'
  return 0
}

run_suite toolkit-tests.maude
LEGACY_STATUS=$?
run_suite transition-proof-tests.maude
TRANSITION_STATUS=$?
run_suite opcode-coverage-tests.maude
COVERAGE_STATUS=$?
run_suite rom-image-tests.maude
IMAGE_STATUS=$?
run_suite transition-counterexample-tests.maude 1
COUNTEREXAMPLE_STATUS=$?
run_file_suite
FILE_STATUS=$?

if [ "$LEGACY_STATUS" -ne 0 ] || \
   [ "$TRANSITION_STATUS" -ne 0 ] || \
   [ "$COVERAGE_STATUS" -ne 0 ] || \
   [ "$IMAGE_STATUS" -ne 0 ] || \
   [ "$COUNTEREXAMPLE_STATUS" -ne 0 ] || \
   [ "$FILE_STATUS" -ne 0 ]; then
  exit 1
fi
exit 0
