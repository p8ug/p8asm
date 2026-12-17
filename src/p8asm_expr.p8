; p8asm: expressions.
;
; eval() reads one from the place in the line and stops at what does not belong to
; it: a comma, a closing parenthesis that it did not open, a comment, the line's end.
; Values are 32 bits with a sign.  Operators, the ones that bind closest first:
;
;       - ~ (one value)             negative, every bit turned
;       * / %
;       + -
;       << >>
;       &
;       ^
;       |
;       < > ` (in front)            the low byte, the high byte, the byte above them:
;                                   of everything that follows, as 64tass has it
;
; A value is a number (12, $0c, %1100), a character ('a'), a name, * for the address
; of the line, or + and - (++, --) for the labels without a name.

%import p8asm_line
%import p8asm_sym

p8asm_expr {
    %option ignore_unused, overlay_data

    ; ---- what the assembler says before ----
    long pc                         ; the address where the next byte goes
    long star                       ; the address where the line started: the value of *
    uword scope                     ; the number of the label that local names belong to
    uword plus_seen                 ; how many + labels came before this line
    uword minus_seen                ; ... and - labels
    bool first_pass
    ubyte pass
    ; A label below the line has the address of the pass before, while the line itself
    ; may have moved since: for how far a branch goes, such a label is taken to have
    ; moved as much as the last label above did.
    bool shifting                   ; this expression is a branch's
    long shift                      ; how far the last label moved from the pass before
    bool final                      ; the last pass: a name without a value is an error
    bool case_sensitive
    bool ascii                      ; characters are ASCII and become PETSCII
    bool screen                     ; ... and then screen codes (.enc "screen")
    const ubyte MAX_BLOCKS = 8
    uword[MAX_BLOCKS] blocks        ; the blocks around the line, the outermost first
    ubyte nblocks
    bool in_struct                  ; the line is in a .struct, which is a pattern and no data
    bool unnoticed                  ; what this expression asks for does not count as used
    const uword WANTED = $fffe      ; the scope of names that the first pass could not place
    uword reserved                  ; scopes that a name got before its block was seen:
                                    ; from below WANTED down
    bool unsure                     ; set here: a name was looked for too early to say
                                    ; where it will be found

    ; ---- the result ----
    long value
    bool known                      ; false: a name in it has no value (yet)
    bool inexact                    ; a number in it has a fraction: it is no value here
    bool missing                    ; the last pass: a name in it has no value at all
    bool missing_named              ; ... which is missing_name (else a + or - label)
    ubyte[p8asm_line.MAX_NAME + 1] missing_name

    const ubyte OP_PAREN = 1
    const ubyte OP_LOW = 2
    const ubyte OP_HIGH = 3
    const ubyte OP_BANK = 4
    const ubyte OP_LOR = 5
    const ubyte OP_LAND = 6
    const ubyte OP_EQ = 7
    const ubyte OP_NE = 8
    const ubyte OP_LT = 9
    const ubyte OP_LE = 10
    const ubyte OP_GT = 11
    const ubyte OP_GE = 12
    const ubyte OP_OR = 13
    const ubyte OP_XOR = 14
    const ubyte OP_AND = 15
    const ubyte OP_SHL = 16
    const ubyte OP_SHR = 17
    const ubyte OP_ADD = 18
    const ubyte OP_SUB = 19
    const ubyte OP_MUL = 20
    const ubyte OP_DIV = 21
    const ubyte OP_MOD = 22
    const ubyte OP_NEG = 23
    const ubyte OP_INV = 24
    const ubyte OP_NOT = 25
    ;                   -  (  <  >  `  || && == != <  <= >  >= |  ^  &  << >> +  -  *  /  %  neg inv not
    ubyte[] strength = [0, 0, 1, 1, 1, 2, 3, 4, 4, 4, 4, 4, 4, 5, 6, 7, 8, 8, 9, 9, 10, 10, 10, 11, 11, 11]

    const ubyte MAX_VALUES = 8
    const ubyte MAX_OPS = 12
    long[MAX_VALUES] values
    ubyte[MAX_OPS] ops
    ubyte nvalues
    ubyte nops

    sub put(long v) {
        if nvalues == MAX_VALUES {
            p8asm_line.fail("expression too long")
            return
        }
        values[nvalues] = v
        nvalues++
    }

    sub put_op(ubyte op) {
        if nops == MAX_OPS {
            p8asm_line.fail("expression too long")
            return
        }
        ops[nops] = op
        nops++
    }

    ; a character of the source as the program gets it
    sub converted(ubyte c) -> ubyte {
        if ascii {
            if c >= $61 and c <= $7a
                c -= $20
            else if c >= $41 and c <= $5a
                c += $80
        }
        if screen {
            ; PETSCII to the screen's codes
            if c < $20
                return c + $80
            if c < $40
                return c
            if c < $60
                return c - $40
            if c < $80
                return c - $20
            if c < $a0
                return c + $40
            if c < $c0
                return c - $40
            if c == $ff
                return $5e
            return c - $80
        }
        return c
    }

    ; do the operator that is on top
    sub apply() {
        nops--
        ubyte op = ops[nops]
        if nvalues == 0
            return
        long b = values[nvalues - 1]
        if op >= OP_NEG or op <= OP_BANK {
            when op {
                OP_NEG -> b = -b
                OP_NOT -> b = if b == 0 1 else 0
                OP_INV -> b = -b - 1
                OP_LOW -> b = lsb(b) as long
                OP_HIGH -> b = msb(lsw(b)) as long
                OP_BANK -> b = lsb(msw(b)) as long
                else -> { }
            }
            values[nvalues - 1] = b
            return
        }
        if nvalues < 2
            return
        nvalues--
        long a = values[nvalues - 1]
        ubyte n
        when op {
            OP_LOR -> a = if a != 0 or b != 0 1 else 0
            OP_LAND -> a = if a != 0 and b != 0 1 else 0
            OP_EQ -> a = if a == b 1 else 0
            OP_NE -> a = if a != b 1 else 0
            OP_LT -> a = if a < b 1 else 0
            OP_LE -> a = if a <= b 1 else 0
            OP_GT -> a = if a > b 1 else 0
            OP_GE -> a = if a >= b 1 else 0
            OP_OR -> a |= b
            OP_XOR -> a ^= b
            OP_AND -> a &= b
            OP_ADD -> a += b
            OP_SUB -> a -= b
            OP_MUL -> a *= b
            OP_DIV, OP_MOD -> {
                if b == 0 {
                    if known
                        p8asm_line.fail("division by zero")
                    a = 0
                } else if op == OP_DIV
                    a /= b
                else
                    a %= b
            }
            OP_SHL -> {
                n = 32
                if b >= 0 and b < 32
                    n = lsb(b)
                repeat n
                    a += a
            }
            OP_SHR -> {
                n = 32
                if b >= 0 and b < 32
                    n = lsb(b)
                repeat n
                    a >>= 1
            }
            else -> { }
        }
        values[nvalues - 1] = a
    }

    sub digit_of(ubyte c) -> ubyte {
        ; a hex digit's value, 255 when it is none
        if c >= '0' and c <= '9'
            return c - '0'
        c = p8asm_line.lower(c)
        if c >= 'a' and c <= 'f'
            return c - 'a' + 10
        return 255
    }

    sub number(ubyte base) {
        long v = 0
        ubyte digits = 0
        repeat {
            ubyte d = digit_of(p8asm_line.text[p8asm_line.pos])
            if d >= base
                break
            v = v * base + d
            digits++
            p8asm_line.pos++
        }
        if digits == 0
            p8asm_line.fail("a number has no digits")
        if base == 10 {
            ; A number with a fraction or an exponent (1.5, 2E10) is read and has no
            ; value here: a name can be given one, and using it is an error.
            ubyte c = p8asm_line.text[p8asm_line.pos]
            bool fraction = c == '.' and p8asm_line.is_digit(p8asm_line.text[p8asm_line.pos + 1])
            if fraction {
                p8asm_line.pos++
                while p8asm_line.is_digit(p8asm_line.text[p8asm_line.pos])
                    p8asm_line.pos++
                c = p8asm_line.text[p8asm_line.pos]
            }
            if p8asm_line.lower(c) == 'e' {
                ubyte p = p8asm_line.pos + 1
                if p8asm_line.text[p] == '+' or p8asm_line.text[p] == '-'
                    p++
                if p8asm_line.is_digit(p8asm_line.text[p]) {
                    while p8asm_line.is_digit(p8asm_line.text[p])
                        p++
                    p8asm_line.pos = p
                    fraction = true
                }
            }
            if fraction
                inexact = true
        }
        put(v)
    }

    ; Characters in quotes as a number: the first is the low byte (up to four).  A
    ; quote in them is written twice.
    sub quoted(ubyte quote) {
        long v = 0
        ubyte n = 0
        p8asm_line.pos++
        repeat {
            ubyte c = p8asm_line.text[p8asm_line.pos]
            if c == 0 {
                p8asm_line.fail("a text has no end")
                return
            }
            p8asm_line.pos++
            if c == quote {
                if p8asm_line.text[p8asm_line.pos] != quote
                    break
                p8asm_line.pos++
            }
            c = converted(c)
            when n {
                0 -> v = c as long
                1 -> v |= mklong2(0, mkword(c, 0))
                2 -> v |= mklong2(c as uword, 0)
                3 -> v |= mklong2(mkword(c, 0), 0)
                else -> p8asm_line.fail("a text is too long for a number")
            }
            n++
        }
        if n == 0
            p8asm_line.fail("an empty text is no number")
        put(v)
    }

    ; The entry of the name in p8asm_line.name as it is seen from the line: a local one
    ; (_name) belongs to the label before, any other is looked for in the blocks around
    ; the line, the innermost first.  0 when there is none.
    sub lookup() -> uword {
        if p8asm_line.is_underscore(p8asm_line.name[0])
            return p8asm_sym.find(scope)
        ubyte i = nblocks
        while i != 0 {
            i--
            uword e = p8asm_sym.find(blocks[i])
            if e != 0
                return e
        }
        return p8asm_sym.find(0)
    }

    ; (a .proc that no line asks for is left out)
    sub used(uword e) {
        if e != 0 and not unnoticed and (p8asm_sym.flags(e) & p8asm_sym.USED) == 0
            p8asm_sym.set_flags(e, p8asm_sym.flags(e) | p8asm_sym.USED)
    }

    ; a name at the place was read: its value, also of name.inner.more
    sub named() {
        uword e = lookup()
        bool plain = nblocks == 0
        bool dotted = p8asm_line.text[p8asm_line.pos] == '.' and p8asm_line.is_name_start(p8asm_line.text[p8asm_line.pos + 1])
        if e == 0 and dotted and first_pass and not p8asm_line.is_underscore(p8asm_line.name[0]) {
            ; outer.inner before outer is seen: outer is noted now (as a name that is
            ; known everywhere, which is what a block of a program is), so that what is
            ; asked for here counts as used when the block comes
            e = p8asm_sym.add(0)
        }
        used(e)
        while p8asm_line.text[p8asm_line.pos] == '.' and p8asm_line.is_name_start(p8asm_line.text[p8asm_line.pos + 1]) {
            plain = false
            uword inside = 0
            if e != 0 {
                inside = p8asm_sym.child(e)
                if inside == 0 and first_pass {
                    inside = reserved
                    reserved--
                    p8asm_sym.set_child(e, inside)
                }
            }
            if inside == 0 and not missing {
                ; (for the message: the part that has nothing inside)
                ubyte i
                for i in 0 to p8asm_line.name_len
                    missing_name[i] = p8asm_line.name[i]
            }
            p8asm_line.pos++
            p8asm_line.name_here(not case_sensitive)
            e = 0
            if inside != 0 {
                e = p8asm_sym.find(inside)
                if e == 0 and first_pass
                    e = p8asm_sym.add(inside)
                used(e)
            } else {
                ; nothing is known about it (yet)
                known = false
                if first_pass
                    unsure = true
                else if final and not missing {
                    missing = true
                    missing_named = true
                }
                ; (the rest of the name's parts)
                while p8asm_line.text[p8asm_line.pos] == '.' and p8asm_line.is_name_start(p8asm_line.text[p8asm_line.pos + 1]) {
                    p8asm_line.pos++
                    p8asm_line.name_here(not case_sensitive)
                }
                put(0)
                return
            }
        }
        if p8asm_line.is_underscore(p8asm_line.name[0])
            symbol(e, scope, true, true)
        else
            symbol(e, 0, true, plain)
    }

    ; the value of the entry e, which is p8asm_line.name's (0: it has none)
    sub symbol(uword e, uword sc, bool is_named, bool plain) {
        if e != 0 and (p8asm_sym.flags(e) & p8asm_sym.KNOWN) != 0 {
            if (p8asm_sym.flags(e) & p8asm_sym.MACRO) != 0
                p8asm_line.fail("a macro is no value")
            if shifting and p8asm_sym.pass_of(e) != pass and (p8asm_sym.flags(e) & p8asm_sym.LABEL) != 0
                put(p8asm_sym.value(e) + shift)
            else
                put(p8asm_sym.value(e))
            return
        }
        known = false
        if first_pass {
            ; (remembered: when it turns out to be small, a size that was decided
            ;  without it must be decided again.  Inside a block the name can be one of
            ;  several, so there the source is simply read once more.)
            if plain {
                if e == 0
                    e = p8asm_sym.add(sc)
                if e != 0
                    p8asm_sym.set_flags(e, p8asm_sym.flags(e) | p8asm_sym.SIZED)
            } else {
                unsure = true
                ; (noted by its name alone: a .proc of that name counts as asked for)
                if e == 0 and is_named and p8asm_sym.find(WANTED) == 0
                    void p8asm_sym.add(WANTED)
            }
        } else if final and not missing {
            ; (said by the assembler, which goes on with the line: the instruction keeps
            ;  its size, and so does everything behind it)
            missing = true
            missing_named = is_named
            if is_named {
                ubyte i
                for i in 0 to p8asm_line.name_len
                    missing_name[i] = p8asm_line.name[i]
            }
        }
        put(0)
    }

    ; a run of + or - that stands for a label without a name
    sub anonymous(ubyte sign, ubyte n) {
        uword index
        if sign == '+'
            index = plus_seen + n - 1
        else {
            if n > minus_seen {
                known = false
                if final and not missing {
                    missing = true
                    missing_named = false
                }
                put(0)
                return
            }
            index = minus_seen - n
        }
        anonymous_name(sign, index)
        symbol(p8asm_sym.find(0), 0, false, true)
    }

    sub anonymous_name(ubyte sign, uword index) {
        p8asm_line.name[0] = sign
        p8asm_line.name[1] = lsb(index)
        p8asm_line.name[2] = msb(index)
        p8asm_line.name_len = 3
        p8asm_line.name_long = false
    }

    ; Reads an expression.  False when it is wrong (p8asm_line.failed, p8asm_line.message).
    sub eval() -> bool {
        nvalues = 0
        nops = 0
        known = true
        p8asm_line.failed = false
        missing = false
        inexact = false
        bool operand = true         ; a value is expected (else an operator)
        bool more = true
        ubyte c
        ubyte op
        while more and not p8asm_line.failed {
            p8asm_line.skip()
            c = p8asm_line.text[p8asm_line.pos]
            if operand {
                if p8asm_line.is_digit(c) {
                    number(10)
                    operand = false
                } else if c == '$' {
                    p8asm_line.pos++
                    number(16)
                    operand = false
                } else if c == '%' {
                    p8asm_line.pos++
                    number(2)
                    operand = false
                } else if c == '*' {
                    p8asm_line.pos++
                    put(star)
                    operand = false
                } else if c == '(' {
                    p8asm_line.pos++
                    put_op(OP_PAREN)
                } else if c == '<' {
                    p8asm_line.pos++
                    put_op(OP_LOW)
                } else if c == '>' {
                    p8asm_line.pos++
                    put_op(OP_HIGH)
                } else if c == $60 {
                    p8asm_line.pos++
                    put_op(OP_BANK)
                } else if c == $7e {
                    p8asm_line.pos++
                    put_op(OP_INV)
                } else if c == '!' {
                    p8asm_line.pos++
                    put_op(OP_NOT)
                } else if c == '\'' or c == '"' {
                    quoted(c)
                    operand = false
                } else if c == $5c and in_struct and p8asm_line.is_name_start(p8asm_line.text[p8asm_line.pos + 1]) {
                    ; \name in a .struct: the value that an instance would give
                    p8asm_line.pos++
                    p8asm_line.name_here(false)
                    put(0)
                    operand = false
                } else if c == '+' or c == '-' {
                    ; ++ and -- alone are labels without a name; else a sign
                    ubyte n = 1
                    while p8asm_line.text[p8asm_line.pos + n] == c
                        n++
                    ubyte after = p8asm_line.pos + n
                    while p8asm_line.text[after] == ' ' or p8asm_line.text[after] == 9
                        after++
                    ubyte d = p8asm_line.text[after]
                    if d == 0 or d == ';' or d == ',' or d == ')' {
                        p8asm_line.pos += n
                        anonymous(c, n)
                        operand = false
                    } else {
                        p8asm_line.pos++
                        if c == '-'
                            put_op(OP_NEG)
                    }
                } else if p8asm_line.is_name_start(c) {
                    p8asm_line.name_here(not case_sensitive)
                    if p8asm_line.name_long
                        p8asm_line.fail("name too long")
                    else
                        named()
                    operand = false
                } else
                    p8asm_line.fail("a value is expected")
            } else {
                op = 0
                ubyte behind = p8asm_line.text[p8asm_line.pos + 1]
                when c {
                    '+' -> op = OP_ADD
                    '-' -> op = OP_SUB
                    '*' -> op = OP_MUL
                    '/' -> op = OP_DIV
                    '%' -> op = OP_MOD
                    '&' -> {
                        op = OP_AND
                        if behind == '&' {
                            p8asm_line.pos++
                            op = OP_LAND
                        }
                    }
                    $5e -> op = OP_XOR
                    $7c -> {
                        op = OP_OR
                        if behind == $7c {
                            p8asm_line.pos++
                            op = OP_LOR
                        }
                    }
                    '=' -> {
                        op = OP_EQ
                        if behind == '='
                            p8asm_line.pos++
                    }
                    '!' -> {
                        if behind == '=' {
                            p8asm_line.pos++
                            op = OP_NE
                        } else
                            more = false
                    }
                    '<' -> {
                        op = OP_LT
                        if behind == '<' {
                            p8asm_line.pos++
                            op = OP_SHL
                        } else if behind == '=' {
                            p8asm_line.pos++
                            op = OP_LE
                        }
                    }
                    '>' -> {
                        op = OP_GT
                        if behind == '>' {
                            p8asm_line.pos++
                            op = OP_SHR
                        } else if behind == '=' {
                            p8asm_line.pos++
                            op = OP_GE
                        }
                    }
                    ')' -> {
                        while nops != 0 and ops[nops - 1] != OP_PAREN
                            apply()
                        if nops == 0
                            more = false        ; not ours: the expression ends in front of it
                        else {
                            nops--
                            p8asm_line.pos++
                        }
                    }
                    else -> more = false
                }
                if op != 0 {
                    while nops != 0 and strength[ops[nops - 1]] >= strength[op]
                        apply()
                    put_op(op)
                    p8asm_line.pos++
                    operand = true
                }
            }
        }
        if p8asm_line.failed
            return false
        if operand {
            p8asm_line.fail("a value is expected")
            return false
        }
        while nops != 0 {
            if ops[nops - 1] == OP_PAREN {
                p8asm_line.fail("a ) is missing")
                return false
            }
            apply()
        }
        value = values[0]
        return not p8asm_line.failed
    }
}
