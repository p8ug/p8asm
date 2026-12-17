;! -a
; expressions: what binds closer, signs, bytes of a value, the address
        * = $1000
base = $1234
        .byte 1+2*3, (1+2)*3, 10-4-3, 100/7, 100%7, 2*3%4
        .byte 1<<3+1, 256>>2*2, $f0 & $3c | 3, $f0 | 3 & 1, 6 ^ 3, 6 ^ 3 & 2 | 8
        .byte <base, >base, <base+1, >base+$100, <(base+1), `$123456, >$123456
        .char -1, - 2, 3 - -4, ~1 & $7f, -(2+3)+10, +7, 5--3
        .byte 'a', 'A', 'a'+1, "z", ' ', '''', '"'
        .word *, base*2, 65535, $ffff+1-1, %1111000011110000
        .word * , *+2
here    lda #<here+1
        lda #>here+1
        lda #(here>>8)+1
        lda #1+<here
        ldx #-1
        ldy #255
        lda here+1 , x
        lda ( here ) + 1,x
        lda here - 1
        .byte 3*(2+(4-1)*2)-1
        .byte 15/4*4, 1+2<<2, 1 | 2 ^ 3 & 4
        .long $123456, base
        .word 0+*-here
