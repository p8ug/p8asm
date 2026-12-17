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

    ; an entry's bytes
    const ubyte E_NEXT = 0          ; 2: the next in the chain
    const ubyte E_VALUE = 2         ; 4
    const ubyte E_FLAGS = 6
    const ubyte E_PASS = 7          ; the pass that defined it last
    const ubyte E_SCOPE = 8         ; 2
    const ubyte E_LEN = 10
    const ubyte E_NAME = 11

    const uword HEADS = 256

    ^^ubyte heap
    uword heap_size
    uword top                       ; the first free byte
    uword count
    bool full                       ; an entry did not fit

    sub init(^^ubyte memory_block, uword size) {
        heap = memory_block
        heap_size = size
        uword i
        for i in 0 to HEADS - 1
            heap[i] = 0
        top = HEADS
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
        uword head = hash(scope) as uword * 2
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
        uword need = E_NAME as uword + p8asm_line.name_len
        if heap_size - top < need {
            full = true
            return 0
        }
        uword e = top
        top += need
        count++
        uword head = hash(scope) as uword * 2
        heap[e + E_NEXT] = heap[head]
        heap[e + E_NEXT + 1] = heap[head + 1]
        heap[head] = lsb(e)
        heap[head + 1] = msb(e)
        ubyte i
        for i in E_VALUE to E_PASS
            heap[e + i] = 0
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

    sub pass_of(uword e) -> ubyte {
        return heap[e + E_PASS]
    }

    sub set_pass(uword e, ubyte pass) {
        heap[e + E_PASS] = pass
    }

    sub scope_of(uword e) -> uword {
        return mkword(heap[e + E_SCOPE + 1], heap[e + E_SCOPE])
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
        e += E_NAME as uword + heap[e + E_LEN]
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
