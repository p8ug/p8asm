; an instruction of the 65C02 without asking for that processor
        * = $1000
        stz $10
        lda ($10)
        bra *
        phx
        inc a
        .cpu "65816"
        lda 5/0
