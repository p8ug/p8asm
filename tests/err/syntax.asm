; lines that are not understood
        * = $1000
        lda
        foo bar
        .byte 1 2
        .byte 1,
        .nosuch 1
        lda (1+2
        lda #
        .text "no end
        * $2000
        .include "nosuch.inc"
        rts 5
        lda $10,z
        !what
        .fill later
later = 5
