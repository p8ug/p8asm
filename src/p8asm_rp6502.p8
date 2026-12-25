; p8asm: the layout of a .rp6502, the ROM file of the Picocomputer 6502.  It is lines of
; text with bytes between them; a line ends in CR LF, and a number is "$" and hex digits:
;
;       #!RP6502                    the first line
;       #>$length $crc              the group of chunks: that many bytes follow (the
;                                   chunks' lines and their bytes), with this CRC-32
;       $address $length $crc       a chunk: that many bytes (1024 at most) for that
;       ...                         address, then the bytes
;
; The last chunk is two bytes for $fffc, the address where the program starts: without
; them the machine does not start the ROM.  A CRC-32 is zlib's.
;
; The group's line comes before its bytes and needs their length and check sum, so a
; program that writes the file as it goes leaves room for the line (GROUP_LINE bytes
; behind the first line's FIRST_LINE) and writes it at the end; a chunk's line needs
; only the chunk's own bytes.  The output modules out/rp6502 and out/memory write such
; files; a program with an output module of its own has the lines from here.

p8asm_rp6502 {
    %option ignore_unused

    const uword CHUNK = 1024        ; a chunk's bytes at most
    const ubyte FIRST_LINE = 10     ; the length of each line here, its CR LF included
    const ubyte GROUP_LINE = 23
    const ubyte CHUNK_LINE = 22
    const ubyte START_CHUNK = 24    ; the chunk for $fffc: its line and its two bytes

    ; ---- CRC-32 ----
    ; A check sum is carried in a long: CRC_NEW to begin with, crc_add() for bytes as
    ; they come, crc_end() for the number that goes into the file.
    const long CRC_NEW = $ffffffff
    long[16] crc_table = [$00000000, $1db71064, $3b6e20c8, $26d930ac, $76dc4190, $6b6b51f4, $4db26158, $5005713c,
                          $edb88320, $f00f9344, $d6d6a3e8, $cb61b38c, $9b64c2b0, $86d3d2d4, $a00ae278, $bdbdf21c]

    sub crc_add(long crc, ^^ubyte data, uword count) -> long {
        while count != 0 {
            crc ^= @(data) as long
            crc = ((crc >> 4) & $0fffffff) ^ crc_table[lsb(crc) & 15]
            crc = ((crc >> 4) & $0fffffff) ^ crc_table[lsb(crc) & 15]
            data++
            count--
        }
        return crc
    }

    sub crc_end(long crc) -> long {
        return crc ^ $ffffffff
    }

    ; ---- the lines: each into a buffer, and its length ----

    sub first_line(^^ubyte line) -> ubyte {
        ubyte i
        for i in 0 to len(magic) - 1
            line[i] = magic[i]
        return ends(line, len(magic))
    }

    ; the group's: the length of all that follows it and the check sum of that
    sub group_line(^^ubyte line, long length, long crc) -> ubyte {
        line[0] = $23               ; #
        line[1] = $3e               ; >
        ubyte at = hex(line, 2, length, 8)
        line[at] = $20
        at = hex(line, at + 1, crc, 8)
        return ends(line, at)
    }

    ; a chunk's: where its bytes go, how many they are, their check sum
    sub chunk_line(^^ubyte line, uword address, uword length, long crc) -> ubyte {
        ubyte at = hex(line, 0, address as long, 4)
        line[at] = $20
        at = hex(line, at + 1, length as long, 3)
        line[at] = $20
        at = hex(line, at + 1, crc, 8)
        return ends(line, at)
    }

    ; the last chunk, line and bytes: the program starts at this address
    sub start_chunk(^^ubyte line, uword address) -> ubyte {
        ubyte[2] vector
        vector[0] = lsb(address)
        vector[1] = msb(address)
        ubyte at = chunk_line(line, $fffc, 2, crc_end(crc_add(CRC_NEW, &vector, 2)))
        line[at] = vector[0]
        line[at + 1] = vector[1]
        return at + 2
    }

    ubyte[8] magic = [$23, $21, $52, $50, $36, $35, $30, $32]      ; #!RP6502

    ; "$" and that many hex digits (ASCII, whatever the machine's own letters are)
    sub hex(^^ubyte line, ubyte at, long value, ubyte digits) -> ubyte {
        line[at] = $24
        at++
        while digits != 0 {
            digits--
            ubyte nibble = lsb(value >> (digits * 4)) & 15
            if nibble < 10
                line[at] = $30 + nibble
            else
                line[at] = $61 - 10 + nibble
            at++
        }
        return at
    }

    sub ends(^^ubyte line, ubyte at) -> ubyte {
        line[at] = 13
        line[at + 1] = 10
        return at + 2
    }
}
