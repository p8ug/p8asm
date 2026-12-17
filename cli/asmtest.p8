; A small driver for a 6502 machine: assembles TEST.ASM from the disk to TEST.PRG and
; says how it went.  (The tests use it to try the module on a machine; a program with
; a prompt of its own would look much the same.)

%import textio
%import diskio
%import p8asm
%zeropage basicsafe

main {
    const uword HEAP = 4096
    const uword FAR_HEAP = 32768
    ubyte[8] options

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
        ; options, a letter each, in the file TEST.OPT when there is one:
        ; L long branches, C names in two cases, 2 the 65C02
        if diskio.f_open("test.opt") {
            ubyte n = lsb(diskio.f_read(options, len(options) - 1))
            diskio.f_close()
            while n != 0 {
                n--
                when options[n] {
                    'l' -> p8asm.long_branches = true
                    'c' -> p8asm.case_sensitive = true
                    '2' -> p8asm.start_65c02 = true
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
        } else {
            txt.print_uw(p8asm.errors)
            txt.print(" errors")
        }
        txt.nl()
    }
}
