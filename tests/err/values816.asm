;! --m65816
; values that do not fit, for the 65816
        * = $1000
        lda #$1234
        .al
        lda #$12345
        mvn $123,1
        lda [$1234],y
        lda $1234,s
        lda @l $1234567
        jmp $123456
        lda $123456,y
