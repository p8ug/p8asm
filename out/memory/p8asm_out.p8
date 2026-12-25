; p8asm: where the program goes.  This one keeps all 64 KB in memory and writes the
; file at the end, so bytes can come in any order of their addresses (sections with
; data, an address that goes back).  For a computer with memory to spare: the host.

%import diskio
%import p8asm_pgz

p8asm_out {
    %option ignore_unused

    const bool RANDOM = true        ; bytes come in any order

    ; ---- set by the program ----
    ^^ubyte name                    ; the program's file: a name that stays where it is
    bool load_address = true        ; it starts with its address in two bytes (a .prg)
    bool pgz = false                ; a .pgz (the Foenix F256): one segment, and
                                    ; p8asm.start_address ends it

    const uword HALF = 32768
    ^^ubyte low_half = memory("p8asm_out_low", HALF, 0)
    ^^ubyte high_half = memory("p8asm_out_high", HALF, 0)
    uword lowest
    uword highest
    bool any

    sub begin(uword address) -> bool {
        uword i
        for i in 0 to HALF - 1 {
            low_half[i] = 0
            high_half[i] = 0
        }
        any = false
        return true
    }

    sub put(uword address, ubyte value) {
        if address < HALF
            low_half[address] = value
        else
            high_half[address - HALF] = value
        if not any {
            any = true
            lowest = address
            highest = address
        }
        if address < lowest
            lowest = address
        if address > highest
            highest = address
    }

    ubyte[2] start
    ubyte[1 + p8asm_pgz.HEAD] head

    ; the program is complete: from the lowest address to the highest, with zeros
    ; where nothing was put
    sub end() -> bool {
        if not diskio.f_open_w(name)
            return false
        bool ok = true
        if pgz {
            head[0] = p8asm_pgz.SIGNATURE
            p8asm_pgz.segment(&head[1], lowest, highest - lowest + 1)
            ok = diskio.f_write(head, len(head))
        } else if load_address {
            start[0] = lsb(lowest)
            start[1] = msb(lowest)
            ok = diskio.f_write(start, 2)
        }
        if lowest < HALF {
            uword top = highest
            if top >= HALF
                top = HALF - 1
            ok = ok and diskio.f_write(low_half + lowest, top - lowest + 1)
        }
        if highest >= HALF {
            uword bottom = lowest
            if bottom < HALF
                bottom = HALF
            ok = ok and diskio.f_write(high_half + (bottom - HALF), highest - bottom + 1)
        }
        if pgz {
            p8asm_pgz.start(head, p8asm.start_address)
            ok = ok and diskio.f_write(head, p8asm_pgz.HEAD)
        }
        diskio.f_close_w()
        return ok
    }
}
