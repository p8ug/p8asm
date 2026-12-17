;! -C
; with -C a name in capitals is another name
        * = $a000
label   nop
LABEL   rts
        jmp label
        jmp LABEL
Value = 1
value = 2
        lda #Value
        lda #value
