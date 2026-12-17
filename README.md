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
  the same; `ina`, `dea`, `bge` and `blt` are known.
- **Labels** with or without a colon, indented or not.  A name that starts
  with `_` is local: it belongs to the label before it.  `+` and `-` are
  labels without a name, reached with `+`, `++`, `-`, `--`.
- **`name = value`** and **`* = address`**.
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
- **`.cpu "6502"`**, `"65c02"`, `"w65c02"`; **`.end`**.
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
- A name can be used above the line that gives it its value.  When such a
  name turns out to fit in a byte, the instruction gets its short form, as
  with 64tass: for that the source is read once or twice more.
- Names are the same in capitals and small letters, unless asked
  otherwise (then instructions and directives are in small letters, as
  for 64tass).

## What is different from 64tass

- No lists, functions, strings as values or floating point numbers; no
  `.section`, `.for`, `.rept`, `.segment`, `.struct`; of the encodings
  only `none` and `screen`.
- An `.if` needs names that are defined above it.
- A macro that is used above its definition must be written as `#name` or
  `.name` there.
- A macro's arguments are 59 characters together, its lines are kept in
  the memory for the names.
- An address cannot go back to before bytes that are already written (`* =`
  to a lower address in the middle of a program): the program is written
  as it is made.  Room in between is filled with zeros, as 64tass does.
- A count or an address (`.fill`, `.align`, `* =`, the offset of
  `.binary`) needs names that are defined above the line.
- A name inside a block that is used above the block is read as one more
  pass over the source.
- A line is at most 255 characters, a name 47.
- When the first reading finds mistakes, names without a value are only
  said once those are gone.

## The module

With p8lib: add `p8asm` to the
project's `p8lib.toml`.  Without: give the compiler `-srcdirs` with `src`
and `io`.

```
%import p8asm

    const uword HEAP = 8192
    p8asm_sym.init(memory("symbols", HEAP, 0), HEAP)     ; where the names are kept
    p8asm_io.output_name = "@:game.prg"
    if p8asm.assemble("game.asm") {
        ; p8asm.first_address, p8asm.end_address, p8asm.passes
    } else {
        ; p8asm.errors of them were printed
    }
```

| | |
|---|---|
| `p8asm.assemble(name) -> bool` | assembles a source file; true without errors |
| `p8asm.case_sensitive`, `p8asm.ascii`, `p8asm.start_65c02` | options, set before: names in two cases; the source is ASCII and text becomes PETSCII (64tass's `-a`); the 65C02 from the start |
| `p8asm.errors`, `p8asm.passes`, `p8asm.any_output`, `p8asm.first_address`, `p8asm.end_address` | the result |
| `p8asm_sym.init(memory, size)` | the memory for the names and the macros' lines: 256 bytes, 13 for a name plus its length, a macro's lines as they are.  It can be anywhere |
| `p8asm_sym.first()`, `next(e)`, `get_name(e)`, `value(e)`, `flags(e)`, `scope_of(e)` | all names afterwards, for a list of labels |

**Its own source, output and errors.**  The module `p8asm_io` is
replaceable: a program has a module of that name of its own (`p8lib
srcdirs -own`, or a directory in front of `io` in `-srcdirs`), with a block
`p8asm_io` that has these:

| | |
|---|---|
| `open(name) -> bool` | start to read the source; called once for each pass |
| `readline() -> bool` | the next line into `p8asm_line.text`, ended by a 0; false when there is none.  At the end of an included file the lines of the one that included it follow |
| `include(name) -> bool` | go on with another file |
| `close()` | the pass is over |
| `binary_open(name) -> bool`, `binary_read() -> bool` (the byte in `binary_byte`), `binary_close()` | a file of bytes |
| `out_begin(address) -> bool`, `out_byte(value)`, `out_end()` | the program, one byte behind the other from that address on |
| `report(message, detail)` | an error in the line that was read last |

The one in `io/` reads and writes files with the library's `diskio` and
prints errors as `file:line: error: ...`.  `diskio` reads one file at a
time, so it closes a file for the one it includes and opens it again
afterwards.

The module builds with [p8p8](https://github.com/gillham/p8p8) (`p8c`) for
the Commander X16, the C64, the C128, the MEGA65 and the host.  With the
small driver `cli/asmtest.p8` it is about 22 KB on those machines.  For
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
  -l FILE       write the labels to a file (--labels)
  -q            print nothing but errors (--quiet)
```

The options are 64tass's, so a build line for one works with the other.

## Tests

`make test` assembles the sources of `tests/ok` with 64tass and with p8asm
and compares the programs, and checks what p8asm says about the ones in
`tests/err`.  `make x16` builds the module for the Commander X16 and does
the same in x16emu, with the sources as PETSCII.  `make check` builds it
for each 6502 machine.  `tests/time64.sh` times it on a C64 in VICE.

## Speed

On a C64 (1 MHz, PAL, in VICE's x64sc; `tests/time64.sh`), with the source
read from the disk by `diskio`, a line at a time:

| Source | | Quick disk | 1541 |
|---|---|---|---|
| every 65C02 instruction | 314 lines, 4.7 KB, 19 names, 2 passes | 3.7 s | 36 s |
| a program as `tools/gen_big.py` writes it | 1,839 lines, 34 KB, 349 names, 3.9 KB of program, 2 passes | 40 s | 4 min 6 s |

"Quick disk" is VICE answering the KERNAL's calls itself, so the time is
nearly all the assembler's: reading the larger source once takes 4 s
there, which leaves about 32 s for two passes, or 9 ms for a line in a pass
(4 ms for the lines of the first source, which have no names to look up).
With a 1541 as it is, reading the source once takes 101 s, and that is
done for each pass: the drive is 85 % of the time.

Measured on 2026-12-17; the programs were 64tass's in all four runs.

## What comes next

1. What a program that p8c wrote needs: `.section`, `.dint`, `.cerror`.
2. Where it is slow on the machine: the instruction's name and a name's
   entry are looked up in Prog8 now.
3. Names in extended memory, for sources that are larger than the
   machine's own memory has room for.

## Thanks

To Irmen de Jong for Prog8, and for
[cx16assem](https://codeberg.org/irmen/cx16assem), whose test of every
instruction is used here (`tests/README.md`).
