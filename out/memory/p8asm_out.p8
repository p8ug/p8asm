; p8asm: where the program goes.  This one keeps all 64 KB in memory and writes the
; file at the end, so bytes can come in any order of their addresses (sections with
; data, an address that goes back).  For a computer with memory to spare: the host.

%import diskio
%import p8asm_pgz
%import p8asm_rp6502

p8asm_out {
    %option ignore_unused

    const bool RANDOM = true        ; bytes come in any order

    ; ---- set by the program ----
    ^^ubyte name                    ; the program's file: a name that stays where it is
    bool load_address = true        ; it starts with its address in two bytes (a .prg)
    bool pgz = false                ; a .pgz (the Foenix F256): one segment, and
                                    ; p8asm.start_address ends it
    bool rp6502 = false             ; a .rp6502 (the Picocomputer 6502's ROM file), which
                                    ; p8asm.start_address ends too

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
        if rp6502 {
            ; once for the length and the check sum of all chunks, then into the file
            rom_writing = false
            rom_chunks()
            ok = diskio.f_write(rom_line, p8asm_rp6502.first_line(rom_line))
            ok = ok and diskio.f_write(rom_line, p8asm_rp6502.group_line(rom_line, rom_length, p8asm_rp6502.crc_end(rom_crc)))
            rom_writing = true
            rom_ok = ok
            rom_chunks()
            diskio.f_close_w()
            return rom_ok
        }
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

    ; ---- a .rp6502 ----
    ^^ubyte rom_piece = memory("p8asm_out_chunk", p8asm_rp6502.CHUNK, 0)
    ubyte[p8asm_rp6502.START_CHUNK] rom_line
    bool rom_writing
    bool rom_ok
    long rom_length
    long rom_crc

    sub rom_part(^^ubyte data, uword count) {
        if rom_writing
            rom_ok = rom_ok and diskio.f_write(data, count)
        else {
            rom_crc = p8asm_rp6502.crc_add(rom_crc, data, count)
            rom_length += count as long
        }
    }

    ; every chunk from the lowest address to the highest, then the one for the start
    sub rom_chunks() {
        rom_length = 0
        rom_crc = p8asm_rp6502.CRC_NEW
        long at = lowest as long
        while at <= (highest as long) {
            uword count = p8asm_rp6502.CHUNK
            if (highest as long) - at + 1 < (count as long)
                count = lsw((highest as long) - at + 1)
            uword i
            for i in 0 to count - 1 {
                uword address = lsw(at) + i
                if address < HALF
                    rom_piece[i] = low_half[address]
                else
                    rom_piece[i] = high_half[address - HALF]
            }
            long crc = p8asm_rp6502.crc_end(p8asm_rp6502.crc_add(p8asm_rp6502.CRC_NEW, rom_piece, count))
            rom_part(rom_line, p8asm_rp6502.chunk_line(rom_line, lsw(at), count, crc))
            rom_part(rom_piece, count)
            at += count as long
        }
        rom_part(rom_line, p8asm_rp6502.start_chunk(rom_line, p8asm.start_address))
    }
}
