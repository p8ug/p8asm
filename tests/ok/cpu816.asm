; .cpu "65816" and back
        * = $1000
        lda ($12),y
        .cpu "65816"
        rep #$20
        .al
        lda #$1234
        xba
        lda $123456
        phb
        .cpu "65c02"
        lda ($12)
        .cpu "65816"
        lda [$12],y
        .cpu "default"
        lda #1
        rts
