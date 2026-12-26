;! --m65816
; .al, .as, .xl, .xs: how wide # is
        * = $2000
        lda #$12
        ldx #$12
        rep #$30
        .al
        lda #$1234
        adc #1
        and #1
        bit #1
        cmp #1
        eor #1
        ora #1
        sbc #-1
        lda #<$1234
        ldx #$12
        cop #1
        wdm #1
        pea #1
        .xl
        ldx #$1234
        ldy #1
        cpx #2
        cpy #later
        sep #$20
        .as
        lda #$12
        ldx #$1234
        .AL
        lda #1
        .xs
        ldx #1
        lda #1
        sep #$30
        .as
later   = $4321
        rts
