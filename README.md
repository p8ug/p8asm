# p8asm

A 6502 and 65C02 assembler written in Prog8, for source in the syntax of
[64tass](https://tass64.sourceforge.net/).  It is a module that a program
imports (an editor or an IDE on the machine itself), and a command for the
computer where it is built.

It does a part of what 64tass does, and for that part it makes the same
bytes: the tests assemble every source with both and compare the programs.

Software licence: MIT, see `LICENSE`.

## What it takes

```
        * = $0801
        .word next, 10          ; a line of BASIC: 10 SYS 2061
        .byte $9e
        .text "2061", 0
next    .word 0

start   ldx #0
-       lda message,x           ; a label without a name ...
        beq +
        jsr chrout
        inx
        bne -                   ; ... and the way back to it
+       rts

chrout  = $ffd2
message .null "hello, world"
```

- **Instructions:** all of the 6502's and, after `.cpu "65c02"` (or with
  the option), the 65C02's.  Not `rmb`, `smb`, `bbr` and `bbs`: the 65816
  that many Commander X16s have does not have them.  `asl` and `asl a` are
  the same; `ina`, `dea`, `bge` and `blt` are known.  In a build that
  has them (see "Other processors"), the MEGA65's 45GS02 after `.cpu
  "45gs02"` and the 65816 after `.cpu "65816"`.
- **Labels** with or without a colon, indented or not.  A name that starts
  with `_` is local: it belongs to the label before it.  `+` and `-` are
  labels without a name, reached with `+`, `++`, `-`, `--`.
- **`name = value`** and **`* = address`**; `name :?= value` gives the
  value unless a line above gave the name one.
- **Expressions:** `+ - * / %`, `& | ^`, `<< >>`, `~`, parentheses; `==`
  (or `=`), `!=`, `<`, `<=`, `>`, `>=`, `&&`, `||`, `!`; `<`, `>` and
  `` ` `` in front for the low, the high and the bank byte of all that
  follows; numbers as `12`, `$0c`, `%1100`, `'c'`; `*` for the address of
  the line.  Values are 32 bits with a sign.
- **Data:** `.byte`, `.char`, `.word`, `.addr`, `.sint`, `.long`, `.text`,
  `.null`, `.ptext`, `.fill count[, value]`, `.align step[, value]`, `?`
  for room without a value.
- **Files:** `.include "file"` (four deep), `.binary "file"[, offset[,
  length]]`.
- **`.cpu "6502"`**, `"65c02"`, `"w65c02"`, `"45gs02"`, `"65816"`, `"default"`
  (the one of the options); **`.end`**.
- **`.if`** (`.ifne`), `.ifeq`, `.ifpl`, `.ifmi`, `.elsif`, `.else`,
  `.endif` (`.fi`), eight deep.
- **Blocks:** `name .block` ... `.bend` has names of its own, reached from
  outside as `name.inner`; a line inside sees the names around it.  `name
  .proc` ... `.pend` is the same for a routine, and a routine that no line
  asks for is left out of the program, as 64tass does.
- **Macros:** `name .macro [parameters]` ... `.endm`, used as `#name
  arguments`, `.name arguments` or `name arguments`.  `\1` to `\9` and
  `\parameter` in its lines are the arguments.  Labels in a macro are its
  own each time it is used (`here #name`: `here.label` from outside).
  Macros inside macros, four deep.
- **`.enc "screen"`**: text and characters as the screen's codes; `.enc
  "none"` as they are again.
- **Sections:** what is between `.section name` and `.send` is placed
  where `.dsection name` is, which can be below.
- **What p8c writes** (see "Programs that p8c writes"): `outer.inner =
  value` and `outer.inner .proc` from outside a block, `.dint`, `.cerror`
  and `.error`, `format("%d", value)` in a text, `name .struct` ...
  `.endstruct` as a pattern, names in UTF-8, and with the option long
  branches.
- A name can be used above the line that gives it its value.  When such a
  name turns out to fit in a byte, the instruction gets its short form, as
  with 64tass: for that the source is read once or twice more.
- Names are the same in capitals and small letters, unless asked
  otherwise (then instructions and directives are in small letters, as
  for 64tass).

## What is different from 64tass

- No lists, functions (but `format` with `%d`) or strings as values; no
  `.for`, `.rept`, `.segment`, `.dstruct`, `.union`; of the encodings only
  `none` and `screen`.
- A number with a fraction (`pi = 3.14159`) can be given to a name and
  nothing else: the name has no value.
- A far branch to an `rts` becomes the opposite branch over a `jmp`;
  64tass puts an `rts` of its own there.  The program does the same and is
  not the same bytes.
- A macro that is used above its definition must be written as `#name` or
  `.name` there.
