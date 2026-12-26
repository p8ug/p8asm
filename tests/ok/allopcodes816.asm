;! --m65816
; every instruction and form that the 65816 has more than the 65C02
        * = $2000
there
        adc $12,s
        adc [$12]
        adc $123456
        adc ($12,s),y
        adc [$12],y
        adc $123456,x
        and $12,s
        and [$12]
        and $123456
        and ($12,s),y
        and [$12],y
        and $123456,x
        brl there
        cmp $12,s
        cmp [$12]
        cmp $123456
        cmp ($12,s),y
        cmp [$12],y
        cmp $123456,x
        cop #$12
        eor $12,s
        eor [$12]
        eor $123456
        eor ($12,s),y
        eor [$12],y
        eor $123456,x
        jml $123456
        jml [$1234]
        jmp [$1234]
        jsl $123456
        jsr ($1234,x)
        lda $12,s
        lda [$12]
        lda $123456
        lda ($12,s),y
        lda [$12],y
        lda $123456,x
        mvn $12,$34
        mvp $12,$34
        ora $12,s
        ora [$12]
        ora $123456
        ora ($12,s),y
        ora [$12],y
        ora $123456,x
        pea $1234
        pea #$1234
        pei $12
        pei ($12)
        per there
        phb 
        phd 
        phk 
        plb 
        pld 
        rep #$12
        rtl 
        sbc $12,s
        sbc [$12]
        sbc $123456
        sbc ($12,s),y
        sbc [$12],y
        sbc $123456,x
        sep #$12
        sta $12,s
        sta [$12]
        sta $123456
        sta ($12,s),y
        sta [$12],y
        sta $123456,x
        tcd 
        tcs 
        tdc 
        tsc 
        txy 
        tyx 
        wdm #$12
        xba 
        xce 
        mvn #1,#2
        MVP zp , later
        jml $1234
        jsl there
        jml [zp]
        jmp [zp]
        pea there
        pea #-2
        pei (zp)
        per later
        brl there
        brl ahead
        lda big
        sta big,x
        lda 0+big
        lda <big
        lda >big
        lda `big
        lda coming
        sta coming,x
        lda @l zp
        lda @w zp
        lda @b zp
        lda @w$12,x
        lda @l $1234,x
        jmp @w zp
        ldx @w zp,y
        LDA [ zp ] , Y
        lda ( 3 , S ) , y
        lda 3 , s
        wai
        stp
        lda (zp)
        stz zp
ahead   rtl
zp      = $fb
later   = $80
big     = $123456
coming  = $023456
