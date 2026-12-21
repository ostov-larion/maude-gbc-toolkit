# TODO and coverage ledger

This file is the source of truth for unfinished work behind the GBC Toolkit
assessment. It records the boundary between the current bounded proof
foundation and the requested end state. It is deliberately conservative: a
passing fixture is not counted as full hardware, game, or ROM coverage.

**Last reviewed:** 2026-12-20

Status vocabulary:

- **baseline** — useful implemented functionality exists, but it is not a
  complete game-specific or runtime analyzer;
- **partial** — a bounded or selected foundation exists and is executable;
- **absent** — no implementation currently satisfies the requested capability;
- **blocked** — the design is known, but the current `GBStr` representation or
  missing external evidence prevents scalable completion.

## Current validation snapshot

Validated with the local Maude 3.5.1 engine (`3.5.1+smc`):

```text
tests/toolkit-tests.maude             626 search + 626 vu-narrow = 1,252 witnesses
tests/transition-proof-tests.maude     59 search +  58 vu-narrow =   117 witnesses
tests/opcode-coverage-tests.maude     409 search + 409 vu-narrow =   818 obligations
tests/rom-image-tests.maude            20 search +  20 vu-narrow =    40 checks
                                       (including BDF font and string-scan fixtures)
tests/rom-file-tests.maude                                            native FILE/chunk/EOF/error/CFG checks
tests/transition-counterexample-tests.maude                         3 expected no-solution checks
```

The transition model and proof fixtures are intentionally still bounded. The
last full command is:

```sh
tests/run-tests.sh /home/user/maude-bin/maude
```

Re-run it after every change to the model, fixtures, or documentation claims
about counts.

## Requirement matrix

| # | Requested capability | Status | Current evidence | Exit condition for completion |
|---:|---|---|---|---|
| 1 | Full SM83 rewrite execution | **partial** | `gbc-sm83-transition.maude` has explicit CPU/phase state, a machine-readable 256-byte base/CB inventory, exhaustive generic-base/CB dispatch witnesses, selected dedicated rules, generic 8-bit `LD`/ALU/INC/DEC groups, `SCF`/`CCF`/`CPL`, selected 16-bit pair loads/increments/`ADD HL,rr`, `PUSH/POP rr` with AF masking, selected conditional `CALL`/`RET`, RST stack/vector effects, CB groups, interrupts, stack helpers, and explicit unsupported/illegal phases. | Every legal base and CB opcode has tested operand, flag, memory, PC, stack, interrupt, and timing semantics; inventory classification alone is not a substitute for dedicated endpoint proofs. |
| 2 | Complete dynamic MBC1 | **partial** | Bounded MBC1 register algebra, effective bank mapping, mode 0/1 ROM windows, external-RAM banking, ROM/RAM read/write helpers, and one CPU MBC-write path. | Every MBC1-relevant CPU write path updates a shared runtime snapshot; ROM/RAM reads, aliasing, forbidden values, mode changes, and bank limits are covered by exhaustive bounded properties. |
| 3 | GBC hardware state | **partial foundation** | CPU IE/IF/IME, interrupt vectors, abstract VRAM/WRAM/OAM/I/O/HRAM/external-RAM map, and stack/RAM images exist. | Add a coherent bus-visible state for PPU/LCD modes, timers, serial, joypad, DMA/HDMA, speed/key1, palette/VRAM/WRAM banking, boot/interrupt behavior, and documented timing or an explicit abstraction contract for each device. |
| 4 | Scalable full-ROM CFG | **partial** | `gbc-rom-image.maude` stores compact hex or native-binary `GBImage` data; `gbc-rom-file.maude` reads `.gb`/`.gbc` paths through native `FILE` objects; `gbc-cfg-image.maude` runs the explicit-entry CFG while materializing only the current instruction window. `gbc-rom-report-file.maude` provides a standalone Maude batch header/disassembly/CFG triage entry point, and truncated image instructions produce explicit diagnostics. The path has bounded regression checks, but still requires explicit seeds and does not execute dynamic MBC state. | Implement bounded multi-bank worklists with dynamic MBC snapshots, provenance, and reproducible resource limits; binary loading itself is implemented but does not imply scalable full-ROM analysis. |
| 5 | Indirect-jump/value analysis | **partial foundation** | Decoder/CFG marks `JP (HL)` dynamic; transition state has registers and `smHL`, but no abstract value-set or provenance analysis. | Add an abstract domain for register/flag/stack/bank values, transfer functions, jump-table recovery, call-target sets, join/widening, and sound unknown-target reporting. |
| 6 | Evidence-based code/data separation | **absent** | The toolkit requires explicit seeds/ranges and intentionally does not infer global code/data boundaries. | Define evidence records and a conservative classifier that combines explicit entries, CFG reachability, references, bank state, data consumers, compression/text signatures, and negative evidence without silently converting hypotheses into facts. |
| 7 | Data/compression analyzers | **baseline / partial** | Explicit graphics/music compression profiles, bounded dumps, pointer/layout helpers, and raw/RLE/LZSS profile primitives exist. `gbc-font-scan.maude` adds bounded BDF-guided nearest-neighbor candidate discovery for native 2bpp font tiles. | Add game-independent candidate discovery plus profile validation, decompression bounds, malformed-stream diagnostics, cross-reference provenance, and corpus-tested game-specific analyzers. |
| 8 | Text-engine analysis | **baseline / partial** | `.tbl` codecs, pointer/string helpers, bounded token/command dumps, and explicit terminator/profile support exist. `gbc-string-scan.maude` adds bounded font-guided direct-pointer and pointer-table candidate tracing with heuristic BDF/`.tbl` evidence and existing TSV output (including `<hh>` unknown bytes). `gbc-image-text.maude` adds bounded GBImage linear candidate scanning with explicit window, step, and row budgets. Neither path provides full register dataflow or proof of game string usage. | Model command operands, multi-byte terminators, MTE expansion, banked pointer tables, text call sites, complete reverse value analysis, and per-game engine control flow with tests and corpus validation. |
| 9 | Full audio-engine modeling | **baseline / partial** | APU register/event/MIDI baseline and explicit engine profiles for command tables, channels, pointers, loops, and compression exist. | Model a complete selected engine's runtime state: channel scheduling, tempo/ticks, instruments/waves/noise, effects, loops/calls/returns, hardware writes, bank switching, and validated rendering or trace comparison. |

