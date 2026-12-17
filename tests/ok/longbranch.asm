;! -a --long-branch
; branches that are too far: the opposite one over a jmp; one that finds such a jmp
; close by goes there.  (Not here: a far branch to an rts, which 64tass turns into a
; branch around an rts of its own.)
        * = $3000
start   lda #0
        beq far
        bne far
        bcc far
        nop
        bcs near
near    bne start
        .fill 200, $ea
far     lda #1
        rts
        bne start
        beq start
        bcc back2
        .fill 100, $ea
back2   beq start
        .cpu "65c02"
        bra start
        bne start
        bra far2
        .fill 300, $ea
far2    lda #2
        rts
