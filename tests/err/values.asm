; values that do not fit
        * = $1000
        lda #-129
        lda #256
        lda $10000
        bne $2000
        .word -1
        .byte 256
        .char 128
        lda #"ab"
        stx $1234,y
