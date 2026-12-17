; p8asm: the symbols.
;
; They are kept in one piece of memory that the program gives (init): 256 bytes with
; the heads of 128 chains, then the entries one behind the other.  An entry is found by
; its name and its scope: 0 for a name that is known everywhere, the number of the
; label it belongs to for a local one (_name).  Everything in the piece is an offset
; from its start, so it can be anywhere, also in memory with addresses of more than 16
; bits.
;
; The name to look for or to add is p8asm_line.name.

%import p8asm_line

p8asm_sym {
    %option ignore_unused

    const ubyte KNOWN = 1           ; flags: it has a value (of this pass or the one before)
    const ubyte SIZED = 2           ; an instruction's size was decided before it had one
    const ubyte LABEL = 4           ; a place in the program (else a name = value)
    const ubyte MACRO = 8           ; a macro: the value is where its lines are kept
    const ubyte USED = 16           ; a line of this pass asked for it
    const ubyte PROC = 32           ; the label of a .proc
    const ubyte OMIT = 64           ; ... that nothing asked for: it is left out
    const ubyte WAS_USED = 128      ; a line of the pass before asked for it

    ; an entry's bytes
    const ubyte E_NEXT = 0          ; 2: the next in the chain
    const ubyte E_VALUE = 2         ; 4
    const ubyte E_FLAGS = 6
    const ubyte E_PASS = 7          ; the pass that defined it last, and its section
    const ubyte E_SCOPE = 8         ; 2
    const ubyte E_CHILD = 10        ; 2: the scope of the names inside it (a block), or 0
    const ubyte E_LEN = 12
    const ubyte E_NAME = 13

    const uword HEADS = 256

    ^^ubyte heap
    uword heap_size
    uword top                       ; the first free byte
    uword bottom                    ; behind the last free byte: kept lines are above
    uword count
    bool full                       ; an entry did not fit

    sub init(^^ubyte memory_block, uword size) {
        heap = memory_block
        heap_size = size
        uword i
        for i in 0 to HEADS - 1
            heap[i] = 0
        top = HEADS
        bottom = size
        count = 0
        full = false
    }

    sub hash(uword scope) -> ubyte {
        ubyte h = lsb(scope) ^ p8asm_line.name_len
        ubyte i = 0
        while i < p8asm_line.name_len {
            h = (h << 1) | (h >> 7)
            h ^= p8asm_line.name[i]
            i++
        }
        return h & 127
    }

    ; the entry of p8asm_line.name in that scope, 0 when there is none
    sub find(uword scope) -> uword {
        uword head = (hash(scope) as uword) * 2
        uword e = mkword(heap[head + 1], heap[head])
        while e != 0 {
            if heap[e + E_LEN] == p8asm_line.name_len and heap[e + E_SCOPE] == lsb(scope) and heap[e + E_SCOPE + 1] == msb(scope) {
                ubyte i = 0
                while i < p8asm_line.name_len {
                    if heap[e + E_NAME + i] != p8asm_line.name[i]
                        break
                    i++
                }
                if i == p8asm_line.name_len
                    return e
            }
            e = mkword(heap[e + E_NEXT + 1], heap[e + E_NEXT])
        }
        return 0
    }

    ; a new entry for p8asm_line.name, without a value; 0 when the memory is full
    sub add(uword scope) -> uword {
        uword need = (E_NAME as uword) + p8asm_line.name_len
        if bottom - top < need {
            full = true
            return 0
        }
        uword e = top
        top += need
        count++
        uword head = (hash(scope) as uword) * 2
        heap[e + E_NEXT] = heap[head]
        heap[e + E_NEXT + 1] = heap[head + 1]
        heap[head] = lsb(e)
        heap[head + 1] = msb(e)
        ubyte i
        for i in E_VALUE to E_PASS
            heap[e + i] = 0
        heap[e + E_CHILD] = 0
        heap[e + E_CHILD + 1] = 0
        heap[e + E_SCOPE] = lsb(scope)
        heap[e + E_SCOPE + 1] = msb(scope)
        heap[e + E_LEN] = p8asm_line.name_len
        i = 0
        while i < p8asm_line.name_len {
            heap[e + E_NAME + i] = p8asm_line.name[i]
            i++
        }
        return e
    }

    sub value(uword e) -> long {
        return mklong(heap[e + E_VALUE + 3], heap[e + E_VALUE + 2], heap[e + E_VALUE + 1], heap[e + E_VALUE])
    }

    sub set_value(uword e, long v) {
        heap[e + E_VALUE] = lsb(v)
        heap[e + E_VALUE + 1] = msb(lsw(v))
        heap[e + E_VALUE + 2] = lsb(msw(v))
        heap[e + E_VALUE + 3] = msb(msw(v))
    }

    sub flags(uword e) -> ubyte {
        return heap[e + E_FLAGS]
    }

    sub set_flags(uword e, ubyte f) {
        heap[e + E_FLAGS] = f
    }

    ; (the pass is in the low five bits of its byte, the section in the three above)
    sub pass_of(uword e) -> ubyte {
        return heap[e + E_PASS] & 31
    }

    sub set_pass(uword e, ubyte pass) {
        heap[e + E_PASS] = (heap[e + E_PASS] & $e0) | pass
    }

    ; the section that a label is in: 0 for none, else its number and one
    sub section_of(uword e) -> ubyte {
        return heap[e + E_PASS] >> 5
    }

    sub set_section(uword e, ubyte section) {
        heap[e + E_PASS] = (heap[e + E_PASS] & 31) | (section << 5)
    }

    sub scope_of(uword e) -> uword {
        return mkword(heap[e + E_SCOPE + 1], heap[e + E_SCOPE])
    }

    sub child(uword e) -> uword {
        return mkword(heap[e + E_CHILD + 1], heap[e + E_CHILD])
    }

    sub set_child(uword e, uword scope) {
        heap[e + E_CHILD] = lsb(scope)
        heap[e + E_CHILD + 1] = msb(scope)
    }

    ; ---- kept lines (a macro's) ----
    ; They are written from the memory's end downwards, each with its length in a byte
    ; above it; a length of 255 ends a run of them.  A place in them is the address
    ; above a line's length.

    ; keep `n` characters of the line, from `from` on; false when there is no room
    sub keep_line(ubyte from, ubyte n) -> bool {
        if bottom - top < (n as uword) + 2 {
            full = true
            return false
        }
        bottom--
        heap[bottom] = n
        bottom -= n
        ubyte i = 0
        while i < n {
            heap[bottom + i] = p8asm_line.text[from + i]
            i++
        }
        return true
    }

    sub keep_end() {
        if bottom - top < 2 {
            full = true
            return
        }
        bottom--
        heap[bottom] = 255
    }

    ; the length of the kept line at a place (255: there is none)
    sub kept_len(uword place) -> ubyte {
        return heap[place - 1]
    }

    sub kept_char(uword place, ubyte i) -> ubyte {
        return heap[place - 1 - heap[place - 1] + i]
    }

    ; the place of the line after it
    sub kept_next(uword place) -> uword {
        return place - 1 - heap[place - 1]
    }

    ; ---- going through all of them (for a list of labels) ----

    ; the first entry, 0 when there is none
    sub first() -> uword {
        if top == HEADS
            return 0
        return HEADS
    }

    ; the one after it, 0 at the end
    sub next(uword e) -> uword {
        e += (E_NAME as uword) + heap[e + E_LEN]
        if e >= top
            return 0
        return e
    }

    ; an entry's name into p8asm_line.name
    sub get_name(uword e) {
        p8asm_line.name_len = heap[e + E_LEN]
        ubyte i = 0
        while i < p8asm_line.name_len {
            p8asm_line.name[i] = heap[e + E_NAME + i]
            i++
        }
        p8asm_line.name[i] = 0
    }
}
