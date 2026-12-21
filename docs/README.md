# GBC Toolkit documentation

This directory is the maintained documentation set for the Maude GBC toolkit.
The top-level `README.md` is the quick-start and feature index; the documents
below define the analysis model and the reproducible workflows.

## Start here

1. [Architecture and module map](architecture.md)
2. [SM83 disassembler and bank-aware CFG](sm83.md)
3. [Bounded SM83/MBC1 transition model](transition-model.md)
4. [Raw-ROM analysis workflow](rom-analysis-workflow.md)
5. [BDF-guided font discovery](font-scan.md)
6. [Font-guided string discovery](string-scan.md)
7. [Tetris DX initial triage](tetris-dx-initial-analysis.md)
8. [Music profile research](gbc-music-profile-research.md)
9. [TODO and coverage ledger](../TODO.md)

## Scope and terminology

The toolkit has three deliberately different formal layers:

- **Functional specifications** in `fmod` modules compute deterministic values
  with equations. They define decoder, mapping, and normalization lemmas that
  can be checked by `reduce`.
- **Explicit analysis records** preserve the assumptions of a bounded probe:
  physical offset, CPU address, bank context, seed and budget.
- **Bounded transition rules** in `gbc-sm83-transition.maude` rewrite an
  explicit abstract CPU/MBC1 state for selected instructions and proof
  fixtures. This layer is partial and is not a complete emulator or a
  replacement for the decoder/CFG.

A ROM offset is always a physical file offset. A CPU address in
`0x4000–0x7fff` is incomplete without the mapped-bank context. The toolkit
never silently infers a game engine, code/data boundaries, or an MBC state from
arbitrary bytes.

## Maude-only batch report

Edit the settings in `maude/gbc-rom-report-file.maude` (`reportRomPath`,
`reportEntries`, `reportBudget`, and `reportDisasm*`), then run one Maude
process. There is no driver-language or shell logic in the report path:

```sh
cd maude
maude -allow-files -no-banner gbc-rom-report-file.maude
```

## Reproducible validation

From the repository root, run the full regression suite:

```sh
tests/run-tests.sh /home/user/maude-bin/maude
./tests/tetris-header.sh \
  "/path/to/Tetris DX (World) (SGB Enhanced) (GB Compatible).gbc.txt" \
  /home/user/maude-bin/maude
```

The first command runs the repository regression suite, including the
functional suite, bounded transition proofs, expected counterexamples, BDF
font-scan fixtures, bounded font-guided string-scan fixtures, and the native
Maude `FILE` binary-ROM loader checks. The second is an independent
full-image/header probe for the attached Tetris DX image; the ROM is
intentionally not stored in the repository.

The current transition snapshot is 59 concrete `search` plus 58 `vu-narrow`
obligations. The binary loader is exercised with `.gb` fixtures, including a
65,537-byte multi-chunk file, and the CFG check consumes the resulting compact
image. See [`transition-model.md`](transition-model.md) for its state and
opcode boundary, and [`../TODO.md`](../TODO.md) for the capability gaps tracked
by the project.

## Documentation rules

- Commands and signatures in these documents should be tested against Maude
  3.5.1 before being described as runnable.
- A result obtained from a linear byte range is called a **probe**, not proof
  that the whole range is executable code.
- Every bank-sensitive result records the physical offset, CPU address, and
  bank context together.