## Work packages

### P0 — transition-model correctness

- [x] Enumerate every legal base opcode and every CB opcode against
      `gbc-sm83.maude`; mark each as dedicated, generic, illegal, or explicitly
      out-of-domain with a machine-readable reason.
- [x] Add exhaustive generic-base and CB dispatch witnesses for register and
      `(HL)` operand shapes, including the `LD (HL),(HL)`/`HALT` aliasing case.
- [ ] Add dedicated endpoint witnesses for every register, flag, memory, stack,
      and control-flow form; the current suite proves dedicated dispatch phases
      only for the 102 classified base opcodes.
- [ ] Complete flag semantics for 8-bit ALU, rotates/shifts, `INC`/`DEC`,
      16-bit arithmetic, `DAA`, and remaining flag-preserving ops; `SCF`,
      `CCF`, and `CPL` currently have bounded selected coverage.
- [ ] Extend the current immediate, pair, and restart semantics with complete
      stack, conditional-call/return, and memory-I/O instruction coverage and
      exact PC/stack effects for every supported form.
- [x] Specify the abstraction contract for `EI`, `DI`, `HALT`, `STOP`, RETI,
      pending interrupts, and the HALT bug instead of treating all as ordinary
      one-step flags. The contract is recorded by machine-readable equations;
      byte-duplication timing for the HALT bug remains outside the model.
- [x] Decide whether cycle timing is modeled or explicitly abstracted: timing
      is explicitly outside this transition model and timing-sensitive hardware
      is not claimed.
- [ ] Strengthen proof observers so each fixture checks the intended endpoint
      and cannot pass by executing zero-filled bytes after the fixture.

### P1 — dynamic MBC1 and hardware boundary

- [ ] Route all CPU-visible memory reads/writes through one bus abstraction;
      do not maintain separate unconnected ROM/RAM and `SM83Memory` paths.
- [ ] Cover MBC1 writes at `0000–1fff`, `2000–3fff`, `4000–5fff`, and
      `6000–7fff` from every instruction form that can write memory.
- [ ] Add exhaustive bounded properties for raw versus effective low-bank
      values, mode changes, high-bank aliasing, RAM enable, RAM-bank selection,
      and out-of-range accesses.
