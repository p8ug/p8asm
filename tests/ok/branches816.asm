;! --m65816 --long-branch
; far branches on the 65816: the opposite branch over a brl, and a bra becomes a brl
        * = $2000
back    nop
        bne back
        bne ahead
        bra far
        beq far
        bcc far
        bcs far
        bmi far
        bpl far
        bvc far
        bvs far
        beq far
ahead   nop
        .fill 200, $ea
        bne back
        bra back
        bne near
        .fill 120, $ea
        beq edge
near    nop
        .fill 300
far     nop
        bne far
        .fill 124, $ea
edge    bne far
        brl far
        per back
