; A small driver for a 6502 machine: assembles TEST.ASM from the disk to TEST.PRG (on
; a Foenix F256: to TEST.PGZ, on a Picocomputer 6502: to TEST.RP6502) and says how it went.  (The tests use it to try the module on a machine; a program with
; a prompt of its own would look much the same.)

%import textio
%import diskio
%import p8asm
%zeropage basicsafe

main {
    const uword HEAP = 4096
    const uword FAR_HEAP = 32768
    const ubyte F256 = 25           ; sys.target on a Foenix F256
    const ubyte RP6502 = 5          ; ... and on a Picocomputer 6502
    ubyte[8] options
    ubyte[32] row

    ; the program's file as it is on the disk: lines of hex digits behind "file"
    sub show_file() {
        txt.print("\nfile\n")
        if not diskio.f_open(p8asm_out.name + (if sys.target == F256 or sys.target == RP6502 then 0 else 2))
            return
        repeat {
            ubyte n = lsb(diskio.f_read(row, len(row)))
            if n == 0
                break
            ubyte i
            for i in 0 to n - 1
                txt.print_ubhex(row[i], false)
            txt.nl()
        }
        diskio.f_close()
        txt.print("end")
    }

    sub start() {
        if p8asm_features.XMEM_NAMES {
            ; (a build with the names in extended memory: tests/xmem)
            void xmem.init()
            long names = xmem.reserve("p8asm", FAR_HEAP)
            if not xmem.require()
                return
            p8asm_sym.init_xmem(names, FAR_HEAP)
        } else
            p8asm_sym.init(memory("symbols", HEAP, 0), HEAP)
        p8asm_out.name = "@:test.prg"
        if sys.target == F256 {
            p8asm_out.name = "test.pgz"
            p8asm_out.pgz = true
        }
        if sys.target == RP6502
            p8asm_out.name = "test.rp6502"
        bool show = false
        ; options, a letter each, in the file TEST.OPT when there is one:
        ; L long branches, C names in two cases, 2 the 65C02, 4 the 45GS02, 8 the 65816, A the source is ASCII
        ; and text becomes PETSCII, X the program's file is shown afterwards in hex,
        ; S the program starts at its label "start"
        if diskio.f_open("test.opt") {
            ubyte n = lsb(diskio.f_read(options, len(options) - 1))
            diskio.f_close()
            while n != 0 {
                n--
                when options[n] {
                    'l' -> p8asm.long_branches = true
                    'c' -> p8asm.case_sensitive = true
                    '2' -> p8asm.start_65c02 = true
                    '4' -> p8asm.start_45gs02 = true
                    '8' -> p8asm.start_65816 = true
                    'a' -> p8asm.ascii = true
                    'x' -> show = true
                    's' -> p8asm.start_name = "start"
                    else -> { }
                }
            }
        }
        if p8asm.assemble("test.asm") {
            txt.print("ok ")
            txt.print_uwhex(p8asm.first_address, true)
            txt.spc()
            txt.print_uw(lsw(p8asm.end_address) - p8asm.first_address)
            txt.spc()
            txt.print_ub(p8asm.passes)
            if show
                show_file()
        } else {
            txt.print_uw(p8asm.errors)
            txt.print(" errors")
        }
        txt.nl()
    }
}
