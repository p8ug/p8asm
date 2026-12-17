;! -a
; labels: with and without a colon, local ones, the ones without a name
        * = $2000
first:  ldx #0
second  inx
_loop   dex
        bne _loop
third:
_loop   iny
        bne _loop
        jmp first
        jmp SECOND
        jmp Third
Mixed   = 5
        lda #mixed
        lda #MIXED
-       dex
-       dey
        bne -
        bne --
        beq +
        beq ++
+       nop
+       nop
        bne -
        jmp +
        nop
+
lonely
        jmp lonely
        jmp -
  indented: nop
        jmp indented
value = 3
_inner  nop
        jmp _inner
nop_like_label: nop
lda1    lda #1
x       = 7
        lda #x
        lda x
        lda x,x
a_b     = 9
        lda a_b
