#!/usr/bin/env bash
# Independent ROM input; neither the ROM nor derived bytes are stored in the repository.
set -euo pipefail
ROM=${1:?usage: tetris-header.sh ROM [maude]}
MAUDE=${2:-${MAUDE:-maude}}
HERE=$(cd "$(dirname "$0")" && pwd)
[ "$(wc -c < "$ROM")" -eq 524288 ] || { echo 'Unexpected ROM size' >&2; exit 1; }
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
HEX=$(od -An -v -tx1 -N 336 "$ROM" | tr '\n' ' ')
cat > "$TMP/check.maude" <<END
load gbc-romtext.maude .
fmod TETRIS-HEADER-TEST is
  protecting GBC-ROMTEXT .
  op tetrisHeader : -> GBStr .
  eq tetrisHeader = parseHex("$HEX") .
endfm
reduce gbTitle(tetrisHeader) == "TETRIS DX" .
reduce gbCgbFlag(tetrisHeader) == 128 .
reduce gbSgbFlag(tetrisHeader) == 3 .
reduce gbCartType(tetrisHeader) == 3 .
reduce gbRomSizeCode(tetrisHeader) == 4 .
reduce romSizeBytes(gbRomSizeCode(tetrisHeader)) == 524288 .
reduce gbRamSizeCode(tetrisHeader) == 2 .
reduce gbHeaderChecksum(tetrisHeader) == 48 .
reduce hdrChecksumOk(tetrisHeader) == true .
reduce scanUntil(slice(tetrisHeader, 308, 15), 15, (0)) == textScan(gb("TETRIS DX"), "terminated") .
END
ulimit -s unlimited 2>/dev/null || true
MAUDE_LIB="$HERE/../maude" "$MAUDE" -no-banner "$TMP/check.maude" > "$TMP/out" 2>&1
cat "$TMP/out"
[ "$(grep -c 'result Bool: true' "$TMP/out" || true)" -eq 10 ] && ! grep -qE 'Warning|result Bool: false|Fatal error' "$TMP/out"
