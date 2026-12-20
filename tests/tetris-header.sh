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
mod TETRIS-ROM-PROOF is
  protecting TETRIS-ROM-TEST .
  sort ProofState .
  op goal : Bool -> ProofState [ctor] .
  op proved : -> ProofState [ctor] .
  rl [goal-true] : goal(true) => proved [narrowing] .
endm
search [1,1] in TETRIS-ROM-PROOF : goal(gbTitle(tetrisHeader) == "TETRIS DX") =>* proved .
vu-narrow [1,1] in TETRIS-ROM-PROOF : gbTitle(tetrisHeader) =>* "TETRIS DX" .
search [1,1] in TETRIS-ROM-PROOF : goal(gbCgbFlag(tetrisHeader) == 128) =>* proved .
vu-narrow [1,1] in TETRIS-ROM-PROOF : gbCgbFlag(tetrisHeader) =>* 128 .
search [1,1] in TETRIS-ROM-PROOF : goal(gbSgbFlag(tetrisHeader) == 3) =>* proved .
vu-narrow [1,1] in TETRIS-ROM-PROOF : gbSgbFlag(tetrisHeader) =>* 3 .
search [1,1] in TETRIS-ROM-PROOF : goal(gbCartType(tetrisHeader) == 3) =>* proved .
vu-narrow [1,1] in TETRIS-ROM-PROOF : gbCartType(tetrisHeader) =>* 3 .
search [1,1] in TETRIS-ROM-PROOF : goal(gbRomSizeCode(tetrisHeader) == 4) =>* proved .
vu-narrow [1,1] in TETRIS-ROM-PROOF : gbRomSizeCode(tetrisHeader) =>* 4 .
search [1,1] in TETRIS-ROM-PROOF : goal(romSizeBytes(gbRomSizeCode(tetrisHeader)) == 524288) =>* proved .
vu-narrow [1,1] in TETRIS-ROM-PROOF : romSizeBytes(gbRomSizeCode(tetrisHeader)) =>* 524288 .
search [1,1] in TETRIS-ROM-PROOF : goal(gbRamSizeCode(tetrisHeader) == 2) =>* proved .
vu-narrow [1,1] in TETRIS-ROM-PROOF : gbRamSizeCode(tetrisHeader) =>* 2 .
search [1,1] in TETRIS-ROM-PROOF : goal(gbHeaderChecksum(tetrisHeader) == 48) =>* proved .
vu-narrow [1,1] in TETRIS-ROM-PROOF : gbHeaderChecksum(tetrisHeader) =>* 48 .
search [1,1] in TETRIS-ROM-PROOF : goal(hdrChecksumOk(tetrisHeader) == true) =>* proved .
vu-narrow [1,1] in TETRIS-ROM-PROOF : hdrChecksumOk(tetrisHeader) =>* true .
search [1,1] in TETRIS-ROM-PROOF : goal(tilesCount(tetrisGlyphRow, 2) == 32) =>* proved .
vu-narrow [1,1] in TETRIS-ROM-PROOF : tilesCount(tetrisGlyphRow, 2) =>* 32 .
search [1,1] in TETRIS-ROM-PROOF : goal(tileArt(getTile(tetrisGlyphRow, 2, 3), 2) ==
  "O#####OO\\n##OOO##O\\n##OOO##O\\nO#####OO\\n##OOO##O\\n##OOO##O\\nO#####OO\\nOOOOOOOO\\n") =>* proved .
vu-narrow [1,1] in TETRIS-ROM-PROOF : tileArt(getTile(tetrisGlyphRow, 2, 3), 2) =>*
  "O#####OO\\n##OOO##O\\n##OOO##O\\nO#####OO\\n##OOO##O\\n##OOO##O\\nO#####OO\\nOOOOOOOO\\n" .
search [1,1] in TETRIS-ROM-PROOF : goal(tetrisRomOk(tetrisRom) == true) =>* proved .
vu-narrow [1,1] in TETRIS-ROM-PROOF : tetrisRomOk(tetrisRom) =>* true .
END
ulimit -s unlimited 2>/dev/null || true
MAUDE_LIB="$HERE/../maude" "$MAUDE" -no-banner "$TMP/check.maude" > "$TMP/out" 2>&1
cat "$TMP/out"
[ "$(grep -c '^Solution 1' "$TMP/out" || true)" -eq 24 ] && \
  ! grep -qE 'Warning|No solution|Fatal error|stack overflow' "$TMP/out"
