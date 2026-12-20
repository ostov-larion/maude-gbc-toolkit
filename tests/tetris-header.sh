#!/usr/bin/env bash
# Independent Tetris DX image input; neither the ROM nor derived bytes are
# stored in the repository. Checks header/full-image metadata and one raw 2bpp
# glyph block. It does not claim to decode the game's text encoding.
set -euo pipefail
ROM=${1:?usage: tetris-header.sh ROM [maude]}
MAUDE=${2:-${MAUDE:-maude}}
HERE=$(cd "$(dirname "$0")" && pwd)
[ "$(wc -c < "$ROM")" -eq 524288 ] || { echo 'Unexpected ROM size' >&2; exit 1; }
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
HEADER_HEX=$(od -An -v -tx1 -N 336 "$ROM" | tr '\n' ' ')
ROM_HEX=$(od -An -v -tx1 "$ROM" | tr -d '[:space:]')
FONT_HEX=$(od -An -v -tx1 -j $((0x45000)) -N 512 "$ROM" | tr -d '[:space:]')
cat > "$TMP/check.maude" <<END
load gbc-banked.maude .
load gbc-gfx.maude .
fmod TETRIS-ROM-TEST is
  protecting GBC-BANKED .
  protecting GBC-GFX .
  op tetrisHeader : -> GBStr .
  eq tetrisHeader = parseHex("$HEADER_HEX") .
  op tetrisRom : -> GBStr .
  eq tetrisRom = parseHex("$ROM_HEX") .
  op tetrisGlyphRow : -> GBStr .
  eq tetrisGlyphRow = parseHex("$FONT_HEX") .
  op tetrisRomOk : GBStr -> Bool .
  var R : GBStr .
  eq tetrisRomOk(R) = gbLen(R) == 524288
    and romBanks(R) == 32
    and headerInfo(R) ==
      "title=[TETRIS DX] platform=CGB-compatible cart=MBC1+RAM+BATTERY rom=512KB ram=8192B ver=0 hdrCk=OK:30 calc=30 globCk=OK:c800 calc=c800" .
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
reduce tilesCount(tetrisGlyphRow, 2) == 32 .
reduce tileArt(getTile(tetrisGlyphRow, 2, 3), 2) ==
  "O#####OO\\n##OOO##O\\n##OOO##O\\nO#####OO\\n##OOO##O\\n##OOO##O\\nO#####OO\\nOOOOOOOO\\n" .
reduce tetrisRomOk(tetrisRom) == true .
END
ulimit -s unlimited 2>/dev/null || true
MAUDE_LIB="$HERE/../maude" "$MAUDE" -no-banner "$TMP/check.maude" > "$TMP/out" 2>&1
cat "$TMP/out"
[ "$(grep -c 'result Bool: true' "$TMP/out" || true)" -eq 12 ] && ! grep -qE 'Warning|result Bool: false|Fatal error' "$TMP/out"
