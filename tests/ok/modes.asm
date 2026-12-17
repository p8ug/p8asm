; addressing modes that look alike
        * = $7000
        lda (2+3)*4,x
        lda (2+3)*4
        lda ($10),y
        lda ($10,x)
        lda ( $10 ) , y
        lda ( $10 , x )
        jmp ($1234)
        jmp ( $1234 )
        lda $10
        lda $0010
        lda $100
        lda 255
        lda 256
        lda $ff+1
        ldx $10,y
        stx $10,y
        ldx $1234,y
        lda $10,y
        asl
        asl a
        ASL A
        LDA #$10
        Lda $10,X
        lda $10 , Y
        rol $10
        ror $1234,x
        bit $10
        jsr $10
        jmp $10
        lda #%101 ; a comment with a ; in it
        lda #';'  ; and a quote
        cmp #'('
        lda (1+1)+(2*3)
