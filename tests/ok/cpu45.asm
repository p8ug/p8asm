; .cpu "45gs02" and back; wai and stp are names there, not instructions
        * = $1000
        lda ($12),y
        .cpu "65c02"
        lda ($12)
        stz $12
        .cpu "45gs02"
        lda ($12),z
        ldz #1
        stz $12
        inz
        ldq $20
wai     nop
stp     nop
        jmp wai
        jmp stp
        bit #1
        inc a
        dea
        phx
        jmp ($1234,x)
        .cpu "default"
        lda #1
        .cpu "6502"
        rts
