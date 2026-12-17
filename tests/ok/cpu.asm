; the processor chosen in the source
        * = $6000
        lda ($10),y
        .cpu "65c02"
        lda ($10)
        stz $10
        bra next
        inc a
        dec a
        ina
        dea
        phx
        jmp ($1234,x)
        bit #1
next    .cpu "6502"
        inc $10
        .cpu "w65c02"
        trb $10
