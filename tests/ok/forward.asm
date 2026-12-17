;! -a
; names that get their value below the line that uses them
        * = $3000
        lda zpvar
        sta zpvar,x
        ldx zpvar,y
        lda absvar
        jmp end
        lda chain
        lda (ptr),y
        lda #const
        bne end
        .word end, zpvar
        .byte zpvar
        lda mid
mid     lda zpvar+1
        lda zpvar+$100
end     rts
zpvar = $20
absvar = $2000
ptr = zpvar+2
chain = ptr+1
const = end & $ff
