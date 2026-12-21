# Font-guided string discovery

`maude/gbc-string-scan.maude` is a bounded, Maude-only companion to
`gbc-font-scan.maude` and `gbc-dump.maude`. It turns explicit code/data
references into candidate string rows and serializes them with the existing
`strings.tsv` conventions. It does not require a Python or Bash driver.
`maude/gbc-image-text.maude` adds candidate discovery over a compact
`GBImage`, using bounded per-candidate windows instead of a whole-ROM `GBStr`.

## What it does

1. Accept a known `FontRegionList` and, optionally, the `FontMatchList` from
   `fontScan`/`fontScanMatches`.
2. Accept either an explicit bounded `SM83Code` value or explicit CFG entries
   and a budget. `traceCfgStrings` uses `sm83AnalyzeEntries` to obtain the code
   value; it does not turn an arbitrary linear byte range into code.
3. Inspect direct `d16` immediates and fall-through `a16` memory operands. A
   branch/call target is not treated as a string pointer. The pointer field is
   resolved with the caller's `DPointer` scheme.
4. Read a candidate with the existing `DProfile`: token table, record format,
   terminators, and optional translations are explicit game data.
5. Use literal table values' decoded text as heuristic evidence against the
   BDF character alphabet. This supports a `.tbl` such as `80=A`, where raw byte
   `0x80` is not ASCII `A`. A body needs at least one font-supported literal
   character; other characters and unknown bytes remain visible through the
   existing renderer. Control tokens use `dctrl` and retain hexadecimal operands.
6. Reject records that overlap known font regions, records with no font evidence,
   incomplete records, and unterminated records. The remaining rows are
   candidates, not proof of the game's text engine.
7. Serialize with `tsvHeader` and `drowTsv`, exactly as `dumpPointers` and
   `dumpRegion` do.
8. Optionally emit a separate address-provenance diagnostic with physical file
   offset, source CPU/bank, pointer-field offset, and resolved target CPU/bank.

The BDF alphabet is deliberately not restricted to only the tiles recognized by
the nearest-neighbor classifier. A classifier miss is not evidence that a glyph
is absent. Region-filtered matches are additional evidence, and known font
regions are excluded from text targets.

## Main API

```maude
traceStrings(ROM, Code, PointerScheme, Profile, Codes, Regions, IncludeTranslation)
    -> String

tracePointerTableStrings(ROM, TableOffset, PointerCount, PointerScheme,
                         Profile, Codes, Regions, IncludeTranslation)
    -> String

traceCfgStrings(ROM, Entries, Budget, PointerScheme, Profile,
                Codes, Regions, IncludeTranslation) -> String

traceStringsFont(ROM, Code, PointerScheme, Profile,
                 BdfText, Matches, Regions, IncludeTranslation) -> String

traceStringsTbl(ROM, Code, PointerScheme, TblText, Format, Translations,
                Codes, Regions, IncludeTranslation) -> String

traceCfgStringsFontTbl(ROM, Entries, Budget, PointerScheme,
                       TblText, Format, Translations,
                       BdfText, Matches, Regions, IncludeTranslation) -> String
```

`Codes` is a `FontCodeList` of decoded character codes, for example
`fcCons(65, fcCons(66, fcNil))`. The `Font` wrappers derive it from BDF text.
The `Tbl` wrappers use `dprofileTbl` to convert a classic one-byte `.tbl` string
through the existing `parseTbl`/`dtableFrom` path. For multi-byte keys, MTE, or
custom control grammars, construct a `DProfile` directly with `dprofile`.

The pointer-table variants also accept the existing absolute, base-relative,
bank-relative, and split-pointer schemes. Split pointers are three-byte records;
direct SM83 instruction immediates are deliberately restricted to two-byte
pointer schemes.

For diagnostics, `traceCode` returns `TextRefList`, and `textRefListTsv` prints
source offset, pointer-field offset, resolved target (or `INVALID`), and operand
kind. This diagnostic format is separate from `strings.tsv`.

### Bounded compact-image discovery

`gbc-image-text.maude` complements pointer tracing when a linear data region has
not yet been identified by a code reference. It accepts an image rather than a
whole-ROM `GBStr` and bounds both each candidate read and the number of emitted
rows:

