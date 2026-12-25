;! --m45gs02
; values that do not fit, for the 45GS02
        * = $1000
        inw $1234
        phw #$12345
        lda ($1234),z
        lda [$1234],z
