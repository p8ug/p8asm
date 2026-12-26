; p8asm: what a build of the module has.  A program that wants it otherwise has a
; file of this name of its own, before this one in the compiler's -srcdirs (p8lib:
; replaceable).  What is switched off is not in the program at all.

p8asm_features {
    %option ignore_unused

    ; The names and the macros' lines are in extended memory (the library's xmem), not
    ; in main memory: p8asm_sym.init_xmem(address, size) says where.  Slower, and for
    ; a machine whose main memory is full.
    const bool XMEM_NAMES = false

    ; The 45GS02's instructions (the MEGA65's processor), after .cpu "45gs02" or with
    ; p8asm.start_45gs02.
    const bool CPU_45GS02 = false

    ; The 65816's instructions, after .cpu "65816" or with p8asm.start_65816.  Addresses
    ; in the program stay 16 bits: a program in one bank.
    const bool CPU_65816 = false
}
