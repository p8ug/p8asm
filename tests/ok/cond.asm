;! -a
; .if and what belongs to it
        * = $1000
debug = 1
level = 3
        .if debug
        .byte 1
        .else
        .byte 2
        .endif
        .if debug == 0
        .byte 3
        .elsif level == 3
        .byte 4
        .elsif level == 4
        .byte 5
        .else
        .byte 6
        .fi
        .if level > 2 && debug
        .byte 7
          .if level >= 4
          .byte 8
          .else
          .byte 9
            .if 0
            .byte 10
            .else
            .byte 11
            .endif
          .endif
        .endif
        .ifeq debug
        .byte 12
        .endif
        .ifne debug
        .byte 13
        .endif
        .ifpl level - 5
        .byte 14
        .endif
        .ifmi level - 5
        .byte 15
        .endif
        .if 0
skipped lda #1
        .if 1
        .byte 99
        .else
        .byte 98
        .endif
        nonsense that is not read !!!
        .else
        .byte 16
        .endif
        .if !debug || level != 3
        .byte 17
        .endif
        .if level < 4 && level <= 3 && level > 2 && level >= 3 && level != 2
        .byte 18
        .endif
        .byte 1 == 1, 1 != 1, 2 < 1, 2 > 1, 1 <= 1, 1 >= 2, 1 && 0, 1 || 0, !0, !5
        .byte 1+1 == 2, 3 & 1 == 1, 1 | 2 == 3, 1 < 2 == 1
