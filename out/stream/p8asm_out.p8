; p8asm: where the program goes.  This one writes it to a file with the library's
; diskio module as it is made, one byte behind the other: it needs no memory, and so
; it cannot go back to an address that it has passed.  (out/memory can.)

%import diskio

p8asm_out {
    %option ignore_unused

    const bool RANDOM = false       ; bytes come in the order of their addresses, without gaps

    ; ---- set by the program ----
    ^^ubyte name                    ; the program's file: a name that stays where it is
    bool load_address = true        ; it starts with its address in two bytes (a .prg)

    ubyte[128] buffer
    ubyte have
    bool ok

    ; The program's bytes follow, the first at this address.
    sub begin(uword address) -> bool {
        have = 0
        ok = diskio.f_open_w(name)
        if ok and load_address {
            put(address, lsb(address))
            put(address, msb(address))
        }
        return ok
    }

    sub put(uword address, ubyte value) {
        buffer[have] = value
        have++
        if have == len(buffer)
            flush()
    }

    sub flush() {
        if ok and have != 0
            ok = diskio.f_write(buffer, have)
        have = 0
    }

    ; the program is complete; false when it could not be written
    sub end() -> bool {
        flush()
        diskio.f_close_w()
        return ok
    }
}
