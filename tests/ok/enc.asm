;! -a
; text for the screen
        * = $4000
        .text "Hello, World! 0123 @[]"
        .enc "screen"
        .text "Hello, World! 0123 @[]"
        .byte 'a', 'A', '@', ' ', '0'
        lda #'x'
        .text "abcdefghijklmnopqrstuvwxyz"
        .text "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
        .text " !#$%&'()*+,-./:;<=>?"
        .enc "none"
        .text "abc ABC"
        lda #'x'
