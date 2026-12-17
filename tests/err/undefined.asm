; names without a value
        * = $1000
        lda nowhere
first   jmp _local
        bne +
        bne -
        .word first, second
