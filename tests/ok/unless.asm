; name :?= value: unless the name has a value already
        * = $1000
second  :?= 5
second  :?= 6
third   :?= 7
        .byte second, third
        .if second == 5
        lda #third
        .endif
outer   .block
second  :?= 8
        .byte second
        .bend
