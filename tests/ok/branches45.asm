;! --m45gs02
; the 45GS02's long branches: a branch that is too far is one of 16 bits by itself,
; and bsr always is
        * = $2000
back    nop
        bne back
        bne ahead
        bsr back
        bsr ahead
        bra far
        beq far
        bcc far
        bcs far
        bmi far
        bpl far
        bvc far
        bvs far
        bge far
        blt far
ahead   nop
        .fill 200, $ea
        bne back
        bra back
        bne near
        .fill 120, $ea
        beq edge
near    nop
        .fill 300
far     rts
        bne far
        .fill 124, $ea
edge    bne far
        bsr far