```maude
reduce gbImageScan(image, start, limit, maxBytes, maxSteps,
                   profile, codes, regions, includeTranslation, maxRows) .
```

The half-open scan range is `[start, start + limit)`, intersected with the
actual image. `maxBytes` is the maximum window size for every candidate;
`maxSteps` counts scanner iterations (candidate offsets), and `maxRows` counts
emitted candidates, not skipped bytes. A zero byte, step, or row budget returns
only the TSV header. Empty font codes or an empty font-region list also return the header
without decoding candidates. The scan uses a literal
table token as an anchor before constructing a window. For `dPrefixed`, the
anchor starts after the declared prefix, but strict completeness still includes
that prefix. The existing profile, font codes, and font regions supply all game
assumptions; this module has no Lufia-specific bytes or constants.

`gbImageRecordAt(image, start, limit, address, maxBytes, table, format,
translations)` is the strict counterpart for a known candidate address. It
returns `dfixedOk` only when the complete record fits in both the window and
the scan range; otherwise it returns `dfixedBad` with `invalid-format`,
`empty-region`, or `incomplete`. `gbImageWindow` and `gbImageRowTsv` expose the
bounded-window and single-candidate operations for focused diagnostics.

Discovery is intentionally noisier than pointer tracing: an anchored linear
scan can find graphics or data that merely resemble text. Candidates must still
be checked with disassembly or an emulator before extraction. The step budget is
important for exploratory whole-image scans: it limits work even when there are
no candidates. Unknown bytes remain `<hh>` rather than being silently assigned
characters.

### Strict fixed records

`gbc-dump.maude` also provides an explicit fixed-record API for callers that
need completeness checking rather than the best-effort `drowAt` view:

```maude
reduce dFixedRecord(rom, offset, length, table, translations) .
```

A complete record is `dfixedOk(file, length, rawBytes, text, translation)`.
An invalid or truncated input is `dfixedBad(file, reason)`, with reason
`invalid-length` or `truncated`. Accessors such as `dFixedComplete`,
`dFixedRaw`, `dFixedText`, and `dFixedError` make the result safe to inspect
without treating a short read as a complete string. The existing `dReadLength`
and `drowAt` behavior is intentionally unchanged for compatibility.

### Prefixed records and bounded strict reads

Some text engines put a font selector or other header before the actual text.
`dPrefixed(Prefix, BodyFormat)` describes that layout without game-specific
assumptions:

```maude
reduce dReadLength(bytes,
  dPrefixed(2, dTerminated(dterm(p(0), dtermNil), 256))) .
```

The prefix is included in the encoded length and in `dfixedOk` raw bytes, but
is not decoded as text. The body format has its own limit; the prefix does not
consume that limit. For example, a two-byte prefix followed by `80 81 00`
has length five and decodes to `AB` with a table containing `80=A` and `81=B`.

`dRecordAt(rom, start, stop, table, format, translations)` is the strict,
region-bounded counterpart to `drowAt`. The region is the half-open physical
interval `[start, stop)`, intersected with the actual ROM. It returns
`dfixedOk` only when the complete record, including its prefix and terminator,
is available inside that interval. Otherwise it returns `dfixedBad` with
`invalid-format`, `empty-region`, or `incomplete`. In particular, a terminator
just beyond `stop` cannot make an otherwise truncated record complete.
Structural completeness permits an empty terminated payload; font-guided
string tracing additionally rejects empty or font-unsupported bodies as noise.

`regionBytes` and `drowAtRegion` expose the bounded view for callers that
need the existing best-effort TSV behavior. `dumpRegion` now uses that view
for every read, so sequential records cannot consume bytes from the next
region. Call `dRecordAt` when incomplete records must be rejected rather
than rendered best-effort.

### Grouped and strided pointer tables

A flat pointer array reads consecutive pointer fields. Many text engines
instead store several language/record pointers in fixed-size groups. Use
`dumpPointersStrided` for that layout:

```maude
reduce dumpPointersStrided(
  rom, firstGroup, groupCount, slot, stride, dptrBankLE(1, 2),
  table, format, translations, false) .
```

