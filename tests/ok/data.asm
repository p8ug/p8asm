;! -a
; data
        * = $4000
        .byte 1, 2, 3, $ff, 128, 'x', "a", ?
        .char -1, 127, -128
        .word 1, $1234, 65535, "ab"
        .addr $ffff, 0
        .sint -2, 32767
        .long 1, $ffffff
        .text "Hello, World", 13, "it''s", 'say "hi"', "say ""hi"""
        .null "ends with a zero"
        .null "one", "two"
        .ptext "counted"
        .ptext "two", " parts", 33
        .fill 4
        .fill 3, $aa
        .fill 2, 1+1
        .byte 7
        .align 16
        .byte 8
        .align 8, $ee
        .byte 9
        .align 4
        .text "", "x"
        .byte ?, ?
        .word ?
        .byte 10