- A macro's arguments are 59 characters together, its lines are kept in
  the memory for the names.
- With the output that writes the program as it is made (`out/stream`,
  for the 6502 machines), an address cannot go back to before bytes that
  are already written: `* =` to a lower address, or a section with bytes in
  it that is placed above.  Sections of variables are fine.  The output
  that keeps the program in memory (`out/memory`, the host's) has no such
  limit.
- A count or an address (`.fill`, `.align`, `* =`, the offset of
  `.binary`) needs names that are defined above the line.
- A name inside a block that is used above the block is read as one more
  pass over the source.
- A line is at most 255 characters, a name 47.
- A `.pgz` (`--c256-pgz`) always has the segment that says where the
  program starts; 64tass writes it only with `--output-exec`.  Room that
  the source leaves between addresses is zeros in the file, where 64tass
  starts a new segment.
- When the first reading finds mistakes, names without a value are only
  said once those are gone.  A mistake inside a `.proc` is said in the last
  pass, since the routine may be one that is left out.

## The module

With p8lib: add `p8asm` to the
project's `p8lib.toml`.  Without: give the compiler `-srcdirs` with `src`,
`io` and `out/stream` (or `out/memory`); for the Picocomputer 6502 `src`,
`io/rp6502` and `out/rp6502`.

```
%import p8asm

    const uword HEAP = 8192
    p8asm_sym.init(memory("symbols", HEAP, 0), HEAP)     ; where the names are kept
    p8asm_out.name = "@:game.prg"
    if p8asm.assemble("game.asm") {
        ; p8asm.first_address, p8asm.end_address, p8asm.passes
    } else {
        ; p8asm.errors of them were printed
    }
```

| | |
|---|---|
| `p8asm.assemble(name) -> bool` | assembles a source file; true without errors |
| `p8asm.case_sensitive`, `p8asm.ascii`, `p8asm.start_65c02`, `p8asm.long_branches` | options, set before: names in two cases; the source is ASCII and text becomes PETSCII (64tass's `-a`); the 65C02 from the start; a branch that is too far becomes the opposite one over a `jmp` |
| `p8asm.start_45gs02`, `p8asm.start_65816` | options: the 45GS02 or the 65816 from the start (64tass's `--m45gs02`, `--m65816`), in a build that has it |
| `p8asm.start_name` | option: the name of the label where the program starts, for a file that says so (a `.pgz`, a `.rp6502`); without it that is the first byte |
| `p8asm.errors`, `p8asm.passes`, `p8asm.any_output`, `p8asm.first_address`, `p8asm.end_address`, `p8asm.start_address` | the result.  `start_address` is set before `p8asm_out.end()` is called |
| `p8asm_sym.init(memory, size)` | the memory for the names and the macros' lines: 256 bytes, 13 for a name plus its length, a macro's lines as they are.  It can be anywhere |
| `p8asm_sym.first()`, `next(e)`, `get_name(e)`, `value(e)`, `flags(e)`, `scope_of(e)` | all names afterwards, for a list of labels |

**Its own source, output and errors.**  The modules `p8asm_io` and
`p8asm_out` are replaceable: a program has a module of that name of its own
(`p8lib srcdirs -own`, or a directory in front in `-srcdirs`).  The block
`p8asm_io` has these:

| | |
|---|---|
| `open(name) -> bool` | start to read the source; called once for each pass |
| `readline() -> bool` | the next line into `p8asm_line.text`, ended by a 0; false when there is none.  At the end of an included file the lines of the one that included it follow |
| `include(name) -> bool` | go on with another file |
| `close()` | the pass is over |
| `binary_open(name) -> bool`, `binary_read() -> bool` (the byte in `binary_byte`), `binary_close()` | a file of bytes |
| `report(message, detail)` | an error in the line that was read last |

and the block `p8asm_out` these:

| | |
|---|---|
| `const bool RANDOM` | false: the bytes are wanted in the order of their addresses, without gaps (the assembler fills them and refuses to go back).  true: they come as the source has them |
| `begin(address) -> bool` | the program's bytes follow; `address` is the first one's.  Called again when the program has to be written once more |
| `put(address, value)` | a byte |
| `end() -> bool` | that was all |

The one in `io/` reads files with the library's `diskio` and prints errors
as `file:line: error: ...`.  `diskio` reads one file at a time, so it
closes a file for the one it includes and opens it again afterwards.
`out/stream` writes the program to a file as it is made (`p8asm_out.name`,
`p8asm_out.load_address`), `out/memory` keeps all 64 KB and writes the file
at the end.

### A .pgz for the Foenix F256

With `p8asm_out.pgz = true` both output modules write a `.pgz`, the file
that the F256's `pexec` loads, and not a `.prg`:

    the byte $5a ("Z")
    segments: an address in three bytes, a length in three bytes (low byte
        first in both), then that many bytes
    a last segment of length 0: its address is where the program starts

A file can have any number of segments.  So `out/stream`, which does not
know the program's length while it writes, makes a segment of every piece
it writes (128 bytes at most, six more in the file for each), and
`out/memory` writes one segment.  The last segment has
`p8asm.start_address`.

A program with an output module of its own has the layout in the module
`p8asm_pgz` (in `src`, so it is always there):
`p8asm_pgz.SIGNATURE`, and `p8asm_pgz.segment(buffer, address, length)` and
`p8asm_pgz.start(buffer, address)`, which put the six bytes (`HEAD`) of a
segment's start, and of the last one, into a buffer.  Such a module writes
the signature in `begin()`, a segment for each piece of bytes as it has
them (or one for all of it when it knows the length at the end and can
still write in front), and the start with `p8asm.start_address` in `end()`.

### A .rp6502 for the Picocomputer 6502

On that machine the output module is `out/rp6502` (and the source module
`io/rp6502`, which differs from `io/` only in how the library's `diskio`
says that a file has ended there).  It writes the ROM file that the
machine loads:

    #!RP6502                    the first line; lines end in CR LF
    #>$length $crc              the group of chunks: so many bytes follow,
                                with this CRC-32 (zlib's)
    $address $length $crc       a chunk: so many bytes (1024 at most) for
    ...                         that address, then the bytes
    $fffc $002 $crc             the last chunk: where the program starts
                                (`p8asm.start_address`)

The group's line stands in front of what it counts, so `out/rp6502` leaves
room for it and writes it at the end (the system's files can go back);
`out/memory` writes the same file with `p8asm_out.rp6502 = true`.

A program with an output module of its own has the layout in the module
`p8asm_rp6502` (in `src`): `first_line(buffer)`, `group_line(buffer,
length, crc)`, `chunk_line(buffer, address, length, crc)` and
`start_chunk(buffer, address)` each put a line into a buffer and give its
length (`FIRST_LINE`, `GROUP_LINE`, `CHUNK_LINE` and `START_CHUNK` are
those lengths, `CHUNK` the 1024), and a check sum is `CRC_NEW`, then
`crc_add(crc, bytes, count)` for the bytes as they come, then
`crc_end(crc)`.  The group's check sum is over the chunks' lines and
their bytes, the start's chunk included.

On an F256 the source is read as it is (no `p8asm.ascii`, unless the
program is for a Commodore), and the library's `diskio` reads lines as the
X16's does, so `io/` is the same module there.

### In a program with overlays

The module's code can go into overlays (p8c's `%overlay`), block by block
or subroutine by subroutine; `tests/overlays.p8inc` is one way to cut it.
Its blocks have `%option overlay_data`, so the messages and the
instructions' tables (about 2 KB) are in the overlays with the code that
names them and not in main memory.  What that asks:

- `p8asm_line` stays in main memory.  It has `%option overlay_safe`:
  the other blocks hand it their texts, and it keeps a message as a copy
  (`p8asm_line.message`) before the message goes anywhere else.
- `p8asm_ops` goes into an overlay whole, or stays in main memory with its
  tables (about 600 bytes).
- `p8asm_io.report` gets its message in main memory, never in an overlay,
  so it can be anywhere (the detail is a name the module read, or the
  file name that `assemble` was given).  The message is
  `p8asm_line.message`, which the next error overwrites: a `report` that
  keeps messages copies them.
- `p8asm_io` and `p8asm_out` need no option.  One that has texts of its
  own and is in an overlay can take `%option overlay_data` under p8c's
  rules for it (`docs/OVERLAYS.md` there).

In a program without overlays the options say nothing.

### The names in extended memory

For a program with no main memory left for the names, a switch keeps them
in the library's `xmem` (a REU, the X16's banks, the MEGA65's or the
Picocomputer's extended memory).  It is set when the program is built, and
a program that does not set it has nothing of this in it.  The module
`p8asm_features` is replaceable; the program has its own:

```
p8asm_features {
    %option ignore_unused
    const bool XMEM_NAMES = true
}
```

and gives the module a region instead of memory:

```
    void xmem.init()
    long names = xmem.reserve("p8asm", 32768)
    if xmem.require()
        p8asm_sym.init_xmem(names, 32768)
```

The names, their chains (512 bytes of the region where main memory has
256) and the macros' lines are then all in the region, which is at most
64 KB.  Main memory holds a copy of one name (61 bytes) and 32 bytes of a
macro's line.  It costs about 3.8 KB of code on a C64, of which `xmem` is
a part that a program already using it has paid, and time: see Speed.
`p8asm_sym.init` is not for such a build.

## Other processors

The 45GS02 and the 65816 are switches of `p8asm_features` too, so that a
program does not carry what it does not ask for (about 1.5 KB for the
first and 2.2 KB for the second):

```
p8asm_features {
    %option ignore_unused
    const bool XMEM_NAMES = false
    const bool CPU_45GS02 = true
    const bool CPU_65816 = false
}
```

`cpu/45gs02`, `cpu/65816` and `cpu/all` have that file.  For the MEGA65
the first is in the directories that `p8lib.toml` names, so a program
built for that machine has its processor without doing anything; the host
has both.  A program for another machine that wants one has the module
itself.  (A program with a `p8asm_features` of its own needs the lines for
`CPU_45GS02` and `CPU_65816` now, with either value.)

### The 45GS02

With the switch, `.cpu "45gs02"` or `p8asm.start_45gs02` gives the instructions
with 64tass's names and forms:

- the Z register and the rest of the 4510: `ldz`, `cpz`, `inz`, `dez`,
  `phz`, `plz`, `taz`, `tza`, `tab`, `tba`, `tsy`, `tys`, `neg`, `asr`,
  `inw`, `dew`, `asw`, `row`, `phw`, `bsr`, `rtn` (`rts #n`), `map`,
  `eom`, `cle`, `see`, `jsr (addr)` and `jsr (addr,x)`, `stx addr,y`, `sty
  addr,x`, `lda (n,s),y`;
- `(zp),z` where the 65C02 has `(zp)`, and `[zp],z` through a pointer of
  four bytes;
- Q: `ldq`, `stq`, `adq`, `sbq`, `cpq`, `anq`, `orq`, `eoq`, `btq`, `inq`,
  `deq`, `asl q` and the other shifts, `asd`, `lsd`, `rld`, `rrd`, `ard`,
  `ind`, `ded` for memory;
- a branch that is too far is the processor's branch of 16 bits by itself.

`wai` and `stp` are names there, as for 64tass.  Not `rmb`, `smb`, `bbr`
and `bbs`, and none of 64tass's other names for the same instructions
(`tad`, `rlw`, `cpa`, ...).

### The 65816

With the switch, `.cpu "65816"` or `p8asm.start_65816` gives:

- the instructions: `rep`, `sep`, `xba`, `xce`, `phb`, `plb`, `phd`,
  `pld`, `phk`, `tcd`, `tdc`, `tcs`, `tsc`, `txy`, `tyx`, `jsl`, `rtl`,
  `jml`, `brl`, `per`, `pea`, `pei`, `mvn` and `mvp` (`mvn from,to`),
  `cop`, `wdm`, `jsr (addr,x)`, `jmp [addr]`;
- the forms `[dp]`, `[dp],y`, `n,s`, `(n,s),y`, and addresses of 24 bits
  (`lda $123456`, `sta $123456,x`): taken when the value is larger than 16
  bits, or asked for with `@l` in front (`@w` and `@b` ask for two bytes
  and one);
- `.al`, `.as`, `.xl`, `.xs`: whether `#` is 16 or 8 bits for the
  accumulator, and for x and y;
- with long branches, a branch that is too far is the opposite one over a
  `brl`.

Addresses in the program are 16 bits as before: a program in one bank (a
value can be larger: `.long`, the forms above).  Not `.autsiz`,
`.databank` and `.dpage` (the data bank is 0, the direct page is at 0),
and none of 64tass's other names (`swa`, `tas`, `clp`, ...).

The module builds with [p8p8](https://github.com/gillham/p8p8) (`p8c`) for
the Commander X16, the C64, the C128, the MEGA65 and the host.  With the
small driver `cli/asmtest.p8` it is about 28 KB on those machines.  For
the Picocomputer 6502 it needs an `p8asm_io` of the program's own.

## The command

```
make                    # build/p8asm
p8asm [options] source.asm

  -o FILE       the program's file (default: a.out)
  -b            without the load address in front (--nostart)
  -a            the source is ASCII: text becomes PETSCII (--ascii)
  -C            names in capitals and small letters are different (--case-sensitive)
  -c            the 65C02's instructions (--m65c02)
  --m45gs02     the 45GS02's instructions
  -x            the 65816's instructions (--m65816)
  --long-branch a branch that is too far becomes one around a jmp
  --c256-pgz    a .pgz, the Foenix F256's program file
  --rp6502      a .rp6502, the Picocomputer 6502's ROM file
  --output-exec=NAME  the label where a .pgz or .rp6502 starts (default: its first byte)
  -l FILE       write the labels to a file (--labels)
  -q            print nothing but errors (--quiet)
```

The options are 64tass's, so a build line for one works with the other.
(`--rp6502` is p8asm's own: 64tass has no such format.)

## Programs that p8c writes

[p8p8](https://github.com/gillham/p8p8)'s compiler writes its 6502 programs
as source for 64tass.  p8asm assembles that source to the same bytes: `make
p8c P8SOURCES="..."` builds Prog8 programs with `p8c` for the C64, the
Commander X16 and the MEGA65 and compares.  On 2026-12-17 that was 97 and
99 programs of p8p8's tests, all the same; on 2026-12-25 74 for the
MEGA65 (with `--m45gs02`, as p8c gives it to 64tass) and 87 for the
Commander X16 with a 65816 (`p8c -cpu 65816`, `--m65816`), all the same.

```
p8c -target c64 -asm hello.p8
p8asm -a -C --long-branch -o hello.prg hello.asm
```

Such a source is large for what it does (the library comes with it: 3,700
lines and 1,100 names for a program that prints a line), takes six or
seven passes (64tass: five) and more memory for names than a C64 has to
spare, so this is for the host, or for a machine with extended memory once
the names can live there.

## Tests

`make test` assembles the sources of `tests/ok` with 64tass and with p8asm
and compares the programs, and checks what p8asm says about the ones in
`tests/err`.  `make x16` builds the module for the Commander X16 and does
the same in x16emu, with the sources as PETSCII, once as one program and
once with the module in four overlays, and both again with the names in
extended memory, and the 45GS02's and the 65816's sources with a build
that has that processor.  `make f256` does it on a Foenix F256 in MAME, where the
program is a `.pgz` (it needs p8p8's `tests/f256run.sh`: see
`tests/f256.sh`).  `make rp6502` does it on a Picocomputer
6502 in rp6502-emu, where the program is a `.rp6502`, and starts one such
ROM file.  `make check` builds it
for each 6502 machine.  `tests/time64.sh` times it on a C64 in VICE, `tests/p8c.sh` compares
programs that p8c writes.

## Speed

On a C64 (1 MHz, PAL, in VICE's x64sc; `tests/time64.sh`), with the source
read from the disk by `diskio`, a line at a time:

| Source | | Quick disk | 1541 |
|---|---|---|---|
| every 65C02 instruction | 314 lines, 4.7 KB, 19 names, 2 passes | 3.7 s | 36 s |
| a program as `tools/gen_big.py` writes it | 1,839 lines, 34 KB, 349 names, 3.9 KB of program, 2 passes | 42 s | 4 min 8 s |
| the same, the names in a REU (`XMEM=1`) | | 52 s | 4 min 19 s |

"Quick disk" is VICE answering the KERNAL's calls itself, so the time is
nearly all the assembler's: reading the larger source once takes 4 s
there, which leaves about 34 s for two passes, or 9 ms for a line in a pass
(4 ms for the lines of the first source, which have no names to look up).
With a 1541 as it is, reading the source once takes 101 s, and that is
done for each pass: the drive is 85 % of the time.

With the names in a REU every name that is looked up is fetched from it:
9.5 s more for this source, a quarter of the assembling.  Other extended
memory was not timed.

Measured on 2026-12-17 (the first source before the third tier of
directives was added); the programs were 64tass's in all runs.

## What comes next

1. Where it is slow on the machine: the instruction's name and a name's
   entry are looked up in Prog8 now.
2. Names in extended memory, for sources that are larger than the
   machine's own memory has room for.

## Thanks

To Irmen de Jong for Prog8, and for
[cx16assem](https://codeberg.org/irmen/cx16assem), whose test of every
instruction is used here (`tests/README.md`).
