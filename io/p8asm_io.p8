; p8asm: where the source comes from, where the program goes, what is done with an
; error.  This one reads and writes files with the library's diskio module and prints
; errors; a program with other ideas (source in memory, a list of errors on the
; screen) has a module of this name of its own, with these routines.
;
; diskio reads one file at a time.  So an included file closes the one that includes
; it, which is opened again afterwards and read up to the line where it was.

%import diskio
%import textio
%import p8asm_line

p8asm_io {
    %option ignore_unused

    ; ---- set by the program ----
    ^^ubyte output_name             ; the program's file: a name that stays where it is
    bool load_address = true        ; it starts with its address in two bytes (a .prg)

    ; ---- the source ----
    const ubyte DEPTH = 4           ; files inside each other
    const ubyte NAME_SIZE = 64
    ubyte[DEPTH * NAME_SIZE] names
    uword[DEPTH] lines              ; how many lines of each are read
    ubyte depth
    bool ended                      ; the file that is open has no more lines
    bool is_open

    ^^ubyte top_name                ; the first file's name (the caller's own text)
    ^^ubyte current                 ; the name of the file that is read

    ; (the first file's name can be long, a path: it is not copied)
    sub keep_name(^^ubyte name) {
        lines[depth] = 0
        if depth == 0 {
            top_name = name
            current = name
            return
        }
        ubyte at = depth * NAME_SIZE
        ubyte i = 0
        while name[i] != 0 and i < NAME_SIZE - 1 {
            names[at + i] = name[i]
            i++
        }
        names[at + i] = 0
        current = &names[at]
    }

    sub current_name() {
        if depth == 0
            current = top_name
        else
            current = &names[depth * NAME_SIZE]
    }

    ; Start to read a source file.  False when it cannot be read.
    sub open(str name) -> bool {
        depth = 0
        keep_name(name)
        ended = false
        is_open = diskio.f_open(name)
        return is_open
    }

    ; Go on with another file; at its end the lines of this one follow again.
    sub include(str name) -> bool {
        if depth == DEPTH - 1
            return false
        diskio.f_close()
        depth++
        keep_name(name)
        ended = false
        if diskio.f_open(name)
            return true
        depth--
        resume()
        return false
    }

    ; open the file of this depth again, at the line where it was left
    sub resume() {
        current_name()
        ended = not diskio.f_open(current)
        uword skip = lines[depth]
        ubyte length
        ubyte status
        while skip != 0 and not ended {
            length, status = diskio.f_readline(p8asm_line.text)
            if status != 0
                ended = true
            skip--
        }
    }

    ; The next line into p8asm_line.text.  False when there is none.
    sub readline() -> bool {
        ubyte length
        ubyte status
        repeat {
            if ended {
                diskio.f_close()
                if depth == 0 {
                    is_open = false
                    return false
                }
                depth--
                resume()
                continue
            }
            length, status = diskio.f_readline(p8asm_line.text)
            if status != 0 {
                ended = true
                if length == 0
                    continue
            }
            ; (a line that ends in CR LF)
            if length != 0 and p8asm_line.text[length - 1] == 13
                p8asm_line.text[length - 1] = 0
            lines[depth]++
            return true
        }
    }

    ; the pass is over
    sub close() {
        if is_open
            diskio.f_close()
        is_open = false
    }

    ; ---- a file of bytes (.binary) ----
    ubyte binary_byte
    ubyte[128] binary_buffer
    ubyte binary_have
    ubyte binary_at

    sub binary_open(str name) -> bool {
        diskio.f_close()
        binary_have = 0
        binary_at = 0
        if diskio.f_open(name)
            return true
        resume()
        return false
    }

    ; the next byte into binary_byte; false at the end
    sub binary_read() -> bool {
        if binary_at == binary_have {
            binary_have = lsb(diskio.f_read(binary_buffer, len(binary_buffer)))
            binary_at = 0
            if binary_have == 0
                return false
        }
        binary_byte = binary_buffer[binary_at]
        binary_at++
        return true
    }

    sub binary_close() {
        diskio.f_close()
        resume()
    }

    ; ---- the program ----
    ubyte[128] out_buffer
    ubyte out_have
    bool out_ok

    ; The program's bytes follow, from this address on, one behind the other.
    sub out_begin(uword address) -> bool {
        out_have = 0
        out_ok = diskio.f_open_w(output_name)
        if out_ok and load_address {
            out_byte(lsb(address))
            out_byte(msb(address))
        }
        return out_ok
    }

    sub out_byte(ubyte value) {
        out_buffer[out_have] = value
        out_have++
        if out_have == len(out_buffer)
            out_flush()
    }

    sub out_flush() {
        if out_ok and out_have != 0
            out_ok = diskio.f_write(out_buffer, out_have)
        out_have = 0
    }

    sub out_end() {
        out_flush()
        diskio.f_close_w()
    }

    ; ---- errors ----

    ; An error in the line that was read last.
    sub report(str message, str detail) {
        current_name()
        txt.print(current)
        txt.chrout(':')
        txt.print_uw(lines[depth])
        txt.print(": error: ")
        txt.print(message)
        if detail[0] != 0 {
            txt.spc()
            txt.print(detail)
        }
        txt.nl()
    }
}
