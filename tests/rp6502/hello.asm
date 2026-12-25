; A program for the Picocomputer 6502: it writes a line to the console and ends.
; (tests/rp6502.sh: assembled to a .rp6502, which the machine's emulator must start.)
        .cpu "65c02"
RIA_READY = $ffe0               ; bit 7: the console takes a byte
RIA_TX    = $ffe1
RIA_A     = $fff4
RIA_OP    = $ffef
OP_EXIT   = $ff

        * = $0200
        .fill 3000, $ea         ; (more than one chunk of the file)
start   ldx #0
-       lda message,x
        beq done
wait    bit RIA_READY
        bpl wait
        sta RIA_TX
        inx
        bra -
done    stz RIA_A               ; the program's exit code
        lda #OP_EXIT
        sta RIA_OP
        brk
message .text "p8asm on the rp6502", 10, 0
