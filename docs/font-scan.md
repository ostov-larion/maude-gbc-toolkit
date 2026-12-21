# BDF-guided font discovery

`maude/gbc-font-scan.maude` implements a bounded, Maude-only font candidate
search. It uses the BDF parser and glyph adaptation already provided by
`gbc-font.maude`; it does not need a Python or Bash driver.

## Classification model

1. Parse the supplied BDF text with `bdfParse` and adapt each glyph to the
   toolkit's 8×8 glyph model. The `Mode` argument has the same meanings as
   `glAdapt` in `gbc-font.maude` (`0` keeps the top-aligned layout, while
   modes `1`–`4` trim/center/top-align and optionally embolden).
2. Convert every non-blank reference glyph to eight 1bpp row masks.
3. Read a candidate as a native, uncompressed 2bpp Game Boy tile (16 bytes).
   For each row, OR the low and high bitplanes. This makes the classifier
   independent of whether the game uses ink 1, ink 2, ink 3, or another
   palette mapping.
4. Compare the candidate mask with every reference mask using Hamming
   distance over the 64 pixels. The score is the percentage of equal pixels,
   rounded down to an integer. The highest-scoring reference is the class;
   ties retain the first reference.
5. Keep a candidate only when its score reaches `Threshold` (0–100). Blank
   reference glyphs and blank candidate tiles are never classes.
6. Group matches whose file offsets differ by exactly 16 bytes. A region is
   emitted when it contains at least `MinTiles` matches.

The result is a candidate region, not proof that the bytes are a complete
font. Tile order, compression, tile maps, and game-specific text engines still
need separate evidence and visual verification.

## API

```maude
fontReferences(BdfText, Mode) -> FontRefList
fontClassify(Tile2bpp, References, Threshold) -> FontClass
fontClassifyBdf(Tile2bpp, BdfText, Threshold, Mode) -> FontClass

fontScanMatches(ROM, BdfText, Start, Limit, Stride, Threshold, Mode)
    -> FontMatchList
fontScan(ROM, BdfText, Start, Limit, Stride, Threshold, MinTiles, Mode)
    -> FontRegionList
fontScanReport(ROM, BdfText, Start, Limit, Stride, Threshold, MinTiles, Mode)
    -> String
```

The `...Image` variants accept a compact `GBImage` instead of a flat `GBStr`:

```maude
fontScanMatchesImage(Image, BdfText, Start, Limit, Stride, Threshold, Mode)
fontScanImage(Image, BdfText, Start, Limit, Stride, Threshold, MinTiles, Mode)
fontScanReportImage(Image, BdfText, Start, Limit, Stride, Threshold, MinTiles, Mode)
```

`Start` is a physical file offset and `Limit` is a byte count from that
offset. `Stride` is the scan step; use `16` for native tile boundaries. A zero
stride is normalized to `16`. A stride of `1` can be used to probe unaligned
candidates, but region grouping still requires 16-byte adjacency.

Result constructors are intentionally small and inspectable:

```maude
fsMatch(Offset, fsClass(BdfCode, Score))       -- individual match
fsRegion(StartOffset, TileCount, ScoreSum)     -- candidate area
```

Use `fontMatchOffset`, `fontMatchCode`, `fontMatchScore`, `fontRegionStart`,
`fontRegionTiles`, `fontRegionBytes`, and `fontRegionScore` for accessors.
The report functions print match rows as `offset, code, score` and region rows
as `start, end-exclusive, tile-count, average-score`, separated by tabs.

## Example

```maude
load gbc-font-scan.maude .

*** rom and image are existing ROM values; bdfText is a BDF String.
reduce fontScan(rom, bdfText, 0, gbLen(rom), 16, 90, 4, 0) .
reduce fontScanImage(image, bdfText, 0, gbImageLen(image), 16, 90, 4, 0) .
reduce fontScanReportImage(image, bdfText, 0, gbImageLen(image), 16, 90, 4, 0) .
```

For a large ROM, prefer `fontScanImage`/`fontScanReportImage`: candidate
windows are materialized as 16-byte `GBStr` values rather than expanding the
whole ROM. The flat API is convenient for small fixtures. Scanning is bounded
by the supplied range; it does not infer a bank or decompress data
automatically.

## Validation

The font fixtures are included in `tests/rom-image-tests.maude`. They cover
BDF parsing, exact and approximate classification, palette independence,
blank-glyph/tile rejection, multiple regions, report formatting, and flat/image
parity:

```sh
cd tests
maude rom-image-tests.maude
```

For the bounded reverse step from these regions and matches to candidate
strings and the existing `strings.tsv` format, see
[string-scan.md](string-scan.md).
