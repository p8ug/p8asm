;! -a
; a .proc that nothing asks for is left out
        * = $5000
        .byte 1
        jsr used
        jsr order.second
unused  .proc
        lda #1
_x      bne _x
-       dex
        bne -
        jsr chained
        rts
        .pend
        .byte 2
used    .proc
        lda #2
-       dey
        bne -
        rts
never   .proc
        .byte $ee
        .pend
        .pend
chained .proc
        lda #3
        rts
        .pend
selfish .proc
        jmp selfish
        .pend
order   .block
first   .proc
        .byte $f1
        .pend
second  .proc
        .byte $f2
_l      nop
        bne _l
        .pend
        .bend
byname  .proc
inner   .byte $aa
        .pend
        .word byname.inner
viaconst .proc
        .byte $bb
        .pend
alias = viaconst
-       nop
        bne -
after   lda #4
_y      bne _y
        #late 5
late    .macro
        lda #\1
        .endm
        .late 6
