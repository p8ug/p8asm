; p8asm: the layout of a .pgz, the program file of the Foenix F256 ("pexec" loads it).
;
;       the byte $5a ("Z")
;       segments, each: its address in three bytes, its length in three bytes (both
;           the low byte first), then that many bytes
;       a last segment of length 0, whose address is where the program starts
;
; A file can have any number of segments, so one that is written as the program is
; made needs no length in advance: every piece of it is a segment.  The output
; modules of p8asm write such files (p8asm_out.pgz); a program with an output module
; of its own has the six bytes of a segment's start from here.

p8asm_pgz {
    %option ignore_unused

    const ubyte SIGNATURE = $5a     ; the file's first byte
    const ubyte HEAD = 6            ; the bytes in front of a segment's own

    ; the six bytes in front of a segment of this many bytes at that address
    sub segment(^^ubyte six, uword address, uword length) {
        six[0] = lsb(address)
        six[1] = msb(address)
        six[2] = 0
        six[3] = lsb(length)
        six[4] = msb(length)
        six[5] = 0
    }

    ; the six bytes that end the file: the program starts at this address
    sub start(^^ubyte six, uword address) {
        segment(six, address, 0)
    }
}
