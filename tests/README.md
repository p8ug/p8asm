# Tests

- `ok/*.asm`: sources that 64tass and p8asm must make the same program of
  (`run.sh`).  A first line `;! -a -c` has options for both.
- `err/*.asm`: sources with mistakes, and beside each what p8asm must say
  (`.txt`).
- `x16.sh`: the module built for the Commander X16 assembles the sources
  of `ok/` and `err/` in x16emu; the programs must be 64tass's, the
  messages the ones of the `.txt`.  With `OVERLAYS=1` the module is in
  four overlays (`overlays.p8inc`), its texts with it.  With `XMEM=1` the names
  are in extended memory (the switch in `xmem/p8asm_features.p8`), with `CPU45=1`
  the module has the 45GS02 (`cpu/45gs02`, for the sources whose names end in 45),
  with `CPU816=1` the 65816 (`cpu/65816`, the ones that end in 816);
  `time64.sh` takes it too, with a REU.
- `f256.sh`: the same on a Foenix F256 in MAME, for the sources of `ok/`
  that the module can write in the order of their addresses.  The program
  is a `.pgz` there; the driver shows the file in hex, and what it and
  64tass's put into memory must be the same (`tools/image.py`).
  `run.sh` tries the host's `.pgz` too.
- `rp6502.sh`: the same on a Picocomputer 6502 in rp6502-emu; the program
  is a `.rp6502`, whose lengths and check sums are tried too.  Then
  `rp6502/hello.asm`, a program for that machine, is assembled there and
  the ROM file started.

`ok/allopcodes.asm` is from [cx16assem](https://codeberg.org/irmen/cx16assem)
by Irmen de Jong, under the MIT licence:

> Copyright (c) 2021 Irmen de Jong
>
> Permission is hereby granted, free of charge, to any person obtaining a
> copy of this software and associated documentation files (the
> "Software"), to deal in the Software without restriction, including
> without limitation the rights to use, copy, modify, merge, publish,
> distribute, sublicense, and/or sell copies of the Software, and to permit
> persons to whom the Software is furnished to do so, subject to the
> following conditions:
>
> The above copyright notice and this permission notice shall be included
> in all copies or substantial portions of the Software.
>
> THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
> IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
> FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL
> THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
> LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING
> FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER
> DEALINGS IN THE SOFTWARE.
