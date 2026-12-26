; p8asm, the command: assembles a source file on the computer where it is built.
;
;       p8asm [options] source.asm
;
; Built for the host (p8c -target llvm64): it takes its options from the command line,
; as 64tass has them.

%import textio
%import strings
%import diskio
%import p8asm

main {
    ^^ubyte source = 0
    ^^ubyte labels_name = 0
    bool quiet = false
    const uword HEAP = 60000

    sub usage() {
        txt.print("usage: p8asm [options] source.asm\n")
        txt.print("  -o FILE       the program's file (default: a.out)\n")
        txt.print("  -b            without the load address in front (--nostart)\n")
        txt.print("  -a            the source is ASCII: text becomes PETSCII (--ascii)\n")
        txt.print("  -C            names in capitals and small letters are different (--case-sensitive)\n")
        txt.print("  -c            the 65C02's instructions (--m65c02)\n")
        txt.print("  --m45gs02     the 45GS02's instructions\n")
        txt.print("  -x            the 65816's instructions (--m65816)\n")
        txt.print("  --long-branch a branch that is too far becomes one around a jmp\n")
        txt.print("  --c256-pgz    a .pgz, the Foenix F256's program file\n")
        txt.print("  --rp6502      a .rp6502, the Picocomputer 6502's ROM file\n")
        txt.print("  --output-exec=NAME  the label where a .pgz or .rp6502 starts (default: its first byte)\n")
        txt.print("  -l FILE       write the labels to a file (--labels)\n")
        txt.print("  -q            print nothing but errors (--quiet)\n")
        sys.exit(2)
    }

    sub start() {
        p8asm_out.name = "a.out"
        uword n = 1
        uword count = sys.argc()
        while n < count {
            ^^ubyte arg = sys.argv(n)
            n++
            if arg[0] != '-' {
                if source != 0
                    usage()
                source = arg
            } else if strings.compare(arg, "-o") == 0 {
                if n == count
                    usage()
                p8asm_out.name = sys.argv(n)
                n++
            } else if strings.compare(arg, "-l") == 0 or strings.compare(arg, "--labels") == 0 {
                if n == count
                    usage()
                labels_name = sys.argv(n)
                n++
            } else if strings.compare(arg, "-b") == 0 or strings.compare(arg, "--nostart") == 0
                p8asm_out.load_address = false
            else if strings.compare(arg, "-a") == 0 or strings.compare(arg, "--ascii") == 0
                p8asm.ascii = true
            else if strings.compare(arg, "-C") == 0 or strings.compare(arg, "--case-sensitive") == 0
                p8asm.case_sensitive = true
            else if strings.compare(arg, "-c") == 0 or strings.compare(arg, "--m65c02") == 0
                p8asm.start_65c02 = true
            else if strings.compare(arg, "-x") == 0 or strings.compare(arg, "--m65816") == 0
                p8asm.start_65816 = true
            else if strings.compare(arg, "--m45gs02") == 0
                p8asm.start_45gs02 = true
            else if strings.compare(arg, "--long-branch") == 0
                p8asm.long_branches = true
            else if strings.compare(arg, "--c256-pgz") == 0
                p8asm_out.pgz = true
            else if strings.compare(arg, "--rp6502") == 0
                p8asm_out.rp6502 = true
            else if strings.startswith(arg, "--output-exec=")
                p8asm.start_name = arg + 14
            else if strings.compare(arg, "--cbm-prg") == 0 or strings.compare(arg, "--no-monitor") == 0 or (arg[1] == 'W' and arg[0] == '-') {
                ; (as 64tass has them: the format is that one, and there is no listing
                ;  or warning to leave out)
            }
            else if strings.compare(arg, "-q") == 0 or strings.compare(arg, "--quiet") == 0
                quiet = true
            else
                usage()
        }
        if source == 0
            usage()

        p8asm_sym.init(memory("symbols", HEAP, 0), HEAP)
        if not p8asm.assemble(source) {
            diskio.delete(p8asm_out.name)
            txt.print_uw(p8asm.errors)
            txt.print(" error(s)\n")
            sys.exit(1)
        }
        if labels_name != 0
            write_labels()
        if not quiet {
            if p8asm.any_output {
                txt.print("$")
                txt.print_uwhex(p8asm.first_address, false)
                txt.print("-$")
                txt.print_uwhex(lsw(p8asm.end_address - 1), false)
                txt.print(", ")
                txt.print_uw(lsw(p8asm.end_address) - p8asm.first_address)
                txt.print(" bytes, ")
            } else
                txt.print("no bytes, ")
            txt.print_ub(p8asm.passes)
            txt.print(" passes, ")
            txt.print_uw(p8asm_sym.count)
            txt.print(" names\n")
        }
    }

    ubyte[80] line

    ; every name that is known everywhere, as "name = $1234"
    sub write_labels() {
        if not diskio.f_open_w(labels_name) {
            txt.print("cannot write the labels\n")
            sys.exit(1)
        }
        uword e = p8asm_sym.first()
        while e != 0 {
            p8asm_sym.get_name(e)
            if p8asm_sym.scope_of(e) == 0 and p8asm_line.name[0] != '+' and p8asm_line.name[0] != '-' and (p8asm_sym.flags(e) & p8asm_sym.KNOWN) != 0 {
                ubyte n = 0
                while n < p8asm_line.name_len {
                    line[n] = p8asm_line.name[n]
                    n++
                }
                line[n] = ' '
                line[n + 1] = '='
                line[n + 2] = ' '
                line[n + 3] = '$'
                n += 4
                uword v = lsw(p8asm_sym.value(e))
                line[n] = hex(msb(v) >> 4)
                line[n + 1] = hex(msb(v) & 15)
                line[n + 2] = hex(lsb(v) >> 4)
                line[n + 3] = hex(lsb(v) & 15)
                line[n + 4] = '\n'
                void diskio.f_write(line, n + 5)
            }
            e = p8asm_sym.next(e)
        }
        diskio.f_close_w()
    }

    sub hex(ubyte nibble) -> ubyte {
        if nibble < 10
            return '0' + nibble
        return 'a' + nibble - 10
    }
}
