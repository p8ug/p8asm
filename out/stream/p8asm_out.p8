; p8asm: where the program goes.  This one writes it to a file with the library's
; diskio module as it is made, one byte behind the other: it needs no memory, and so
; it cannot go back to an address that it has passed.  (out/memory can.)

%import diskio
%import p8asm_pgz

p8asm_out {
    %option ignore_unused

    const bool RANDOM = false       ; bytes come in the order of their addresses, without gaps

    ; ---- set by the program ----
    ^^ubyte name                    ; the program's file: a name that stays where it is
    bool load_address = true        ; it starts with its address in two bytes (a .prg)
    bool pgz = false                ; a .pgz (the Foenix F256): every piece that is written
                                    ; is a segment of it, and p8asm.start_address ends it

    ubyte[128] buffer
    ubyte have
    bool ok
    uword piece_at                  ; a .pgz: the address of the buffer's first byte
    ubyte[p8asm_pgz.HEAD] head

    ; The program's bytes follow, the first at this address.
    sub begin(uword address) -> bool {
        have = 0
        ok = diskio.f_open_w(name)
        if ok and pgz {
            head[0] = p8asm_pgz.SIGNATURE
            ok = diskio.f_write(head, 1)
        } else if ok and load_address {
            put(address, lsb(address))
            put(address, msb(address))
        }
        return ok
    }

    sub put(uword address, ubyte value) {
        if pgz {
            ; (a segment's bytes are behind each other)
            if have != 0 and address != piece_at + have
                flush()
            if have == 0
                piece_at = address
        }
        buffer[have] = value
        have++
        if have == len(buffer)
            flush()
    }

    sub flush() {
        if ok and have != 0 {
            if pgz {
                p8asm_pgz.segment(head, piece_at, have)
                ok = diskio.f_write(head, p8asm_pgz.HEAD)
            }
            if ok
                ok = diskio.f_write(buffer, have)
        }
        have = 0
    }

    ; the program is complete; false when it could not be written
    sub end() -> bool {
        flush()
        if ok and pgz {
            p8asm_pgz.start(head, p8asm.start_address)
            ok = diskio.f_write(head, p8asm_pgz.HEAD)
        }
        diskio.f_close_w()
        return ok
    }
}
