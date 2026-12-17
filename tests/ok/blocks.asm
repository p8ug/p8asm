;! -a
; names inside blocks
        * = $2000
value = 1
outer   .block
value = 2
inner   .block
value = 3
        lda #value
deep    nop
        .bend
        lda #value
        lda #inner.value
        jmp inner.deep
other   = 9
        .bend
        lda #value
        lda #outer.value
        lda #outer.inner.value
        jmp outer.inner.deep
        lda #outer.other
        .block
value = 4
        lda #value
        .bend
        lda #value
sub1    .proc
        lda #count
loop    dex
        bne loop
_x      nop
        bne _x
        rts
count = 5
        .pend
sub2    .proc
loop    dey
        bne loop
        jsr sub1
        jsr sub1.loop
        lda later.thing
        lda #later.small
        rts
        .pend
        jsr sub2
        jmp sub2.loop
later   .block
thing   .byte 1
small = 7
        .bend
        lda fwdzp.z
fwdzp   .block
z = $10
        .bend
