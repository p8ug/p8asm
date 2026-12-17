;! -a
; a line of BASIC with the address in it, a record's pattern, and other things of p8c's
        * = $0801
        .word (+), 2026
        .null $9e, format(' %d ', entry), $3a, $8f, ' prog8'
+       .word 0
entry   lda #0
        .dint 1, -1, $12345678, -2147483648
        .cerror * > $9000, "too long by ", * - $9000, " bytes"
        .cerror entry < $0801, "cannot be"
point   .struct f0, f1
x       .word \f0
y       .word \f1
kind    .byte \f0
        .endstruct
point_size = 5
        lda #point.y
        lda #point.kind
        .text format("%d", 0), format("%d/%d", 65535, -12)
        rts
