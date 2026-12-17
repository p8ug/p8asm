; A small driver for a 6502 machine: assembles TEST.ASM from the disk to TEST.PRG and
; says how it went.  (The tests use it to try the module on a machine; a program with
; a prompt of its own would look much the same.)

%import textio
%import p8asm
%zeropage basicsafe

main {
    const uword HEAP = 4096

    sub start() {
        p8asm_sym.init(memory("symbols", HEAP, 0), HEAP)
        p8asm_io.output_name = "@:test.prg"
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
