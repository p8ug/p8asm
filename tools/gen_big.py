#!/usr/bin/env python3
"""Writes a source of about a thousand lines as a program for a C64 could look, for
timing the assembler: names for addresses at the top, routines with labels, local
labels and branches, calls forwards and backwards, tables and text.

Usage: tools/gen_big.py [routines] > big.asm      (default: 60 routines)
"""
import random
import sys

routines = int(sys.argv[1]) if len(sys.argv) > 1 else 60
r = random.Random(6502)
out = []
out.append("; a program for timing the assembler (tools/gen_big.py)")
out.append("        * = $0801")
out.append("        .word basicend, 10")
out.append("        .byte $9e")
out.append('        .text "2061", 0')
out.append("basicend .word 0")
out.append("        jmp main")
out.append("")
zp = ["ptr%d" % i for i in range(8)] + ["tmp%d" % i for i in range(8)]
for i, n in enumerate(zp):
    out.append("%-8s = $%02x" % (n, 0xfb - i if i < 4 else 0x20 + i))
consts = ["screen", "colours", "border", "background", "chrout", "getin", "width", "height"]
values = ["$0400", "$d800", "$d020", "$d021", "$ffd2", "$ffe4", "40", "25"]
for n, v in zip(consts, values):
    out.append("%-10s = %s" % (n, v))
out.append("")
out.append("main    ldx #$ff")
out.append("        txs")
for i in range(0, routines, 3):
    out.append("        jsr routine%d" % i)
out.append("        rts")
out.append("")
ops_zp = ["lda", "sta", "ldx", "stx", "ldy", "sty", "inc", "dec", "cmp", "adc", "ora", "and", "eor"]
for i in range(routines):
    out.append("; routine %d" % i)
    out.append("routine%d" % i)
    out.append("        lda #<table%d" % (i % 10))
    out.append("        sta %s" % zp[i % 8])
    out.append("        lda #>table%d" % (i % 10))
    out.append("        sta %s+1" % zp[i % 8])
    out.append("        ldy #0")
    out.append("_loop   lda (%s),y" % zp[i % 8])
    out.append("        beq _done")
    out.append("        sta screen+%d*width,y   ; a line of the screen" % (i % 25))
    out.append("        lda #%d" % (i % 16))
    out.append("        sta colours+%d*width,y" % (i % 25))
    out.append("        iny")
    out.append("        bne _loop")
    out.append("_done   %s %s" % (r.choice(ops_zp), r.choice(zp)))
    for k in range(r.randint(2, 6)):
        out.append("        %s %s" % (r.choice(ops_zp), r.choice(zp + ["state%d" % (i % 12), "counter"])))
    out.append("        ldx #%d" % r.randint(1, 200))
    out.append("-       dex")
    out.append("        bne -")
    out.append("        lda counter")
    out.append("        cmp #%d" % (i + 1))
    out.append("        bcc +")
    out.append("        jsr routine%d" % ((i * 7 + 3) % routines))
    out.append("+       inc border")
    out.append("        rts")
    out.append("")
out.append("counter .byte 0")
for i in range(12):
    out.append("state%d .byte %d" % (i, i))
for i in range(10):
    out.append('table%d .text "the text of table number %d", 0' % (i, i))
    out.append("        .byte %s" % ", ".join("$%02x" % r.randint(0, 255) for _ in range(16)))
    out.append("        .word %s" % ", ".join("routine%d" % r.randint(0, routines - 1) for _ in range(6)))
print("\n".join(out))
