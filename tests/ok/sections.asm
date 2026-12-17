;! -a
; sections: pieces that are placed where .dsection says
        * = $1000
start   lda counter
        sta buffer+1
        .section bss
counter .byte ?
buffer  .fill 4
        .send
        .section data
table   .byte 1, 2, 3
        .send
        jsr sub1
        .if bss_size > 0
        lda #<bss_start
        .endif
        rts
sub1    .proc
        lda table,x
        sta local
        .section bss
local   .byte ?
        .send
        .section data
msg     .text "in a proc"
        .send
        lda msg
        rts
        .pend
        .dsection data
bss_start
        .dsection bss
bss_size = * - bss_start
bss_end
        .word bss_end, bss_size