`firstGroup` is the physical offset of the first group, `groupCount` is the
number of groups, `slot` is the pointer's byte offset within each group, and
`stride` is the complete group size. The pointer field must fit inside the
group; an invalid layout emits only the TSV header. The pointer scheme may be
absolute, base-relative, bank-relative, or split. Bank and CPU provenance is
resolved by the existing `DPointer` implementation.

The string-scanning counterparts are `tableRefsStrided`,
`tracePointerTableStringsStrided`, and
`tracePointerTableStringsStridedFont`. They preserve the actual pointer-field
address as the source location and apply the same font/profile checks as flat
pointer tables.

### Address provenance

`daddrFromFile`, `daddrFromCpu`, and `daddrFromPtr` return
`daddrOk(file, cpu, bank)` or `daddrBad`. Absolute and base-relative pointers
are interpreted as physical offsets; bank-relative and split pointers retain
their explicit CPU address and selected bank. `daddrFields` renders the three
coordinates as tab-separated fields, with `INVALID` in all three fields for a
failed resolution.

`traceCodeAddressTsv(rom, code, pointerScheme)` adds a separate diagnostic TSV
with these columns:

```text
source-file  source-cpu  source-bank  pointer-field
target-file  target-cpu  target-bank  kind
```

It uses the same bounded direct-reference rules as `traceStrings`; it does not
invent register dataflow or claim that every immediate is a pointer.

## Example

The following is the shape of an interactive Maude call. `rom`, `entries`,
`tblText`, and `bdfText` are caller-supplied values; `matches` and `regions`
come from the earlier font scan:

```maude
load gbc-string-scan.maude .

reduce traceCfgStringsFontTbl(
  rom, entries, 512, dptrBankLE(1, 2),
  tblText,
  dTerminated(dterm(p(0), dtermNil), 256),
  dtransNil,
  bdfText, matches, regions,
  true) .
```

The bank in `dptrBankLE(1, 2)` is used exactly as supplied. For code spanning
multiple mapped banks, use separate explicit bank/profile passes or an explicit
split-pointer table; the tracer does not invent register or MBC dataflow.

A pointer table can be traced without CFG entries:

```maude
reduce tracePointerTableStrings(
  rom, tableOffset, pointerCount, dptrAbsLE(2), profile,
  codes, regions, false) .
```

## Output contract

The output has the same columns as the existing dump APIs (the code block uses
`\t` to show tab separators):

```text
address	length	text	translation
0x00000020	3	AB	...
```

`address` is the physical file offset as `0x` plus eight hexadecimal digits.
`length` counts encoded bytes, including a `dPrefixed` header and the
terminator when the format has one; decoded text excludes both. Text escapes
tabs, newlines, carriage returns, and backslashes. Unknown
bytes remain visible as `<hh>` when the record has font evidence; a body with
no font-supported literal character is rejected. The optional translation
column is controlled by the final Boolean argument.

## Boundaries and validation

This is not a complete reverse dataflow analysis. It does not recover values
through registers, stack slots, arbitrary pointer arithmetic, compressed text,
or indirect jump tables. Immediate constants can resemble pointers; the font
and profile checks reduce noise but do not prove usage. Every candidate should
be checked against a disassembly or emulator trace before being treated as a
confirmed game string.

No game-specific `strings.tsv` is generated by the repository fixtures. A real
dump requires the copyrighted ROM (kept outside Git), the BDF, the `.tbl`, the
known font regions, and explicit code/pointer or CFG inputs.

The synthetic fixtures are in `tests/rom-image-tests.maude`. They cover direct
and table pointers, custom `.tbl` byte mappings, CFG input, font-region
rejection, unknown-byte preservation and unknown-only rejection, missing
terminators, exact TSV output, strict fixed-record completeness, prefixed
headers, bounded regions, absolute/bank-relative strided pointer tables, and
physical/CPU/bank provenance, compact-image windows, strict image-region
bounds, emitted-row and step budgets, unknown-byte preservation, prefixed-record
anchoring, and multi-byte table anchors:

```sh
cd tests
maude rom-image-tests.maude
```
