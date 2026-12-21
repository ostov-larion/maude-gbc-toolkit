# Bounded SM83/MBC1 transition model

`maude/gbc-sm83-transition.maude` is the toolkit's executable system-level
layer. It is intentionally separate from the functional decoder/CFG modules:
`gbc-sm83.maude` describes instruction metadata, while this module rewrites a
small abstract machine state.

This document is a scope statement as well as a usage note. The model is a
bounded proof foundation, not a cycle-accurate emulator, a complete SM83
interpreter, or a hardware-equivalence proof.

## Loading and validation

Start a clean Maude process. The transition file loads `gbc-cfg.maude` and its
dependencies:

```sh
cd /home/user/maude-gbc-toolkit
ulimit -s unlimited
/home/user/maude-bin/maude -no-banner maude/gbc-sm83-transition.maude
```

Run the executable proof fixtures through the repository harness:

```sh
tests/run-tests.sh /home/user/maude-bin/maude
```

The current regression snapshot is:

| Suite | Result |
|---|---:|
| `tests/toolkit-tests.maude` | 626 `search` + 626 `vu-narrow` = 1,252 proof witnesses |
| `tests/transition-proof-tests.maude` | 59 `search` + 58 `vu-narrow` = 117 proof witnesses |
| `tests/opcode-coverage-tests.maude` | 409 `search` + 409 `vu-narrow` = 818 inventory/dispatch obligations |
| `tests/rom-image-tests.maude` | 20 `search` + 20 `vu-narrow` = 40 compact-image/header/CFG/report/font/string-scan/fixed-record/provenance checks |
| `tests/rom-file-tests.maude` | native FILE, chunk/EOF, error, and image-CFG checks |
| `tests/transition-counterexample-tests.maude` | 3 expected `No solution` results |

The transition suite covers ground paths and symbolic projections for MBC1
mapping, equation-based memory-map helpers, interrupt dispatch, selected control
flow, generic base/CB groups, `SCF`/`CCF`/`CPL`, selected 16-bit pair
operations, `PUSH/POP rr` with AF flag-nibble masking, RST stack/vector
behavior, and explicit unsupported/illegal classification.

## Machine state

The main constructor is:

```maude
smMachine(ROM, MBC, CPU, Phase, RAM)
```

`MBC` is an explicit MBC1 snapshot with raw register fields:

```maude
mbc1(ramEnable, lowRom, highRom, mode)
```

The model normalizes the register domains for bounded reasoning and derives:

- the effective low five ROM bits, with raw zero remapped to bank one;
- the fixed-window bank and switchable-window bank for modes zero and one;
- the external-RAM bank in RAM-banking mode;
- physical ROM/RAM offsets for CPU-visible addresses.

`CPU` contains PC, SP, the eight 8-bit registers, IME, HALT/STOP flags, and
five-bit IE/IF interrupt fields:

```maude
smCpu(PC, SP, smRegs(A, F, B, C, D, E, H, L),
      IME, Halted, Stopped, IE, IF)
```

`Phase` keeps fetch separate from execution. `RAM` is a compact byte image used
by bounded stack and `(HL)` probes. A separate `SM83Memory` constructor provides
explicit VRAM, WRAM, OAM, I/O, HRAM, and external-RAM map helpers, plus shared
bus read/write helpers for the direct memory forms. It is still not a complete
hardware bus model for every CPU transition.

## Implemented transition surface

### Fetch and interrupts

Fetch reads the current CPU-visible ROM byte through the MBC1 mapping. `0xCB`
fetches a second byte and enters a CB execution phase. The interrupt helper
models the five standard request bits, lowest-bit priority, vector selection,
request clearing, stack push, and IME clearing during service.

The transition is abstract: it does not model machine cycles, bus contention,
or peripheral timing. The model records explicit contracts for `EI`/`DI`,
`HALT`/`STOP`, `RETI`, interrupt priority, and the HALT-bug boundary; the
HALT-bug byte-duplication timing itself remains outside the model.

### Generic base and CB groups

The current generic base rule covers:

- `0x04/0x05`-style `INC`/`DEC` register and `(HL)` forms, with Z/N/H and
  carry preservation;
- immediate `LD r,d8` forms and immediate `ADD`/`ADC`/`SUB`/`SBC`/`AND`/`XOR`/`OR`
  groups;
- accumulator `RLCA`, `RRCA`, `RLA`, and `RRA` with their Z=0 flag behavior;
- `0x40–0x7F` `LD r,r'`, except `HALT` (`0x76`);
- `0x80–0xBF` `ADD`, `ADC`, `SUB`, `SBC`, `AND`, `XOR`, `OR`, and `CP` register/
  `(HL)` groups;
