;! -a -C
; names inside blocks that are defined from outside, as p8c writes them
        * = $2000
screen.width = 40
screen.height = 25
        jsr main.start
        lda #screen.width
        lda #<sys.top
        jmp screen.clear
main    .proc
main.start .proc
        lda #screen.height
        jsr helper
        jsr main.other
        lda main.other.value
        rts
        .pend
main.other .proc
        lda #1
value   .byte 7
        rts
        .pend
helper  .proc
        rts
        .pend
unused  .proc
        nop
        .pend
        .pend
screen  .proc
clear   lda #width
        ldx #height
        rts
        .pend
sys.top = $9f00
sys     .proc
        .pend
p8c_floats_PI = 3.141592653589793
big = 1.7014118345E38
        .byte $ff
