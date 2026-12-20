# Game Boy / Game Boy Color music profile research

This note records the design decision behind `maude/gbc-music-profile.maude`.
It is intentionally a format boundary document, not a claim that all GB/GBC
music shares one tracker binary format.

## Findings

* **hUGE/hUGEDriver/UGE is one engine family.** Its data model has patterns,
  orders, instruments, waves and routines, but that model describes projects
  using that driver. It is not a commercial-ROM standard and cannot be used as
  a universal decoder.
* **Game Freak audio is a different family.** Pokémon Red/Blue and the
  Crystal-era disassemblies describe their own channel headers, channel
  pointers and command vocabulary: notes/rests, tempo, octave and note
  properties, volume/pitch operations, drums and channel-specific commands.
  The exact table and layout are game/engine-version data and must be supplied
  by that game's profile.
* **The Legend of Zelda: Link's Awakening has another opcode engine.** Its
  music streams have their own defaults, notes, pauses, speed/volume commands
  and loop behavior; they are not hUGEDriver rows.
* **GBT Player, Carillon and other homebrew/tracker engines are additional
  families.** Matching a byte range that looks like notes or a zero byte is not
  sufficient to select one of them.
* **GBS is not a tracker-row format.** A GBS file contains a header plus
  executable sound-driver code/data and init/play entry points. Reading a GBS
  container and decoding a tracker's patterns are separate profile layers.

Useful references used during the investigation:

* Pokémon Red/Blue audio overview:
  <https://www.mintlify.com/pret/pokered/game-systems/audio>
* Pokémon Crystal music commands:
  <https://pret.github.io/pokecrystal/music_commands.html>
* Adding a Crystal song (channel streams and `musicheader`):
  <https://github.com/pret/pokecrystal/wiki/Add-a-new-music-song>
* A documented Game Boy engine with channel pointers, notes, waits, jumps and
  subroutines:
  <https://hax.iimarckus.org/topic/11/>
* Link's Awakening sound-engine progress report:
  <https://zladx.github.io/posts/links-awakening-disassembly-progress-report-part-11>
* Link's Awakening matching disassembly:
  <https://github.com/gbbolt/linksawakening-gbbolt>
* hUGETracker overview:
  <https://nickfa.ro/wiki/HUGETracker>
* hUGEDriver format documentation:
  <https://github.com/SuperDisk/hUGEDriver/blob/master/doc/driver-format.txt>
* GBS format overview:
  <https://ocremix.org/info/GBS_Format_Specification>

## Implementation consequences

`gbc-music-profile.maude` therefore makes the following data explicit:

1. An ordered command table (`msNote`, `msWait`, `msTempo`, `msInstrument`,
   `msWave`, `msNoise`, effects and control-flow commands).
2. Operand width and endian for every command that has operands.
3. Physical pointer schemes reused from the text dumper: absolute,
   base-relative, bank-relative and split bank/address pointers.
4. Separate song/channel, order, pattern, instrument, wave and noise layouts.
5. A linear decoder (`mDecode`) that reports encoded records without silently
   following control flow, and a separate budgeted tracer (`mTrace`) for
   jumps, calls, returns and counted loops.
6. Explicit raw/RLE/LZSS compression profiles with separate physical encoded
   length and decoded limit fields.
7. Named engine labels (`gameFreakProfile`, `ugeProfile`, `carillonProfile`)
   that still require all descriptors as arguments. The labels do not perform
   automatic detection and do not hide a guessed opcode table.

The same physical-address rule applies to graphics: `address` is always a ROM
file offset and `length` is the encoded byte count. Graphics layouts, CGB
attribute maps and compression profiles are explicit for the same reason.

## Coverage boundary

This profile module is a reusable baseline, not a complete audio-engine model.
It can represent explicit command tables, channel/pointer layouts, bounded
traces, loops, and compression descriptors, but it does not automatically
recover or execute a commercial game's scheduler, channel state, bank writes,
APU timing, instruments, effects, or hardware interaction. A complete engine
must be selected and documented as a game-specific work package in
[`../TODO.md`](../TODO.md), with external trace or disassembly validation.
