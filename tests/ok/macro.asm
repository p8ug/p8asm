;! -a
; macros
        * = $3000
poke    .macro
        lda #\2
        sta \1
        .endm
border  .macro colour
        lda #\colour
        sta $d020
        .endm
copy    .macro from, to, count
        ldx #\count
_loop   lda \from-1,x
        sta \to-1,x
        dex
        bne _loop
        .endm
empty   .macro
        .endm
text    .macro
        .text \1
        .byte \2
        .endm
        #poke $d021, 0
        #poke $0400+40*2 , (1+2)*3
        #border 5
        .border 6
        #copy source, dest, 4
        #copy dest, source, 2
        #empty
        #text "a, b", ','
        poke $d022, 1
here    #border 7
        jmp here
outer   .macro
        #poke \1, 1
        #poke \1+1, 2
        .endm
        #outer $c000
lab     .macro
inside  nop
        jmp inside
        .endm
one     #lab
two     #lab
        jmp one.inside
        jmp two.inside
        .if 1
        #border 8
        .endif
source  .byte 1, 2, 3, 4
dest    .fill 4
