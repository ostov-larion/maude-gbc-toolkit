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
| `gbc-dump.maude` | bounded token/command text dumps |
| `gbc-gfx.maude` | basic 2bpp/4bpp tiles, palettes and ASCII art |
| `gbc-gfx-dump.maude` | layout-independent tile/map/PNG serialization |
| `gbc-gfx-profile.maude` | explicit graphics layouts, pointers, banks and compression |
| `gbc-music.maude` | APU events, notes and MIDI baseline |
| `gbc-music-profile.maude` | explicit engine command tables, rows, layouts and compression |
| `gbc-font.maude` | BDF/PSF/raw font parsing and tile insertion |

Music and graphics profiles are intentionally explicit. A byte pattern that
resembles a note, pointer, or compressed stream does not select a profile.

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

A system-level CPU/MBC transition theory is not part of the current flat-ROM
CFG. The CFG deliberately remains a bounded functional computation over
explicit entries and bank snapshots.

## 5. Safety boundaries

The toolkit deliberately does not provide:

- universal engine auto-detection;
- global code/data heuristics;
- implicit MBC bank tracking through arbitrary writes;
- a CPU emulator;
- a claim that every linear disassembly range is code.

If a future profile knows that a particular address write changes an MBC bank,
that behavior belongs in an explicit profile or transition-system module and
must preserve the physical/CPU/bank provenance in its output.

## 6. Test conventions

`tests/toolkit-tests.maude` is the proof suite for the current obligations.
Each former ground assertion is a pair of proof queries: concrete BFS
`search` and direct term-to-term `vu-narrow`. Additional symbolic
projection/branch obligations cover variable-bearing invariants. The runner
currently executes 626 queries in each mode. `tests/run-tests.sh` rejects:

- missing proof witnesses;
- no-solution obligations;
- extra solutions where the bound is one;
- Maude warnings;
- fatal errors and stack overflows.

Large ROM checks are kept separate in `tests/tetris-header.sh`, because the
copyrighted image is an external input and is not committed to the repository.
