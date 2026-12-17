;! -a
; sections with room only (variables), which a program that is written as it is made
; can have too
        * = $1000
start   lda counter
        sta buffer+1
        .section bss
counter .byte ?
buffer  .fill 4
        .send
        jsr sub1
        .if bss_size > 0
        lda #<bss_start
        ldx #bss_size
        .endif
        rts
sub1    .proc
        sta local
        .section bss
local   .byte ?
        .send
        rts
        .pend
bss_start
        .dsection bss
bss_size = * - bss_start
