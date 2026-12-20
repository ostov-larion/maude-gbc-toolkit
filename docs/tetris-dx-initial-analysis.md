# Tetris DX (World) — initial ROM triage

Input: the attached `Tetris DX (World) (SGB Enhanced) (GB Compatible).gbc.txt`.
The `.txt` suffix is misleading: the attachment is a raw Game Boy Color ROM
image, not a text dump. The repository does not copy the ROM into source
control.

## Header and image identity

| Field | Value |
|---|---|
| Physical size | 524288 bytes |
| ROM banks | 32 × 16 KiB |
| Title | `TETRIS DX` |
| CGB flag | `0x80` — CGB-compatible |
| SGB flag | `0x03` |
| Cartridge | `MBC1 + RAM + BATTERY` |
| Header ROM size | 512 KiB |
| External RAM | 8 KiB |
| Header checksum | `0x30`, verified |
| Global checksum | `0xc800`, verified |

The existing independent `tests/tetris-header.sh` smoke test was run against
the attachment and passed all 24 proof witnesses (12 properties checked by
both `search` and `vu-narrow`).

## Fixed-bank entry points

The reset entry at physical offset/CPU address `0x0100` is:

```text
0x0100  00             NOP
0x0101  c3 50 01       JP 0x0150
```

The interrupt vectors currently contain these explicit jumps:

```text
CPU 0x0040 / file 0x0040   JP 0x0290
CPU 0x0048 / file 0x0048   JP 0x02a9
CPU 0x0050 / file 0x0050   JP 0x0c5c
CPU 0x0058 / file 0x0058   JP 0x0bc3
```

The reset routine begins at `0x0150` and starts with `DI`, LCD/interrupt
register setup, calls to `0x1380` and `0x130b`, and calls through the
switchable window at CPU address `0x4000`. For the initial MBC1 snapshot the
switchable bank is therefore represented as bank 1 while the fixed window
remains bank 0.

The decoder output below carries the explicit bank-1 window snapshot through
these fixed-bank entries (`bank=1`); the CPU addresses below `0x4000` still
map to physical bank 0. The distinction matters when a later edge enters the
switchable `0x4000–0x7fff` window.

Selected SM83 output from the new decoder:

```text
0x00000100  0x0100  bank=1  NOP
0x00000101  0x0101  bank=1  JP a16 {0x0150}
0x00000150  0x0150  bank=1  DI
0x00000151  0x0151  bank=1  LDH (a8) {0xff00+0x80}
0x00000153  0x0153  bank=1  LDH (a8) {0xff00+0x81}
0x00000155  0x0155  bank=1  LD BC,d16 {0x0004}
0x00000158  0x0158  bank=1  CALL a16 {0x1380}
0x0000015b  0x015b  bank=1  CALL a16 {0x130b}
0x0000015e  0x015e  bank=1  JR NC,r8 {+49 -> 0x0191}
0x00000160  0x0160  bank=1  XOR A
0x00000161  0x0161  bank=1  LDH (a8) {0xff00+0x47}
```

The bank-1 window starts at physical offset `0x4000`, CPU address `0x4000`:

```text
0x00004000  0x4000  bank=1  LD A,(a16) {0xac0a}
0x00004003  0x4003  bank=1  CP d8 {0x04}
0x00004005  0x4005  bank=1  JR NZ,r8 {+78 -> 0x4055}
0x0000400c  0x400c  bank=1  JP C,a16 {0x4095}
0x00004022  0x4022  bank=1  CALL a16 {0x3f0c}
0x00004054  0x4054  bank=1  RET
```

## Explicit CFG probe

A 64 KiB working prefix (fixed bank 0 plus initial switchable bank 1) was
used for a bounded CFG probe. The seeds were the reset entry
`(file=0x0100, cpu=0x0100, bank=1)` and the bank-1 window entry
`(file=0x4000, cpu=0x4000, bank=1)`. The probe reached, among other edges:

```text
0x4005  JR NZ,+0x4e  -> 0x4055   bank 1
0x405b  CALL 0x50f0  -> file 0x50f0, bank 1
0x4098  RST 0x28     -> file 0x0028, bank 0
0x0033  JP (HL)      -> dynamic/unknown
```

This confirms that the physical/CPU/bank separation is needed immediately:
fixed-bank vectors and switchable-bank routines coexist in the first startup
paths. The CFG reports the actual mapped bank for fixed targets while
retaining the current window-bank context for subsequent switchable targets.

## Interpretation boundary

These linear ranges are evidence for entry points, not a global claim that
all bytes in the ranges are executable code. The full-image header/checksum
probe was run on all 512 KiB; the SM83/CFG probe deliberately used selected
ranges and a bounded two-bank prefix because the current `GBStr` representation
is a flat rewrite term and expanding a full-image CFG is unnecessarily
expensive. The ROM itself is not copied into the repository.

The CFG layer should be seeded with reset/vector entries explicitly and should
carry an MBC1 bank snapshot when following `0x4000–0x7fff` targets. Bank-switch
writes are not auto-detected from arbitrary bytes; they need an explicit MBC1
state/profile. The repository's transition module provides only a bounded
abstract CPU/MBC1 proof surface and has not been used here to claim full-ROM
execution, complete dynamic banking, or hardware behavior. See
[`transition-model.md`](transition-model.md) and [`../TODO.md`](../TODO.md).
