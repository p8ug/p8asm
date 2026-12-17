; sections that do not fit, and numbers with a fraction
        * = $1000
        .send
        .section one
        .byte 1
        .send
        lda #1.5
        .byte 2E3
        .dstruct point, 1
