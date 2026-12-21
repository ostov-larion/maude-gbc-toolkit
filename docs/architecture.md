# Architecture and module map

## 1. Design goal

GBC Toolkit is a collection of executable Maude specifications for inspecting
and transforming Game Boy / Game Boy Color ROM data. It is not an emulator and
it is not an automatic game reverse-engineering oracle.

The core design rule is to keep **physical storage**, **CPU-visible mapping**,
and **game-specific interpretation** separate:

```text
raw bytes -> physical ROM offset -> CPU/bank mapping -> explicit profile
```

A decoder may report an unknown or invalid result. It must not turn a guessed
pointer, guessed bank, or guessed code range into a fact.

## 2. Module layers

### Byte and numeric foundation

| Module | Responsibility |
|---|---|
| `gbc-core.maude` | `GBStr`, byte strings, `at`, `slice`, `take`, `drop`, hex and dumps |
| `gbc-bits.maude` | bit operations, endian readers, CRC32, padding and comparison |
| `gbc-num.maude` | variable-length numbers used by patch formats |

`GBStr` is a flat associative byte sequence:

```maude
p(0) ∙ p(255) ∙ eps
```

Out-of-range `at` reads return `0`. This is convenient for total probes, but a
caller must use `gbLen`/range checks when distinguishing a real zero byte from
an absent byte.

### Cartridge and address mapping

| Module | Responsibility |
|---|---|
| `gbc-header.maude` | cartridge header, platform, ROM/RAM sizes, checksums, MBC labels |
| `gbc-banked.maude` | 16 KiB banks, physical offsets, CPU ROM windows, `MBCState` |
| `gbc-cfg.maude` | SM83 edges, explicit-entry CFG, xrefs, MBC snapshots |
| `gbc-sm83-transition.maude` | bounded `mod`/`rl` CPU/MBC1 transition semantics |

The ROM map used by the CFG is:

```text
CPU 0000–3fff -> physical bank 0
CPU 4000–7fff -> physical selected bank
CPU 8000+     -> not a ROM target
```

The selected bank is an explicit argument or an explicit `MBCState`; it is not
inferred from bytes.

### Interpretation profiles

| Module | Responsibility |
|---|---|
| `gbc-text.maude` | `.tbl`-style character tables and codecs |
| `gbc-romtext.maude` | explicit pointers, free-space and insertion helpers |
| `gbc-dump.maude` | bounded token/command text dumps, strict fixed records, and physical/CPU/bank address provenance |
| `gbc-gfx.maude` | basic 2bpp/4bpp tiles, palettes and ASCII art |
| `gbc-gfx-dump.maude` | layout-independent tile/map/PNG serialization |
| `gbc-gfx-profile.maude` | explicit graphics layouts, pointers, banks and compression |
| `gbc-music.maude` | APU events, notes and MIDI baseline |
| `gbc-music-profile.maude` | explicit engine command tables, rows, layouts and compression |
| `gbc-font.maude` | BDF/PSF/raw font parsing and tile insertion |
| `gbc-font-scan.maude` | BDF-guided nearest-neighbor tile classification and bounded font-region discovery |
| `gbc-string-scan.maude` | bounded direct-pointer string candidates, BDF/`.tbl` validation, TSV serialization, and address-provenance diagnostics |
| `gbc-rom-image.maude` | compact hex or native-binary ROM image with bounded byte windows |
| `gbc-image-header.maude` | image-backed title, header fields, and chunked checksum probes |
| `gbc-cfg-image.maude` | image-backed disassembly and explicit-entry CFG adapter |
| `gbc-rom-report.maude` | composable bounded header/disassembly/CFG report |
| `gbc-rom-report-file.maude` | standalone Maude batch report entry point |
| `gbc-rom-file.maude` | Maude `FILE` external-object binary ROM reader |
| `gbc-rom-cfg-file.maude` | binary reader plus image-backed CFG dependencies |

Music and graphics profiles are intentionally explicit. A byte pattern that
resembles a note, pointer, or compressed stream does not select a profile.

### Binary ROM source

`gbc-rom-file.maude` is the direct filesystem path for binary `.gb`/`.gbc`
inputs. It uses Maude's native `FILE` external object protocol: `openFile`,
`openedFile`, repeated `getChars`/`gotChars`, `closeFile`/`closedFile`, and
`fileError`. A full-size chunk requests another read; a short reply, including
an empty reply at exact EOF, closes the handle. The bytes remain in a native
`String`-backed `gbBinaryImage`, so the loader does not build a full recursive
`GBStr`. `gbc-rom-cfg-file.maude` loads the same reader with the image-backed
CFG dependencies.

External file operations are asynchronous. Run a reader with `erew`, not
`rew`, and enable the capability explicitly:

```sh
cd /home/user/maude-gbc-toolkit/tests
MAUDE_LIB=../maude \
  /home/user/maude-bin/maude -allow-files -no-banner rom-file-tests.maude
```

The final configuration contains either `gbFileLoaded(GBImage)` or
`gbFileFailed(String)`. The image can be observed with `gbRomReadImage` or
passed to `sm83ImageAnalyze` after the external rewrite has completed. The
analysis remains bounded and explicit-entry; file loading does not infer
code/data boundaries, dynamic MBC snapshots, or a complete full-ROM CFG.

### Standalone Maude batch report

`gbc-rom-report-file.maude` is a standalone Maude input file, not a driver
program. Edit its `reportRomPath`, `reportEntries`, `reportBudget`, and
`reportDisasm*` settings, then run one Maude process:

