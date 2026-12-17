; p8asm: the symbols.
;
; They are kept in one piece of memory that the program gives (init): 256 bytes with
; the heads of 128 chains, then the entries one behind the other.  An entry is found by
; its name and its scope: 0 for a name that is known everywhere, the number of the
; label it belongs to for a local one (_name).  Everything in the piece is an offset
; from its start, so it can be anywhere.
;
; With p8asm_features.XMEM_NAMES the piece is in extended memory (init_xmem), up to
; 64 KB of it, with the heads of 256 chains.  Then one entry at a time is in main
; memory as a copy (entry, 61 bytes), and a few characters of a macro's line (window):
; an entry is fetched when it is asked for, and what is changed in it is written back
; at once.
;
; The name to look for or to add is p8asm_line.name.

%import p8asm_line
%import p8asm_features
%import xmem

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

    const bool FAR = p8asm_features.XMEM_NAMES
    const uword HEADS = 256 + (FAR as uword) * 256
    const ubyte CHAINS_MASK = 127 + (FAR as ubyte) * 128

    ^^ubyte heap                    ; (FAR: the copy of an entry, and offsets in it start at 0)
    uword heap_size
    uword top                       ; the first free byte
    uword bottom                    ; behind the last free byte: kept lines are above
    uword count
    bool full                       ; an entry did not fit

    ; FAR: the piece in extended memory, and the copies
    long base
    ubyte[E_NAME + p8asm_line.MAX_NAME + 1] entry
    uword cached                    ; the entry that is in `entry`, 0: none
    uword link                      ; (a chain's head on its way)
    const ubyte WINDOW = 32
    ubyte[WINDOW] window            ; bytes of the kept lines, from window_at on
    uword window_at
    bool window_valid
    uword length_place              ; the kept line whose length is length_value, 0: none
    ubyte length_value

    ; The names are kept in main memory: `size` bytes at memory_block.
    sub init(^^ubyte memory_block, uword size) {
        heap = memory_block
        heap_size = size
        uword i
        for i in 0 to HEADS - 1
            heap[i] = 0
        start()
    }

    ; With p8asm_features.XMEM_NAMES: they are kept in `size` bytes of extended
    ; memory at an address of xmem's (xmem.reserve() gave it).
    sub init_xmem(long address, uword size) {
        base = address
        heap = &entry
        heap_size = size
        xmem.fill(address, HEADS, 0)
        cached = 0
        window_valid = false
        length_place = 0
        start()
    }

    sub start() {
        top = HEADS
        bottom = heap_size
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
        return h & CHAINS_MASK
    }

    ; (An address is cast to uword in the calls of xmem below: on the host, where an
    ; address is longer and there is no extended memory, they must still be Prog8.)

    ; FAR: the entry as a copy; where it starts in heap (0)
    sub load(uword e) -> uword {
        if e != cached {
            uword n = len(entry)
            if heap_size - e < n
                n = heap_size - e
            xmem.fetch((&entry as uword), base + (e as long), n)
            cached = e
        }
        return 0
    }

    ; FAR: `n` bytes of the copy, from `offset` on, back to where they belong
    sub save(ubyte offset, ubyte n) {
        xmem.stash((&entry + offset as uword), base + (cached as long) + offset, n)
    }

    ; FAR: a byte of the kept lines
    sub far_byte(uword at) -> ubyte {
        if not window_valid or at < window_at or at - window_at >= WINDOW {
            uword n = WINDOW
            if heap_size - at < n
                n = heap_size - at
            xmem.fetch((&window as uword), base + (at as long), n)
            window_at = at
            window_valid = true
        }
        return window[lsb(at - window_at)]
    }

    ; FAR: the length of the kept line at a place
    sub far_length(uword place) -> ubyte {
        if place != length_place {
            xmem.fetch((&length_value as uword), base + (place as long) - 1, 1)
            length_place = place
        }
        return length_value
    }

    ; the entry of p8asm_line.name in that scope, 0 when there is none
    sub find(uword scope) -> uword {
        uword head = (hash(scope) as uword) * 2
        uword e
        if FAR {
            xmem.fetch((&link as uword), base + (head as long), 2)
            e = link
        } else
            e = mkword(heap[head + 1], heap[head])
        while e != 0 {
            uword b = e                 ; where the entry is in heap
            if FAR
                b = load(e)
            if heap[b + E_LEN] == p8asm_line.name_len and heap[b + E_SCOPE] == lsb(scope) and heap[b + E_SCOPE + 1] == msb(scope) {
                ubyte i = 0
                while i < p8asm_line.name_len {
                    if heap[b + E_NAME + i] != p8asm_line.name[i]
                        break
                    i++
                }
                if i == p8asm_line.name_len
                    return e
            }
            e = mkword(heap[b + E_NEXT + 1], heap[b + E_NEXT])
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
        uword b = e                     ; where the entry is in heap
        if FAR {
            b = 0
            cached = e
            xmem.fetch((&entry + E_NEXT as uword), base + (head as long), 2)
        } else {
            heap[e + E_NEXT] = heap[head]
            heap[e + E_NEXT + 1] = heap[head + 1]
            heap[head] = lsb(e)
            heap[head + 1] = msb(e)
        }
        ubyte i
        for i in E_VALUE to E_PASS
            heap[b + i] = 0
        heap[b + E_CHILD] = 0
        heap[b + E_CHILD + 1] = 0
        heap[b + E_SCOPE] = lsb(scope)
        heap[b + E_SCOPE + 1] = msb(scope)
        heap[b + E_LEN] = p8asm_line.name_len
        i = 0
        while i < p8asm_line.name_len {
            heap[b + E_NAME + i] = p8asm_line.name[i]
            i++
        }
        if FAR {
            link = e
            xmem.stash((&link as uword), base + (head as long), 2)
            xmem.stash((&entry as uword), base + (e as long), need)
        }
        return e
    }

    sub value(uword e) -> long {
        if FAR
            e = load(e)
        return mklong(heap[e + E_VALUE + 3], heap[e + E_VALUE + 2], heap[e + E_VALUE + 1], heap[e + E_VALUE])
    }

    sub set_value(uword e, long v) {
        if FAR
            e = load(e)
        heap[e + E_VALUE] = lsb(v)
        heap[e + E_VALUE + 1] = msb(lsw(v))
        heap[e + E_VALUE + 2] = lsb(msw(v))
        heap[e + E_VALUE + 3] = msb(msw(v))
        if FAR
            save(E_VALUE, 4)
    }

    sub flags(uword e) -> ubyte {
        if FAR
            e = load(e)
        return heap[e + E_FLAGS]
    }

    sub set_flags(uword e, ubyte f) {
        if FAR
            e = load(e)
        heap[e + E_FLAGS] = f
        if FAR
            save(E_FLAGS, 1)
    }

    ; (the pass is in the low five bits of its byte, the section in the three above)
    sub pass_of(uword e) -> ubyte {
        if FAR
            e = load(e)
        return heap[e + E_PASS] & 31
    }

    sub set_pass(uword e, ubyte pass) {
        if FAR
            e = load(e)
        heap[e + E_PASS] = (heap[e + E_PASS] & $e0) | pass
        if FAR
            save(E_PASS, 1)
    }

    ; the section that a label is in: 0 for none, else its number and one
    sub section_of(uword e) -> ubyte {
        if FAR
            e = load(e)
        return heap[e + E_PASS] >> 5
    }

    sub set_section(uword e, ubyte section) {
        if FAR
            e = load(e)
        heap[e + E_PASS] = (heap[e + E_PASS] & 31) | (section << 5)
        if FAR
            save(E_PASS, 1)
    }

    sub scope_of(uword e) -> uword {
        if FAR
            e = load(e)
        return mkword(heap[e + E_SCOPE + 1], heap[e + E_SCOPE])
    }

    sub child(uword e) -> uword {
        if FAR
            e = load(e)
        return mkword(heap[e + E_CHILD + 1], heap[e + E_CHILD])
    }

    sub set_child(uword e, uword scope) {
        if FAR
            e = load(e)
        heap[e + E_CHILD] = lsb(scope)
        heap[e + E_CHILD + 1] = msb(scope)
        if FAR
            save(E_CHILD, 2)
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
        if FAR {
            length_value = n
            xmem.stash((&length_value as uword), base + (bottom as long), 1)
            bottom -= n
            xmem.stash((&p8asm_line.text + from as uword), base + (bottom as long), n)
            length_place = 0
            window_valid = false
            return true
        }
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
        if FAR {
            length_value = 255
            xmem.stash((&length_value as uword), base + (bottom as long), 1)
            length_place = 0
            window_valid = false
            return
        }
        heap[bottom] = 255
    }

    ; the length of the kept line at a place (255: there is none)
    sub kept_len(uword place) -> ubyte {
        if FAR
            return far_length(place)
        return heap[place - 1]
    }

    sub kept_char(uword place, ubyte i) -> ubyte {
        if FAR
            return far_byte(place - 1 - far_length(place) + i)
        return heap[place - 1 - heap[place - 1] + i]
    }

    ; the place of the line after it
    sub kept_next(uword place) -> uword {
        if FAR
            return place - 1 - far_length(place)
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
        if FAR
            e += (E_NAME as uword) + heap[load(e) + E_LEN]
        else
            e += (E_NAME as uword) + heap[e + E_LEN]
        if e >= top
            return 0
        return e
    }

    ; an entry's name into p8asm_line.name
    sub get_name(uword e) {
        if FAR
            e = load(e)
        p8asm_line.name_len = heap[e + E_LEN]
        ubyte i = 0
        while i < p8asm_line.name_len {
            p8asm_line.name[i] = heap[e + E_NAME + i]
            i++
        }
        p8asm_line.name[i] = 0
    }
}
