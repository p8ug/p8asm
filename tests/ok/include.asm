;! -a
; a file inside a file, and a file of bytes
        * = $5000
        lda #1
        .include "include1.inc"
        lda #inc_value
        jmp inc_label
        .binary "include.bin"
        .binary "include.bin", 2
        .binary "include.bin", 1, 3
        .byte $ff