```sh
cd /home/user/maude-gbc-toolkit/maude
maude -allow-files -no-banner gbc-rom-report-file.maude
```

The file contains the `erew` command and the rules adapting `gbFileLoaded`
to `runResult(String)` or `gbFileFailed` to `runError(String)`. There is no driver-language logic in this path. The default seeds
are reset plus the five interrupt-vector candidates; an explicit `smEntry`
list replaces them. The report keeps header facts, linear disassembly, and
syntactic CFG separate, and records invalid, dynamic, illegal, and physically
truncated edges as diagnostics. It does not infer code/data boundaries or
dynamic MBC state. CFG and linear disassembly are bounded; the global
checksum remains a full-image scan.

### SM83 layer

`gbc-sm83.maude` contains:

- 256 base opcode specifications;
- all 256 CB-prefixed specifications;
- operands and encoded lengths;
- physical offset, CPU address, bank context, raw bytes and spec records;
- JR target calculation;
- flow classes for branches, calls, returns, restarts, stops, dynamic and
  illegal opcodes;
- instruction-count and byte-bounded deterministic disassembly APIs.

`gbc-cfg.maude` is a separate layer so linear decoding does not imply
reachability. CFG analysis starts from caller-supplied entries and a budget.
The image variant also provides linear/range disassembly and marks a
physically truncated instruction as `truncated` instead of fetching zero
bytes beyond the image during CFG exploration. Image disassembly TSV adds a
`complete`/`truncated` status column so an absent operand byte is not confused
with a real zero.

`gbc-sm83-transition.maude` is a third, system-level layer. It imports the CFG
metadata but owns an explicit abstract machine state and rewrite rules for a
bounded subset of CPU/MBC1 behavior. It is useful for proof fixtures about
fetch, selected 8-bit and 16-bit execution, `PUSH/POP rr` with AF masking,
RST stack/vector effects, flags, stack, interrupts, and bank effects. Opcode
and address-region selection use
ordered equations/conditional equations rather than nested dispatch ladders;
this still does not turn the CFG into a complete emulator.

## 3. Address and bank vocabulary

Use these terms consistently:

- **physical offset**: index in the ROM file, `0 <= offset < gbLen(ROM)`;
- **CPU address**: address visible to the SM83 CPU, normally `0x0000–0x7fff`
  for ROM code;
- **window-bank context**: the selected bank used for the `0x4000–0x7fff`
  window while following a path;
- **mapped bank**: the physical bank actually selected for a target address;
  fixed-window targets map to bank 0;
- **MBC snapshot**: an explicit `MBCState` such as `mbc(1, 0, 1)`, not a
  hidden mutable global.

An edge keeps the bank context needed to continue analysis. `smEdgeBank`
reports the actual mapped bank for display, including bank 0 for fixed-window
addresses.

## 4. Equations and rules

Most repository modules are `fmod` modules. Their equations define total or
bounded computations and are tested with `reduce`; these reductions are useful
for checking decoder, mapping, and normalization lemmas.

The transition module is intentionally different: it uses a `mod` with
`rl`/`crl` rules and supports `search`/`vu-narrow` over `smMachine(ROM, MBC,
CPU, Phase, RAM)`. Its current surface includes MBC1 mode/register algebra,
interrupt fields, stack helpers, selected dedicated instructions, generic
`LD`/ALU ranges, CB rotate/shift/`BIT`/`RES`/`SET`, and explicit
unsupported/illegal phases. Base instructions advance abstractly by one byte
and CB instructions by two bytes.

The transition module and flat-ROM CFG remain separate abstractions. A CFG
edge carries physical/CPU/bank provenance but no register values; a transition
witness carries register/phase state but is limited to the implemented rules
and fixture bound.

## 5. Safety boundaries

The toolkit deliberately does not provide:

- universal engine auto-detection;
- global code/data heuristics;
- complete implicit MBC bank tracking through arbitrary writes;
- a cycle-accurate CPU/GBC emulator;
- complete SM83 rewrite execution;
- scalable full-ROM reachability or indirect value analysis;
- a claim that every linear disassembly range is code.

The bounded transition module does provide an explicit MBC1 snapshot and
selected CPU-write behavior, but it is not complete dynamic MBC1 execution.
Any future profile or transition rule that changes a bank must preserve the
physical/CPU/bank provenance in its output. `gbc-string-scan.maude` is likewise
bounded: it scans explicit direct references and does not provide register
value-flow, indirect jump-table recovery, or proof of game string usage.

## 6. Test conventions

`tests/toolkit-tests.maude` is the functional proof suite for the current
obligations. Each former ground assertion is a pair of proof queries:
concrete BFS `search` and direct term-to-term `vu-narrow`. Additional symbolic
projection/branch obligations cover variable-bearing invariants. The runner
executes 626 functional queries in each mode, 59 transition `search` plus 58
transition `vu-narrow` obligations, 409 opcode-coverage queries in each mode,
and 20 compact-image/header/CFG/report/font/string-scan/fixed-record/provenance
`search` plus 20 corresponding `vu-narrow` obligations. The counterexample suite adds three expected
no-solution checks. `tests/run-tests.sh` also exercises the native binary
loader with `.gb` and `.gbc` fixtures, a 65,537-byte chunk/EOF file,
open-error handling, forced read-error handling, and compact image-backed
CFG/report observations. It rejects:

- missing proof witnesses;
- no-solution obligations;
- extra solutions where the bound is one;
- Maude warnings;
- fatal errors and stack overflows;
- failed binary-loader checks.

Large ROM checks are kept separate in `tests/tetris-header.sh`, because the
copyrighted image is an external input and is not committed to the repository.
