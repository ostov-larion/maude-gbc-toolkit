#!/usr/bin/env bash
# ---------------------------------------------------------------------------
#  GBC TOOLKIT -- proof-suite runner
#
#  The acceptance suite is intentionally made of Maude search commands, not
#  reduce assertions.  Each obligation must reach `proved` once through:
#    * concrete breadth-first `search`;
#    * variant-based `vu-narrow`.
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

OUT="$(cd "$SCRIPT_DIR" && MAUDE_LIB="$SCRIPT_DIR/../maude" \
        "$MAUDE_BIN" toolkit-tests.maude 2>&1)"
STATUS=$?

EXPECTED_SEARCH=$(grep -c '^search ' "$SCRIPT_DIR/toolkit-tests.maude")
EXPECTED_NARROW=$(grep -c '^vu-narrow ' "$SCRIPT_DIR/toolkit-tests.maude")
EXPECTED=$((EXPECTED_SEARCH + EXPECTED_NARROW))
SOLUTIONS=$(printf '%s\n' "$OUT" | grep -c '^Solution 1' || true)
NO_SOLUTION=$(printf '%s\n' "$OUT" | grep -c '^No solution' || true)
EXTRA_SOLUTIONS=$(printf '%s\n' "$OUT" | grep -cE '^Solution [2-9][0-9]*' || true)
WARN=$(printf '%s\n' "$OUT" | grep -c 'Warning' || true)
FATAL=$(printf '%s\n' "$OUT" | grep -cE 'Fatal error|stack overflow' || true)

printf '%s\n' '----------------------------------------------------------'
printf '%s\n' '  GBC toolkit: search/vu-narrow proof suite'
printf '%s\n' '----------------------------------------------------------'
printf '  search obligations:       %s\n' "$EXPECTED_SEARCH"
printf '  vu-narrow obligations:    %s\n' "$EXPECTED_NARROW"
printf '  expected proof witnesses: %s\n' "$EXPECTED"
printf '  reached `proved`:         %s\n' "$SOLUTIONS"
printf '  no-solution obligations:  %s\n' "$NO_SOLUTION"
printf '  extra solutions:          %s\n' "$EXTRA_SOLUTIONS"
printf '  warnings:                 %s\n' "$WARN"
printf '  fatal errors:             %s\n' "$FATAL"
printf '%s\n' '----------------------------------------------------------'

if [ "$STATUS" -ne 0 ] || \
   [ "$SOLUTIONS" -ne "$EXPECTED" ] || \
   [ "$NO_SOLUTION" -ne 0 ] || \
   [ "$EXTRA_SOLUTIONS" -ne 0 ] || \
   [ "$WARN" -ne 0 ] || \
   [ "$FATAL" -ne 0 ]; then
  printf '%s\n' 'RESULT: FAIL'
  printf '%s\n' "$OUT" \
    | awk 'BEGIN{RS="=========================================="}
           /No solution|Warning|Fatal error|stack overflow|Solution [2-9]/ {print}' \
    | head -80
  exit 1
fi

printf 'RESULT: OK (%s proof witnesses)\n' "$EXPECTED"
exit 0
