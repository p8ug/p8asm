; p8asm: where the program goes.  This one is for the Picocomputer 6502 and writes a
; .rp6502, the ROM file that the machine loads, as the program is made: a chunk for each
; kilobyte, and the line in front of all chunks at the end, when their length and check
; sum are known (the system's files can go back).  Bytes come in the order of their
; addresses, as with out/stream.  The layout is p8asm_rp6502's.

%import diskio
%import p8asm_rp6502

p8asm_out {
    %option ignore_unused

    const bool RANDOM = false       ; bytes come in the order of their addresses, without gaps

    ; ---- set by the program ----
    ^^ubyte name                    ; the program's file: a name that stays where it is
    bool load_address = true        ; (the other output modules' switches: not used here, so
    bool pgz = false                ;  that a program written for those builds with this one)

    ^^ubyte buffer = memory("p8asm_out_chunk", p8asm_rp6502.CHUNK, 0)
    uword have
    uword piece_at                  ; the address of the buffer's first byte
    bool ok
    long group_length
    long group_crc
    ubyte[p8asm_rp6502.START_CHUNK] line

    ; The program's bytes follow, the first at this address.
    sub begin(uword address) -> bool {
        have = 0
        group_length = 0
        group_crc = p8asm_rp6502.CRC_NEW
        ok = diskio.f_open_w(name)
        if ok
            ok = diskio.f_write(line, p8asm_rp6502.first_line(line))
        ; (room for the group's line)
        if ok
            ok = diskio.f_write(line, p8asm_rp6502.group_line(line, 0, 0))
        return ok
    }

    sub put(uword address, ubyte value) {
        if have != 0 and address != piece_at + have
            flush()
        if have == 0
            piece_at = address
        buffer[have] = value
        have++
        if have == p8asm_rp6502.CHUNK
            flush()
    }

    ; a part of the group: into the file and into the group's check sum
    sub group(^^ubyte data, uword count) {
        group_crc = p8asm_rp6502.crc_add(group_crc, data, count)
        group_length += count as long
        if ok
            ok = diskio.f_write(data, count)
    }

    sub flush() {
        if have != 0 {
            long crc = p8asm_rp6502.crc_end(p8asm_rp6502.crc_add(p8asm_rp6502.CRC_NEW, buffer, have))
            group(line, p8asm_rp6502.chunk_line(line, piece_at, have, crc))
            group(buffer, have)
        }
        have = 0
    }

    ; the program is complete; false when it could not be written
    sub end() -> bool {
        flush()
        group(line, p8asm_rp6502.start_chunk(line, p8asm.start_address))
        if ok {
            void diskio.seek(diskio.write_fd, p8asm_rp6502.FIRST_LINE, diskio.SEEK_SET)
            ok = diskio.f_write(line, p8asm_rp6502.group_line(line, group_length, p8asm_rp6502.crc_end(group_crc)))
        }
        diskio.f_close_w()
        return ok
    }
}
