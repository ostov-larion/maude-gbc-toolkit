#!/usr/bin/env bash
# ---------------------------------------------------------------------------
#  GBC TOOLKIT -- tests/run-tests.sh
#  Прогон toolkit-tests.maude в Maude и проверка, что все тесты дали true.
#
#  Использование:
#      tests/run-tests.sh [путь-к-бинарнику-maude]
#  Если бинарник не указан, берётся $MAUDE, затем "maude" из PATH.
#
#  Замечание: Maude по умолчанию имеет небольшой лимит стека; для ROM
#  в десятки килобайт его нужно снять (ulimit -s unlimited).
# ---------------------------------------------------------------------------
set -u

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MAUDE_BIN="${1:-${MAUDE:-maude}}"

if ! command -v "$MAUDE_BIN" >/dev/null 2>&1 && [ ! -x "$MAUDE_BIN" ]; then
  echo "ОШИБКА: бинарник Maude не найден (искали '$MAUDE_BIN')." >&2
  echo "Установите Maude 3.x или передайте путь: tests/run-tests.sh /path/to/maude" >&2
  exit 127
fi

ulimit -s unlimited 2>/dev/null || true

OUT="$(cd "$SCRIPT_DIR" && MAUDE_LIB="$SCRIPT_DIR/../maude" \
        "$MAUDE_BIN" toolkit-tests.maude 2>&1)"
STATUS=$?

PASS_EXPECTED=$(grep -c "^reduce " "$SCRIPT_DIR/toolkit-tests.maude")
PASS=$(printf '%s\n' "$OUT" | grep -c 'result Bool: true')
FAIL=$(printf '%s\n' "$OUT" | grep -c 'result Bool: false')
WARN=$(printf '%s\n' "$OUT" | grep -c 'Warning')
FATAL=$(printf '%s\n' "$OUT" | grep -cE 'Fatal error|stack overflow')

echo "----------------------------------------------------------"
echo "  GBC toolkit: тесты"
echo "----------------------------------------------------------"
echo "  пройдено (true):   $PASS из $PASS_EXPECTED"
echo "  провалено (false): $FAIL"
echo "  предупреждений:    $WARN"
echo "  фатальных ошибок:  $FATAL"
echo "----------------------------------------------------------"

if [ "$STATUS" -ne 0 ] || [ "$FAIL" -ne 0 ] || [ "$WARN" -ne 0 ] || [ "$FATAL" -ne 0 ] || [ "$PASS" -ne "$PASS_EXPECTED" ]; then
  echo "РЕЗУЛЬТАТ: FAIL"
  # показать подробности по провалам
  printf '%s\n' "$OUT" | awk 'BEGIN{RS="=========================================="} /result Bool: false|Warning|Fatal/ {print}' | head -40
  exit 1
fi

echo "РЕЗУЛЬТАТ: OK ($PASS проверок)"
exit 0