- Z/N/H/C updates for those 8-bit arithmetic and ALU groups;
- `(HL)` reads and writes using the bounded RAM image;
- ordered equation/conditional-equation dispatch for opcode classes and
  address-space regions, avoiding nested opcode or address ladders.

The CB rule covers all second-byte group shapes through common helpers:

- rotate/shift group: `RLC`, `RRC`, `RL`, `RR`, `SLA`, `SRA`, `SWAP`, `SRL`;
- `BIT` flag behavior;
- `RES` and `SET` register and `(HL)` effects.

The current proof fixtures exercise a CB rotate, CB `BIT`, base and immediate
`LD`, register and immediate ALU operations, `INC`, `DEC`, accumulator rotates,
`LD HL,d16`, `INC BC`, `ADD HL,rr`, `PUSH BC`, `POP BC`, `PUSH AF`, `POP AF`,
`SCF`, `CCF`, `CPL`, conditional `CALL NZ,a16`, conditional `RET NZ`, skipped
conditional `CALL Z` and `RET Z`, `RST 08`, and `RETI`. The PC model advances
by one byte for a
base, stack, conditional return, or RST operation, by two bytes for an immediate
or CB operation, and by three bytes for a 16-bit immediate load or conditional
call; this is not a timing model.

### Dedicated and classified opcodes

Selected dedicated rules remain separate from the generic groups, including
`NOP`, `STOP`, `JR`, `LD A,d8`, `CP d8`, `SCF`, `CCF`, `CPL`,
conditional/unconditional `JP`, `CALL`, `RET`, `RETI`, `JP (HL)`, `EI`, `DI`,
`HALT`, and `LD (a16),A`. Selected
conditional `CALL NZ/Z,a16` and `RET NZ/Z` phases cover taken and skipped
branches; selected pair phases implement `LD BC/DE/HL/SP,d16`, `INC/DEC rr`,
`ADD HL,rr`, and `PUSH/POP rr`; `POP AF` masks the lower flag nibble. The RST phase pushes the
return PC to bounded RAM and jumps to the fixed vector. These are selected
fixtures, not a claim that all stack or pair instructions are complete.

The machine-readable inventory covers every base and CB byte. Its validated
base counts are 143 generic, 102 dedicated, 11 metadata-illegal, and 0
unsupported; the CB page has 256 classified entries. The exhaustive coverage
suite checks the inventory predicates and all generic-base/CB dispatch witnesses.
A phase outside the byte-valued opcode domain enters `smUnsupportedState(value)`;
metadata-marked illegal opcodes enter `smIllegalState(opcode)`. They are not
silently treated as executable code.

## What this model does not establish

The following claims remain out of scope and are tracked in [`TODO.md`](../TODO.md):

- complete endpoint semantics for every dedicated base instruction, including
  all operand forms and exact flag behavior; inventory classification and a
  dispatch witness are not substitutes for those endpoint proofs;
- cycle accuracy, bus behavior, timer/serial/joypad/PPU/DMA state, VRAM/OAM
  access rules, speed switching, LCD modes, and CGB-specific registers;
- complete dynamic MBC1 execution from every CPU memory-write instruction and
  every runtime path;
- a compact representation capable of exploring a complete multi-bank ROM;
- abstract register/value analysis for `JP (HL)`, `CALL` tables, `RST`-like
  dispatch idioms, or computed bank writes;
- automatic evidence-based code/data separation;
- automatic game-specific text, compression, graphics, or audio-engine
  recovery.

A successful bounded `search` or `vu-narrow` witness proves only the stated
fixture path under the stated abstraction and bound. It does not upgrade the
whole ROM, the whole instruction set, or a game-specific engine to proven
coverage.

## Relationship to the decoder and CFG

Use `gbc-sm83.maude` and `gbc-cfg.maude` for explicit-entry decoding and
bank-aware syntactic CFG work. Use `gbc-sm83-transition.maude` when the question
requires a small executable state transition, such as:

1. fetch an opcode through an explicit MBC1 snapshot;
2. execute one selected instruction or CB operation;
3. observe register, flag, PC, stack, RAM, or interrupt changes;
4. search for a bounded proof witness or counterexample.

The two layers must not be conflated. A decoder/CFG result preserves physical
and CPU/bank provenance but has no register values. A transition witness has
register and phase state but is only as complete as the transition rules and
fixture bound.
