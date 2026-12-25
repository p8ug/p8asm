;! --m45gs02
; every instruction and form that the 45GS02 has more than the 65C02
        * = $2000
there
        adc ($12),z
        adc [$12],z
        adq $12
        adq $1234
        adq ($12)
        adq [$12]
        and ($12),z
        and [$12],z
        anq $12
        anq $1234
        anq ($12)
        anq [$12]
        ard q
        ard $12
        ard $12,x
        asd q
        asd $12
        asd $12,x
        asd $1234
        asd $1234,x
        asl q
        asr 
        asr a
        asr $12
        asr $12,x
        asr q
        asw $1234
        bsr there
        btq $12
        btq $1234
        cle 
        cmp ($12),z
        cmp [$12],z
        cpq $12
        cpq $1234
        cpq ($12)
        cpq [$12]
        cpz #$12
        cpz $12
        cpz $1234
        dec q
        ded q
        ded $12
        ded $12,x
        ded $1234
        ded $1234,x
        deq 
        dew $12
        dez 
        eom 
        eoq $12
        eoq $1234
        eoq ($12)
        eoq [$12]
        eor ($12),z
        eor [$12],z
        inc q
        ind q
        ind $12
        ind $12,x
        ind $1234
        ind $1234,x
        inq 
        inw $12
        inz 
        jsr ($1234)
        jsr ($1234,x)
        lda ($12,s),y
        lda ($12),z
        lda [$12],z
        ldq $12
        ldq $1234
        ldq ($12),z
        ldq [$12],z
        ldz #$12
        ldz $1234
        ldz $1234,x
        lsd q
        lsd $12
        lsd $12,x
        lsd $1234
        lsd $1234,x
        lsr q
        map 
        neg 
        neg a
        ora ($12),z
        ora [$12],z
        orq $12
        orq $1234
        orq ($12)
        orq [$12]
        phw #$1234
        phw $1234
        phz 
        plz 
        rld q
        rld $12
        rld $12,x
        rld $1234
        rld $1234,x
        rol q
        ror q
        row $1234
        rrd q
        rrd $12
        rrd $12,x
        rrd $1234
        rrd $1234,x
        rtn #$12
        rts #$12
        sbc ($12),z
        sbc [$12],z
        sbq $12
        sbq $1234
        sbq ($12)
        sbq [$12]
        see 
        sta ($12,s),y
        sta ($12),z
        sta [$12],z
        stq $12
        stq $1234
        stq ($12)
        stq [$12]
        stx $1234,y
        sty $1234,x
        tab 
        taz 
        tba 
        tsy 
        tys 
        tza 
        asr
        neg
        phw #$12
        phw #-2
        ldz $12
        asw $12
        cpz zp
        ldz later
        jsr ($12)
        inw zp
        lda [zp],z
        LDQ ( zp ) , Z
        ASL Q
        stq [ zp ]
        lda (4,s),y
        lda (zp+1),z
        rts
        rts #2
zp      = $fb
later   = $80
