# Raw-ROM analysis workflow and limits

## 1. What the toolkit accepts

Most commands take a Maude term containing a byte string. A `.gb`, `.gbc`, or
attachment with a misleading `.txt` suffix is still just a sequence of bytes;
the filename extension does not determine the cartridge type.

A practical workflow is:

1. verify the file length and preserve its hash outside the Maude term;
2. load the foundational modules first;
3. run header and checksum probes;
4. select an explicit decoder/profile and bounded range;
5. record physical offsets, CPU addresses, and bank snapshots together;
6. run a regression or independent validation command;
7. label observations as probes, hypotheses, or externally confirmed facts.

For a single Maude batch process covering steps 1–5, edit the settings in
`gbc-rom-report-file.maude`: `reportRomPath`, `reportEntries`,
`reportBudget`, and `reportDisasm*`. Then run:

```sh
cd /home/user/maude-gbc-toolkit/maude
maude -allow-files -no-banner gbc-rom-report-file.maude
```

The report contains header/checksum facts, an optional linear disassembly
probe, and a bounded explicit-entry CFG with its seeds and instruction/
edge/state counts. Set `reportDisasmLimit` to zero to disable the linear probe
and `reportBudget` to zero to disable CFG exploration. The output is a bounded
probe, not proof that a seed is live code or that a whole bank is code. All
rules and settings are in Maude; no driver-language logic is involved.

For a repository checkout, run from the `maude/` directory because the
source files use relative `load` statements:

```sh
cd /home/user/maude-gbc-toolkit/maude
/home/user/maude-bin/maude gbc-cfg.maude
```

### Compact external-ROM source

The legacy `GBStr` API remains useful for small fixtures, but it expands a ROM
as a recursive byte term and is not the preferred source for a full image.
`gbc-rom-image.maude` supports two compact `GBImage` representations:
`gbImageFromHex` stores a normalized hexadecimal `String`, while
`gbImageFromBinary` keeps the native byte-oriented `String` returned by Maude's
`FILE` external object. Both paths materialize only the requested small
`GBStr` decoder window; the binary path does not convert the whole ROM to hex.

For direct binary loading, use `gbc-rom-file.maude` or
`gbc-rom-cfg-file.maude`:

```sh
cd /home/user/maude-gbc-toolkit/tests
MAUDE_LIB=../maude \
  /home/user/maude-bin/maude -allow-files -no-banner rom-file-tests.maude
```

The reader receives a filesystem path through `gbRomRead(String)`, opens it
with the native `FILE` object, reads repeated `getChars` chunks until the
short/empty EOF reply, closes the handle, and returns
`gbFileLoaded(GBImage)`. Open and read failures become `gbFileFailed(String)`.
Because external objects are asynchronous, the command must be `erew`; a
plain `rew` cannot satisfy the filesystem request. The repository test uses
both `.gb` and `.gbc` fixtures, including a 65,537-byte file to exercise the
normal and multi-chunk paths, plus error checks.

A hex or binary probe can then use `gbImageLen(romImage)`,
`sm83ImageDecodeOne(romImage, file, cpu, bank)`, and
`sm83ImageAnalyze(romImage, file, cpu, bank, budget)`. Image-backed header
and checksum probes are in `gbc-image-header.maude`; they read the small
header window and sum the global checksum in bounded chunks rather than
constructing a full recursive `GBStr`. `gbc-rom-report.maude` composes these
probes with image disassembly and CFG output. The image source removes the
full-ROM `GBStr` expansion from the analysis path, but analysis is still
bounded, requires explicit entries, and does not infer code/data or dynamic
MBC states. A physically truncated instruction is marked `truncated` by the
image CFG instead of being padded with fabricated bytes. Image disassembly
rows carry an explicit `complete`/`truncated` status column.

`gbc-cfg.maude` loads the SM83, banked, header, core, bits and standard-library
dependencies. The conceptual dependency order is listed below; the exact
`load` graph in the module files is the source of truth. Loading a higher-level
file that imports its dependencies is preferable to manually loading every
ancestor, which can otherwise produce harmless redefinition advisories.

## 2. Module loading order

Use this conceptual order when adding a new probe:

```text
gbc-core
  -> gbc-bits / gbc-num
  -> gbc-header / gbc-banked
  -> gbc-sm83
  -> gbc-cfg
  -> gbc-rom-image -> gbc-cfg-image
  -> gbc-image-header (image-backed header/checksum probes)
  -> gbc-rom-report (combines image header and image CFG)
  -> gbc-rom-file -> gbc-rom-cfg-file (native FILE source, `erew`)
  -> gbc-rom-report-file (standalone Maude batch entry point)
  -> gbc-sm83-transition (separate `mod`/`rl` layer when state execution is needed)
  -> optional text, graphics, font
  -> optional font-scan (BDF-guided candidate discovery)
  -> optional music or game profile
```

Do not load two experimental modules that define competing public operators or
module names in the same session unless the imports are intentional. A clean
Maude process per probe makes warnings and accidental state carry-over easier
to detect.

## 3. Header and checksum triage

Start with facts that need no interpretation:

- byte length;
- Nintendo logo/header fields;
- title and CGB/SGB flags;
- cartridge type, ROM-size code, RAM-size code;
- header checksum and global checksum.

