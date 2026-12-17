;! -a
; a BASIC line and a loop that prints a text
        * = $0801
        .word next, 10
        .byte $9e
        .text "2061", 0
next    .word 0
start   lda #<message
        ldy #>message
        ldx #0
-       lda message,x
        beq +
        jsr $ffd2
        inx
        bne -
+       rts
zp = $fb
        sta zp
        sta later
        lda (zp),y
        jmp (start+2)
        asl a
        lsr
        lda #'a'
        lda table+1,x
_loc    dec _loc
        bne _loc
message .null "hello, world"
table   .byte 1, 2, 3, <start, >start, 3*4+1, (2+3)*4, $ff & %1010, 1<<4, 255>>1
        .fill 3, $ea
later = $80
