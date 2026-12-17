; a macro that gets too little, and one that is used as a value
        * = $1000
two     .macro
        lda #\1
        ldx #\2
        .endm
        #two 1
        lda two