Then inspect vectors and reset. A vector target is an encoded address in the
ROM header area; it is a useful entry candidate, not an automatic proof that
the target is live code under every bank state.

The independent `tests/tetris-header.sh` script is intentionally separate from
the repository's broad regression suite. It checks the provided Tetris DX image
against header/full-image/2bpp reductions without requiring the copyrighted ROM
to be committed.

## 3а. BDF-guided font candidates

`gbc-font-scan.maude` parses a supplied BDF String with the existing font
parser, classifies native 2bpp tiles against adapted 8×8 glyph masks, and
groups adjacent matches into bounded candidate regions. Use `fontScanImage`
for a compact ROM image or `fontScan` for a flat fixture. `Threshold` is a
percentage, `Stride` is normally 16, and `MinTiles` rejects short runs. Blank
reference glyphs and blank candidate tiles are ignored. See
[`font-scan.md`](font-scan.md) for the complete API and result format.

This is a heuristic candidate search, not automatic proof of a font layout:
compression, tile maps, bank context, and game-specific text rendering remain
separate analysis questions.

## 4. Explicit-entry disassembly and CFG

A linear disassembly answers: “What instruction encodings do these bytes form
under this starting CPU address and bank context?”

An explicit-entry CFG answers: “Which bounded syntactic successors follow from
these caller-selected entries?”

Always choose:

- a seed list;
- a physical range or maximum byte/instruction budget;
- a bank/window snapshot;
- a policy for calls, conditional branches, returns, dynamic jumps, and illegal
  opcodes.

The current CFG is a flat-`GBStr` functional computation. It carries context in
its records, but it is not a CPU transition system. It deliberately remains a
bounded derived graph over explicit entries, byte ranges, and bank snapshots;
it does not attempt to infer a complete runtime machine from a ROM image.

For a small stateful execution question, use the separate
`gbc-sm83-transition.maude` layer. It can fetch through an explicit MBC1
snapshot and rewrite selected CPU/interrupt/stack/RAM transitions. Its generic
surface currently covers selected base and 16-bit pair operations,
`SCF`/`CCF`/`CPL`, `PUSH/POP rr` with AF masking, selected conditional
`CALL`/`RET`, RST stack/vector effects, and all CB group shapes, but legal
opcodes outside that
surface are classified as unsupported. Opcode and memory-region dispatch are
expressed with ordered equations instead of nested conditional ladders. It is
a bounded proof model, not a replacement for the CFG and not a full emulator.

## 5. Interpretation boundaries

The bounded ROM tools do **not** perform a global code/data heuristic. In
particular they do not claim that:

- every byte in a selected bank is code;
- every opcode-looking byte sequence is an entry point;
- `00`/`FF`, ASCII, pointer-like words, or padding delimit code reliably;
- a bank selected by a sample is the bank selected by all runtime paths;
- an engine profile is identified merely from a familiar byte pattern;
- a linear bank-2 or bank-3 sample is proven executable code.

A linear sample is exactly that: a selected byte range decoded from a chosen
origin and mapping. It becomes stronger evidence only when an explicit seed,
control-flow edge, runtime trace, emulator result, or independently documented
entry convention supports it.

## 6. Boundedness and resource use

Bounds are part of the result. State them in notes and commands:

```text
image prefix: 0x00000–0x0ffff
seed:         (0x0100, CPU 0x0100, window bank 1)
budget:       N instructions / M bytes
```

A full 512 KiB recursive CFG over a flat associative byte string can exceed
available resources. The repository's full-image attempt was terminated by the
OS (`status=137`), so it must not be cited as a completed result. Prefer smaller
prefixes, explicit seeds, one bank/window at a time, and optimized
representations when increasing coverage.

## 7. Test workflow

### Regression suite

```sh
cd /home/user/maude-gbc-toolkit
tests/run-tests.sh /home/user/maude-bin/maude
```

The functional suite currently runs 626 obligations twice: once with
concrete breadth-first `search` and once with direct term-to-term `vu-narrow`,
for 1,252 proof witnesses. The transition suite adds 59 `search` and 58
`vu-narrow` bounded obligations, for 117 additional witnesses. The opcode
coverage suite adds 409 queries in each mode, including 20 inventory checks and
399 generic-base/CB dispatch witnesses. The image suite adds 14 queries in each
mode for compact image access, flat/image header parity, image disassembly,
truncated CFG diagnostics, report composition, and BDF-guided font scanning. The separate counterexample
suite expects three `No solution` results. The validated full run has no unexpected
no-solution obligations, warnings, or fatal errors. Treat these counts as a
snapshot of the current suite, not as a universal guarantee after local edits.

### Independent Tetris probe

```sh
tests/tetris-header.sh \
  "/home/user/uploads/Tetris DX (World) (SGB Enhanced) (GB Compatible).gbc.txt" \
  /home/user/maude-bin/maude
```

This should be run after changes affecting bytes, headers, graphics, or shared
helpers. The current attached image passed all 24 proof witnesses: 12 concrete
`search` obligations and 12 direct `vu-narrow` obligations.

### Quality gate for a change

```sh
git diff --check
/home/user/maude-bin/maude -no-banner maude/gbc-sm83-transition.maude
tests/run-tests.sh /home/user/maude-bin/maude
```

If a probe is intentionally resource-bounded, include the bound and the exact
result in the analysis note. Do not replace a failed full-image experiment with
an unqualified claim of success.