- [ ] Choose and document the hardware fidelity level for timers, LCD/PPU,
      DMA, serial, joypad, CGB speed/palette/VRAM/WRAM banks, and boot state.
- [ ] Add counterexamples for each deliberately unsupported hardware behavior.

### P2 — scalable ROM and indirect control flow

- [x] Prototype a compact immutable `GBImage` source and image-backed CFG;
      callers provide hex or native binary `String` data, and the image path
      avoids expanding a full recursive `GBStr`.
- [x] Add direct Maude-side binary `.gb`/`.gbc` loading through native `FILE`
      external objects. `gbc-rom-file.maude` handles chunked `getChars`, short
      EOF replies, close/open/read errors, and feeds a raw-String-backed
      `GBImage`; the repository fixture checks also exercise the image CFG.
- [x] Add image-backed header/checksum probes, linear/range disassembly, and
      explicit truncated-instruction diagnostics without expanding the full
      ROM into `GBStr`.
- [x] Add the composable bounded report module and standalone
      `gbc-rom-report-file.maude` batch entry point for header, disassembly,
      seeds, CFG/xref output, and limits, without driver-language logic.
- [ ] Build a bounded multi-bank CFG worklist over physical offsets plus MBC
      snapshots, with deduplication and explicit limits.
- [ ] Add abstract interpretation for register pairs, `HL`-based jumps, stack
      returns, dispatch tables, bank writes, and unknown values.
- [ ] Preserve evidence/provenance on every edge: ROM hash, physical offset,
      CPU address, bank snapshot, seed, budget, and reason for the edge.
- [ ] Define conservative code/data states (`code`, `data`, `mixed`,
      `unknown`) and record supporting and conflicting evidence.

### P3 — data, text, and audio engines

- [x] Add a bounded font-guided direct-pointer candidate tracer with explicit
      code/pointer evidence, heuristic BDF/`.tbl` evidence, font-region
      exclusion, the existing strings TSV serializer, strict fixed-record
      results, and physical/CPU/bank diagnostics. This is not complete dataflow
      or automatic game-engine discovery.
- [x] Add bounded GBImage candidate scanners that emit hypotheses with a
      caller-supplied profile and explicit resource budgets, rather than
      selecting a profile automatically. Linear candidates still require
      disassembly or emulator validation.
- [ ] Extend compression profiles with stream validation, decoded-size limits,
      malformed-input errors, and physical/decoded provenance.
- [ ] Extend text profiles with command grammars, operands, MTE, multi-byte
      terminators, pointer-table recovery, and call-site evidence.
- [ ] Select at least one real game audio engine and specify its complete
      channel/runtime state before claiming full audio support.
- [ ] Validate text, compression, graphics, and audio results against external
      tools or a documented disassembly, keeping copyrighted ROMs out of the
      repository.

## Documentation and release checklist

- [ ] Keep `README.md`, `docs/README.md`, `docs/architecture.md`,
      `docs/sm83.md`, `docs/rom-analysis-workflow.md`, and this file aligned
      with the actual test counts and module surface; the current transition
      snapshot is 59 search plus 58 vu-narrow obligations, plus the
      409+409 opcode-coverage and 20+20 compact-image/header/CFG/report/font/
      string-scan/fixed-record/provenance obligations. The runner also covers native FILE binary loading,
      chunk/EOF behavior, errors, and image-backed CFG/report observations.
- [ ] Update the transition-model document whenever a new opcode, hardware
      component, or proof fixture is added.
- [ ] Record a reproducible command, bound, result, and limitation for every
      full-ROM or external-ROM experiment.
- [ ] Run `git diff --check` and `tests/run-tests.sh /home/user/maude-bin/maude`
      before committing.
- [ ] Do not describe bounded witnesses as full SM83, full hardware, full-ROM,
      automatic code/data, or complete game-engine coverage.

## Explicit non-goals until the exit conditions above are met

The repository must not claim that it currently provides a cycle-accurate
emulator, complete SM83 execution, complete dynamic MBC1 runtime semantics,
complete GBC hardware, scalable full-ROM reachability, sound indirect-value
analysis, automatic code/data separation, universal text/compression discovery,
or a complete audio-engine model.
