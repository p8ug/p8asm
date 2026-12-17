; p8asm: a 6502 and 65C02 assembler for source in 64tass's syntax, as a module.
;
;       p8asm_sym.init(memory("symbols", 8192, 0), 8192)
;       if p8asm.assemble("game.asm") ...
;
; Where the source comes from, where the program goes and what is done with an error
; is the module p8asm_io's (block p8asm_io), which a program can replace by its own.
;
; The source is read several times: once for the addresses of the labels, again when
; an instruction's size was decided before a name had its value and that name turned
; out to fit in a byte, and once more for the program's bytes.

%import p8asm_line
%import p8asm_sym
%import p8asm_expr
%import p8asm_ops
%import p8asm_io

p8asm {
    %option ignore_unused

    ; ---- options, set before assemble() ----
    bool case_sensitive = false     ; names in capitals and in small letters are different
    bool ascii = false              ; the source is ASCII: characters become PETSCII (64tass -a)
    bool start_65c02 = false        ; the 65C02's instructions without a .cpu line

    ; ---- the result ----
    uword errors
    ubyte passes
    bool any_output                 ; the program has bytes: from first_address ...
    uword first_address
    long end_address                ; ... to before this one

    const ubyte MAX_PASSES = 8
    const ubyte MAX_ERRORS = 20     ; then the pass is given up

    ubyte pass
    bool c02
    bool resize                     ; pass 1: a size was decided too large
    bool changed                    ; a name got another value than in the pass before
    uword scope_count
    bool dry                        ; data is counted, not written
    uword dry_count
    bool gave_up
    bool stop                       ; .end: the rest is not read
    bool back_said
    ubyte[64] filename
    uword last_label                ; the entry of the label on this line, 0 without one

    ; .if: one for each that is open
    const ubyte MAX_IFS = 8
    const ubyte IF_ACTIVE = 1       ; its lines are assembled now
    const ubyte IF_DONE = 2         ; a part of it was assembled: no other will be
    const ubyte IF_ELSE = 4         ; its .else was seen
    ubyte[MAX_IFS] ifs
    ubyte nifs
    ubyte skipped_ifs               ; .if inside lines that are skipped

    ; blocks (.block, .proc, a macro's lines): asmexpr has their scopes
    const ubyte BLOCK = 1
    const ubyte PROC = 2
    const ubyte EXPANSION = 3
    ubyte[p8asm_expr.MAX_BLOCKS] block_kind
    uword[p8asm_expr.MAX_BLOCKS] block_local    ; the scope of local names before it

    ; macros
    ubyte omitting                  ; inside a .proc that is left out: how many deep
    uword omit_scopes               ; ... and the numbers to go on with behind it
    uword omit_plus
    uword omit_minus
    bool macro_missing              ; the first pass: a macro was used above its definition

    bool capturing                  ; between .macro and .endm: lines are kept, not assembled
    bool keeping                    ; ... kept (the first pass), else passed over
    const ubyte MAX_FRAMES = 4      ; macros inside macros
    const ubyte ARGS_SIZE = 60
    uword[MAX_FRAMES] frame_line    ; the place of the next line
    uword[MAX_FRAMES] frame_params  ; the place of the line with the parameters' names
    ubyte[MAX_FRAMES * ARGS_SIZE] frame_args    ; the arguments, each ended by a 0
    ubyte[MAX_FRAMES] frame_nargs
    ubyte nframes

    ; Assembles a source file.  True when there was no error.
    sub assemble(str name) -> bool {
        errors = 0
        gave_up = false
        pass = 1
        resize = false
        p8asm_expr.final = false
        p8asm_expr.case_sensitive = case_sensitive
        p8asm_expr.ascii = ascii
        run_pass(name)
        if errors == 0 and (resize or p8asm_expr.unsure or macro_missing or changed) {
            repeat {
                pass++
                changed = false
                run_pass(name)
                if errors != 0 or not changed
                    break
                if pass == MAX_PASSES {
                    error("the sizes of the instructions do not settle")
                    break
                }
            }
        }
        if errors == 0 {
            pass++
            p8asm_expr.final = true
            run_pass(name)
            if any_output
                p8asm_io.out_end()
        }
        passes = pass
        return errors == 0
    }

    sub run_pass(str name) {
        p8asm_expr.pc = 0
        p8asm_expr.scope = 0
        p8asm_expr.plus_seen = 0
        p8asm_expr.minus_seen = 0
        p8asm_expr.first_pass = pass == 1
        scope_count = 0
        c02 = start_65c02
        any_output = false
        back_said = false
        dry = false
        changed = false
        p8asm_expr.unnoticed = false
        nifs = 0
        omitting = 0
        macro_missing = false
        skipped_ifs = 0
        capturing = false
        nframes = 0
        p8asm_expr.nblocks = 0
        p8asm_expr.screen = false
        if pass == 1
            p8asm_expr.unsure = false
        if not p8asm_io.open(name) {
            error_with("cannot read", name)
            return
        }
        stop = false
        while not stop and next_line() {
            statement()
            if errors >= MAX_ERRORS {
                if not gave_up
                    p8asm_io.report("too many errors", "")
                gave_up = true
                break
            }
        }
        procs_used()
        if errors == 0 {
            if capturing
                error("a .macro has no .endm")
            else if nifs != 0
                error("an .if has no .endif")
            else if p8asm_expr.nblocks != 0
                error("a .block or .proc has no end")
        }
        p8asm_io.close()
    }

    ; After a pass: a .proc that no line asked for is left out from the next pass on,
    ; and one that is asked for after all comes back.  Either is a change.
    sub procs_used() {
        uword e = p8asm_sym.first()
        while e != 0 {
            ubyte f = p8asm_sym.flags(e)
            ubyte now = f & ~(p8asm_sym.USED | p8asm_sym.WAS_USED)
            if (f & p8asm_sym.USED) != 0
                now |= p8asm_sym.WAS_USED
            if (f & p8asm_sym.PROC) != 0 {
                now &= ~p8asm_sym.OMIT
                if (f & p8asm_sym.USED) == 0
                    now |= p8asm_sym.OMIT
                if (now & p8asm_sym.OMIT) != (f & p8asm_sym.OMIT)
                    changed = true
            }
            p8asm_sym.set_flags(e, now)
            e = p8asm_sym.next(e)
        }
    }

    ; the next line to assemble: of a macro that is expanded, else of the source
    sub next_line() -> bool {
        while nframes != 0 {
            if macro_line()
                return true
            end_expansion()
        }
        return p8asm_io.readline()
    }

    ; ---- errors ----

    sub error(str message) {
        if dry
            return
        errors++
        p8asm_io.report(message, "")
    }

    sub error_with(str message, str detail) {
        if dry
            return
        errors++
        p8asm_io.report(message, detail)
    }

    ; an expression at the place; false, with the error said, when it is wrong
    sub expr() -> bool {
        if p8asm_expr.eval() {
            if p8asm_expr.missing {
                if p8asm_expr.missing_named
                    error_with("not defined:", p8asm_expr.missing_name)
                else
                    error("there is no such + or - label")
            }
            return true
        }
        error(p8asm_expr.problem)
        return false
    }

    ; ... that must have its value in the first pass already (a size, an address)
    sub expr_now() -> bool {
        if not expr()
            return false
        if not p8asm_expr.known {
            if p8asm_expr.first_pass
                error("this needs a value that is defined before the line")
            return false
        }
        return true
    }

    sub end_of_line() {
        if not p8asm_line.at_end()
            error("more on the line than is understood")
    }

    ; ---- the program's bytes ----

    sub emit(ubyte value) {
        if dry {
            dry_count++
            return
        }
        if p8asm_expr.final {
            if p8asm_expr.pc > $ffff {
                if not back_said
                    error("the program goes beyond $ffff")
                back_said = true
            } else {
                if not any_output {
                    any_output = true
                    first_address = lsw(p8asm_expr.pc)
                    end_address = p8asm_expr.pc
                    if not p8asm_io.out_begin(first_address) {
                        error("cannot write the program")
                        back_said = true
                    }
                }
                if p8asm_expr.pc < end_address {
                    if not back_said
                        error("the address goes back to before bytes that are written")
                    back_said = true
                } else {
                    ; (a gap in the middle is filled with zeros, as 64tass does)
                    while end_address < p8asm_expr.pc {
                        p8asm_io.out_byte(0)
                        end_address++
                    }
                    p8asm_io.out_byte(value)
                    end_address++
                }
            }
        }
        p8asm_expr.pc++
    }

    sub emit_word(uword value) {
        emit(lsb(value))
        emit(msb(value))
    }

    ; a value of 1 to 4 bytes, the low one first
    sub emit_value(long value, ubyte width) {
        emit(lsb(value))
        if width > 1
            emit(msb(lsw(value)))
        if width > 2
            emit(lsb(msw(value)))
        if width > 3
            emit(msb(msw(value)))
    }

    ; ---- names ----

    ; The entry of p8asm_line.name, which the line defines; 0 when it cannot be had.
    sub define_begin(bool label) -> uword {
        if p8asm_line.name_long {
            error_with("name too long:", p8asm_line.name)
            return 0
        }
        uword sc = 0
        if p8asm_expr.nblocks != 0
            sc = p8asm_expr.blocks[p8asm_expr.nblocks - 1]
        if p8asm_line.is_underscore(p8asm_line.name[0])
            sc = p8asm_expr.scope
        else if label {
            ; a label is where local names belong to from here on
            scope_count++
            p8asm_expr.scope = scope_count
        }
        uword e = p8asm_sym.find(sc)
        if e == 0
            e = p8asm_sym.add(sc)
        if e == 0
            error("no memory left for names")
        return e
    }

    sub define_end(uword e, long value, bool known, bool label) {
        if e == 0
            return
        ubyte f = p8asm_sym.flags(e)
        if p8asm_sym.pass_of(e) == pass {
            p8asm_sym.get_name(e)
            if p8asm_line.name[0] == '+' or p8asm_line.name[0] == '-'
                error("p8asm: a label without a name twice")
            else
                error_with("defined twice:", p8asm_line.name)
            return
        }
        if pass == 1 {
            if (f & p8asm_sym.SIZED) != 0 and (not known or (value >= 0 and value < 256))
                resize = true
        } else if ((f & p8asm_sym.KNOWN) != 0) != known or p8asm_sym.value(e) != value {
            changed = true
            if p8asm_expr.final
                error("a name has another value than in the pass before")
        }
        f &= p8asm_sym.SIZED | p8asm_sym.PROC | p8asm_sym.USED | p8asm_sym.OMIT | p8asm_sym.WAS_USED
        if known
            f |= p8asm_sym.KNOWN
        if label
            f |= p8asm_sym.LABEL
        p8asm_sym.set_value(e, value)
        p8asm_sym.set_flags(e, f)
        p8asm_sym.set_pass(e, pass)
    }

    sub define_label() {
        last_label = define_begin(true)
        define_end(last_label, p8asm_expr.pc, true, true)
    }

    ; name = value, with the name in p8asm_line.name and the place behind the =
    sub assignment() {
        uword e = define_begin(false)
        ; (what a name asks for counts when the name itself is asked for; the first
        ;  pass cannot know and counts it: so does 64tass)
        p8asm_expr.unnoticed = e != 0 and pass != 1 and (p8asm_sym.flags(e) & p8asm_sym.WAS_USED) == 0
        bool good = expr()
        p8asm_expr.unnoticed = false
        if not good
            return
        define_end(e, p8asm_expr.value, p8asm_expr.known, false)
        end_of_line()
    }

    sub anonymous_label(ubyte sign) {
        if sign == '+' {
            p8asm_expr.anonymous_name(sign, p8asm_expr.plus_seen)
            p8asm_expr.plus_seen++
        } else {
            p8asm_expr.anonymous_name(sign, p8asm_expr.minus_seen)
            p8asm_expr.minus_seen++
        }
        uword e = p8asm_sym.find(0)
        if e == 0
            e = p8asm_sym.add(0)
        if e == 0
            error("no memory left for names")
        define_end(e, p8asm_expr.pc, true, true)
    }

    ; ---- a line ----

    sub statement() {
        p8asm_line.pos = 0
        p8asm_expr.star = p8asm_expr.pc
        last_label = 0
        if capturing {
            capture_line()
            return
        }
        if omitting != 0 {
            omitted_line()
            return
        }
        if nifs != 0 and (ifs[nifs - 1] & IF_ACTIVE) == 0 {
            skipped_line()
            return
        }
        if p8asm_line.at_end()
            return
        ubyte c = p8asm_line.cur()
        if c == '#' and p8asm_line.is_name_start(p8asm_line.text[p8asm_line.pos + 1]) {
            p8asm_line.pos++
            p8asm_line.name_here(not case_sensitive)
            if not macro_call()
                no_macro()
            return
        }
        if c == '*' {
            p8asm_line.pos++
            p8asm_line.skip()
            if p8asm_line.cur() != '=' {
                error("= expected behind *")
                return
            }
            p8asm_line.pos++
            set_address()
            return
        }
        if c == '+' or c == '-' {
            ubyte behind = p8asm_line.text[p8asm_line.pos + 1]
            if behind == 0 or behind == ' ' or behind == 9 or behind == ';' {
                p8asm_line.pos++
                anonymous_label(c)
                rest_of_line()
                return
            }
        }
        if c == '.' {
            directive()
            return
        }
        if not p8asm_line.is_name_start(c) {
            error("this is no label, instruction or directive")
            return
        }
        p8asm_line.name_here(not case_sensitive)
        if p8asm_line.cur() == ':' {
            p8asm_line.pos++
            define_label()
            rest_of_line()
            return
        }
        ubyte behind_name = p8asm_line.pos
        p8asm_line.skip()
        if p8asm_line.cur() == '=' {
            p8asm_line.pos++
            assignment()
            return
        }
        ubyte instruction = instruction_named()
        if instruction != p8asm_ops.NONE {
            p8asm_line.pos = behind_name
            operand(instruction)
            return
        }
        if directive_ahead() {
            macro_define()
            return
        }
        if macro_call()
            return
        define_label()
        rest_of_line()
    }

    ; is ".macro" at the place?  (The name in front is the macro's then, and no label.)
    sub directive_ahead() -> bool {
        ubyte p = p8asm_line.pos
        if p8asm_line.text[p] != '.'
            return false
        ubyte i
        for i in 0 to 4 {
            if p8asm_line.lower(p8asm_line.text[p + 1 + i]) != macro_word[i]
                return false
        }
        return not p8asm_line.is_name_char(p8asm_line.text[p + 6])
    }
    str macro_word = "macro"

    ; the number of the instruction whose name is p8asm_line.name
    sub instruction_named() -> ubyte {
        if p8asm_line.name_len != 3
            return p8asm_ops.NONE
        ; (with names in two cases, an instruction is in small letters, as for 64tass)
        if case_sensitive
            return p8asm_ops.find(p8asm_line.name[0], p8asm_line.name[1], p8asm_line.name[2])
        return p8asm_ops.find(p8asm_line.lower(p8asm_line.name[0]), p8asm_line.lower(p8asm_line.name[1]), p8asm_line.lower(p8asm_line.name[2]))
    }

    ; what follows a label on its line
    sub rest_of_line() {
        if p8asm_line.at_end()
            return
        ubyte c = p8asm_line.cur()
        if c == '.' {
            directive()
            return
        }
        if c == '#' and p8asm_line.is_name_start(p8asm_line.text[p8asm_line.pos + 1])
            p8asm_line.pos++
        else if c == '#' {
            error("more on the line than is understood")
            return
        }
        if p8asm_line.is_name_start(p8asm_line.cur()) {
            p8asm_line.name_here(not case_sensitive)
            ubyte instruction = p8asm_ops.NONE
            if c != '#'
                instruction = instruction_named()
            if instruction != p8asm_ops.NONE {
                operand(instruction)
                return
            }
            if macro_call()
                return
            error_with("no instruction and no macro:", p8asm_line.name)
            return
        }
        error("more on the line than is understood")
    }

    ; * = address
    sub set_address() {
        if not expr_now()
            return
        if p8asm_expr.value < 0 or p8asm_expr.value > $ffff {
            error("an address is 0 to $ffff")
            return
        }
        p8asm_expr.pc = p8asm_expr.value
        end_of_line()
    }

    ; ---- instructions ----

    ; Is the ( at the place around the whole operand, as in (zp),y and (addr)?  (Else it
    ; is the start of an expression: (2+3)*4,x.)
    sub indirect_here() -> bool {
        ubyte p = p8asm_line.pos
        ubyte depth = 0
        ubyte quote = 0
        repeat {
            ubyte c = p8asm_line.text[p]
            if c == 0
                return false
            if quote != 0 {
                if c == quote
                    quote = 0
            } else if c == '"' or c == '\''
                quote = c
            else if c == ';'
                return false
            else if c == '('
                depth++
            else if c == ')' {
                depth--
                if depth == 0
                    break
            }
            p++
        }
        p++
        while p8asm_line.text[p] == ' ' or p8asm_line.text[p] == 9
            p++
        return p8asm_line.text[p] == 0 or p8asm_line.text[p] == ';' or p8asm_line.text[p] == ','
    }

    ; is the register letter (x or y, in lower case) at the place, behind a comma?
    sub index_register(ubyte letter) -> bool {
        ubyte p = p8asm_line.pos
        if p8asm_line.text[p] != ','
            return false
        p++
        while p8asm_line.text[p] == ' ' or p8asm_line.text[p] == 9
            p++
        if p8asm_line.lower(p8asm_line.text[p]) != letter or p8asm_line.is_name_char(p8asm_line.text[p + 1])
            return false
        p8asm_line.pos = p + 1
        return true
    }

    sub no_such_operand(ubyte instruction, ubyte mode1, ubyte mode2) {
        if not c02 and (p8asm_ops.has(instruction, mode1, true) or p8asm_ops.has(instruction, mode2, true))
            error("that is the 65C02's (.cpu \"65c02\")")
        else
            error("the instruction has no such operand")
    }

    sub one_byte(ubyte instruction, ubyte mode) {
        if not p8asm_ops.has(instruction, mode, c02) {
            no_such_operand(instruction, mode, mode)
            return
        }
        emit(p8asm_ops.found_opcode)
        if p8asm_expr.final and p8asm_expr.known and (p8asm_expr.value < -128 or p8asm_expr.value > 255)
            error("the value does not fit in a byte")
        emit(lsb(p8asm_expr.value))
        end_of_line()
    }

    ; an address: in a byte when it fits and the instruction has that form
    sub byte_or_word(ubyte instruction, ubyte short_mode, ubyte long_mode) {
        bool small = p8asm_expr.known and p8asm_expr.value >= 0 and p8asm_expr.value < 256
        if small and p8asm_ops.has(instruction, short_mode, c02) {
            emit(p8asm_ops.found_opcode)
            emit(lsb(p8asm_expr.value))
        } else if p8asm_ops.has(instruction, long_mode, c02) {
            emit(p8asm_ops.found_opcode)
            if p8asm_expr.final and p8asm_expr.known and (p8asm_expr.value < 0 or p8asm_expr.value > $ffff)
                error("the address does not fit in 16 bits")
            emit_word(lsw(p8asm_expr.value))
        } else if p8asm_ops.has(instruction, short_mode, c02) {
            emit(p8asm_ops.found_opcode)
            if p8asm_expr.final and p8asm_expr.known
                error("the address must be in the zero page here")
            emit(lsb(p8asm_expr.value))
        } else {
            no_such_operand(instruction, short_mode, long_mode)
            return
        }
        end_of_line()
    }

    ; an instruction's operand, from the place on
    sub operand(ubyte instruction) {
        if p8asm_line.at_end() {
            if p8asm_ops.has(instruction, p8asm_ops.IMP, c02) or p8asm_ops.has(instruction, p8asm_ops.ACC, c02)
                emit(p8asm_ops.found_opcode)
            else if p8asm_ops.has(instruction, p8asm_ops.IMP, true) or p8asm_ops.has(instruction, p8asm_ops.ACC, true)
                error("that is the 65C02's (.cpu \"65c02\")")
            else
                error("the instruction needs an operand")
            return
        }
        ubyte c = p8asm_line.cur()
        if c == '#' {
            p8asm_line.pos++
            if expr()
                one_byte(instruction, p8asm_ops.IMM)
            return
        }
        if p8asm_line.lower(c) == 'a' and not p8asm_line.is_name_char(p8asm_line.text[p8asm_line.pos + 1]) and p8asm_ops.has(instruction, p8asm_ops.ACC, c02) {
            ; asl a
            ubyte keep = p8asm_line.pos
            p8asm_line.pos++
            if p8asm_line.at_end() {
                emit(p8asm_ops.found_opcode)
                return
            }
            p8asm_line.pos = keep
        }
        if c == '(' and indirect_here() {
            p8asm_line.pos++
            if not expr()
                return
            p8asm_line.skip()
            if index_register('x') {
                p8asm_line.skip()
                if p8asm_line.cur() != ')' {
                    error(") expected")
                    return
                }
                p8asm_line.pos++
                if p8asm_ops.has(instruction, p8asm_ops.IAX, c02) {
                    emit(p8asm_ops.found_opcode)
                    emit_word(lsw(p8asm_expr.value))
                    end_of_line()
                } else
                    one_byte(instruction, p8asm_ops.IZX)
                return
            }
            if p8asm_line.cur() != ')' {
                error(") expected")
                return
            }
            p8asm_line.pos++
            p8asm_line.skip()
            if index_register('y') {
                one_byte(instruction, p8asm_ops.IZY)
                return
            }
            if p8asm_ops.has(instruction, p8asm_ops.IND, c02) {
                emit(p8asm_ops.found_opcode)
                emit_word(lsw(p8asm_expr.value))
                end_of_line()
            } else
                one_byte(instruction, p8asm_ops.IZP)
            return
        }
        if not expr()
            return
        p8asm_line.skip()
        if index_register('x') {
            byte_or_word(instruction, p8asm_ops.ZPX, p8asm_ops.ABX)
            return
        }
        if index_register('y') {
            byte_or_word(instruction, p8asm_ops.ZPY, p8asm_ops.ABY)
            return
        }
        if not c02 and p8asm_ops.has(instruction, p8asm_ops.REL, true) and not p8asm_ops.has(instruction, p8asm_ops.REL, false) {
            error("that is the 65C02's (.cpu \"65c02\")")
            return
        }
        if p8asm_ops.has(instruction, p8asm_ops.REL, c02) {
            emit(p8asm_ops.found_opcode)
            long distance = p8asm_expr.value - p8asm_expr.pc - 1
            if p8asm_expr.final and p8asm_expr.known and (distance < -128 or distance > 127)
                error("the branch is too far")
            emit(lsb(distance))
            end_of_line()
            return
        }
        byte_or_word(instruction, p8asm_ops.ZP, p8asm_ops.ABS)
    }

    ; ---- directives ----

    sub directive() {
        p8asm_line.pos++
        p8asm_line.name_here(not case_sensitive)
        if p8asm_line.name_is("byte")
            data_list(1, 0, 255, false)
        else if p8asm_line.name_is("word")
            data_list(2, 0, 65535, false)
        else if p8asm_line.name_is("text")
            data_list(1, 0, 255, true)
        else if p8asm_line.name_is("null") {
            data_list(1, 0, 255, true)
            emit(0)
        } else if p8asm_line.name_is("ptext")
            counted_text()
        else if p8asm_line.name_is("char")
            data_list(1, -128, 127, false)
        else if p8asm_line.name_is("addr")
            data_list(2, 0, 65535, false)
        else if p8asm_line.name_is("sint")
            data_list(2, -32768, 32767, false)
        else if p8asm_line.name_is("long")
            data_list(3, 0, 16777215, false)
        else if p8asm_line.name_is("fill")
            fill()
        else if p8asm_line.name_is("align")
            align()
        else if p8asm_line.name_is("include")
            include()
        else if p8asm_line.name_is("binary")
            binary()
        else if p8asm_line.name_is("cpu")
            cpu()
        else if p8asm_line.name_is("end")
            stop = true
        else if p8asm_line.name_is("if") or p8asm_line.name_is("ifne")
            if_begin(1)
        else if p8asm_line.name_is("ifeq")
            if_begin(0)
        else if p8asm_line.name_is("ifpl")
            if_begin(2)
        else if p8asm_line.name_is("ifmi")
            if_begin(3)
        else if p8asm_line.name_is("elsif")
            if_else(true)
        else if p8asm_line.name_is("else")
            if_else(false)
        else if p8asm_line.name_is("endif") or p8asm_line.name_is("fi")
            if_end()
        else if p8asm_line.name_is("block")
            block_begin(BLOCK)
        else if p8asm_line.name_is("proc")
            proc_begin()
        else if p8asm_line.name_is("bend") or p8asm_line.name_is("endblock")
            block_end(BLOCK)
        else if p8asm_line.name_is("pend") or p8asm_line.name_is("endproc")
            proc_end()
        else if p8asm_line.name_is("enc")
            encoding()
        else if p8asm_line.name_is("macro")
            error("a .macro needs a name in front")
        else if p8asm_line.name_is("endm") or p8asm_line.name_is("endmacro")
            error("an .endm without a .macro")
        else if macro_call() {
            ; .name: a macro
        } else
            no_macro()
    }

    ; is the quote at the place the start of a text (and not of 'a'+1)?
    sub text_here() -> bool {
        ubyte p = p8asm_line.pos
        ubyte quote = p8asm_line.text[p]
        repeat {
            p++
            ubyte c = p8asm_line.text[p]
            if c == 0
                return true         ; (without an end: said when it is read)
            if c == quote {
                if p8asm_line.text[p + 1] != quote
                    break
                p++
            }
        }
        p++
        while p8asm_line.text[p] == ' ' or p8asm_line.text[p] == 9
            p++
        return p8asm_line.text[p] == 0 or p8asm_line.text[p] == ';' or p8asm_line.text[p] == ','
    }

    ; a text in quotes as bytes; a quote in it is written twice
    sub text_item(ubyte width) {
        ubyte quote = p8asm_line.cur()
        p8asm_line.pos++
        repeat {
            ubyte c = p8asm_line.cur()
            if c == 0 {
                error("a text has no end")
                return
            }
            p8asm_line.pos++
            if c == quote {
                if p8asm_line.cur() != quote
                    return
                p8asm_line.pos++
            }
            emit_value(p8asm_expr.converted(c) as long, width)
        }
    }

    ; values and texts with commas between them
    sub data_list(ubyte width, long lowest, long highest, bool texts) {
        repeat {
            p8asm_line.skip()
            ubyte c = p8asm_line.cur()
            if texts and (c == '"' or c == '\'') and text_here()
                text_item(width)
            else if c == '?' {
                ; room without a value
                p8asm_line.pos++
                if dry
                    dry_count += width
                else
                    p8asm_expr.pc += width
            } else {
                if not expr()
                    return
                if p8asm_expr.final and p8asm_expr.known and (p8asm_expr.value < lowest or p8asm_expr.value > highest)
                    error("a value does not fit")
                emit_value(p8asm_expr.value, width)
            }
            p8asm_line.skip()
            if p8asm_line.cur() != ','
                break
            p8asm_line.pos++
        }
        end_of_line()
    }

    ; .ptext: the length in a byte, then the text
    sub counted_text() {
        ubyte keep = p8asm_line.pos
        dry = true
        dry_count = 0
        data_list(1, 0, 255, true)
        dry = false
        p8asm_line.pos = keep
        if dry_count > 255
            error("a .ptext is longer than 255 bytes")
        emit(lsb(dry_count))
        data_list(1, 0, 255, true)
    }

    ; .fill count [, value]
    sub fill() {
        if not expr_now()
            return
        long count = p8asm_expr.value
        if count < 0 or count > 65536 {
            error("the count of .fill is 0 to 65536")
            return
        }
        p8asm_line.skip()
        if p8asm_line.cur() == ',' {
            p8asm_line.pos++
            if not expr()
                return
            ubyte value = lsb(p8asm_expr.value)
            while count != 0 {
                emit(value)
                count--
            }
        } else
            p8asm_expr.pc += count
        end_of_line()
    }

    ; .align step [, value]
    sub align() {
        if not expr_now()
            return
        long step = p8asm_expr.value
        if step < 1 or step > 65536 {
            error("the step of .align is 1 to 65536")
            return
        }
        bool filled = false
        ubyte value = 0
        p8asm_line.skip()
        if p8asm_line.cur() == ',' {
            p8asm_line.pos++
            if not expr()
                return
            value = lsb(p8asm_expr.value)
            filled = true
        }
        while p8asm_expr.pc % step != 0 {
            if filled
                emit(value)
            else
                p8asm_expr.pc++
        }
        end_of_line()
    }

    ; a file's name in quotes into `filename`
    sub filename_here() -> bool {
        p8asm_line.skip()
        ubyte quote = p8asm_line.cur()
        if quote != '"' and quote != '\'' {
            error("a file's name in quotes expected")
            return false
        }
        p8asm_line.pos++
        ubyte n = 0
        while p8asm_line.cur() != quote {
            if p8asm_line.cur() == 0 or n == len(filename) - 1 {
                error("a file's name has no end, or is too long")
                return false
            }
            filename[n] = p8asm_line.cur()
            n++
            p8asm_line.pos++
        }
        filename[n] = 0
        p8asm_line.pos++
        return n != 0
    }

    sub include() {
        if not filename_here()
            return
        end_of_line()
        if not p8asm_io.include(filename)
            error_with("cannot read", filename)
    }

    ; .binary "file" [, offset [, length]]
    sub binary() {
        if not filename_here()
            return
        long offset = 0
        long length = -1
        p8asm_line.skip()
        if p8asm_line.cur() == ',' {
            p8asm_line.pos++
            if not expr_now()
                return
            offset = p8asm_expr.value
            p8asm_line.skip()
            if p8asm_line.cur() == ',' {
                p8asm_line.pos++
                if not expr_now()
                    return
                length = p8asm_expr.value
            }
        }
        end_of_line()
        if not p8asm_io.binary_open(filename) {
            error_with("cannot read", filename)
            return
        }
        while offset > 0 and p8asm_io.binary_read()
            offset--
        while length != 0 and p8asm_io.binary_read() {
            emit(p8asm_io.binary_byte)
            length--
        }
        p8asm_io.binary_close()
    }

    sub cpu() {
        if not filename_here()
            return
        p8asm_line.name_len = 0
        while filename[p8asm_line.name_len] != 0 and p8asm_line.name_len < p8asm_line.MAX_NAME {
            p8asm_line.name[p8asm_line.name_len] = filename[p8asm_line.name_len]
            p8asm_line.name_len++
        }
        if p8asm_line.name_is("6502")
            c02 = false
        else if p8asm_line.name_is("65c02") or p8asm_line.name_is("w65c02")
            c02 = true
        else if p8asm_line.name_is("default")
            c02 = start_65c02
        else
            error_with("no such processor here:", filename)
        end_of_line()
    }

    sub encoding() {
        if not filename_here()
            return
        text_to_name()
        if p8asm_line.name_is("none")
            p8asm_expr.screen = false
        else if p8asm_line.name_is("screen")
            p8asm_expr.screen = true
        else
            error_with("no such encoding here:", filename)
        end_of_line()
    }

    ; `filename` as a name to compare, in small letters
    sub text_to_name() {
        p8asm_line.name_len = 0
        while filename[p8asm_line.name_len] != 0 and p8asm_line.name_len < p8asm_line.MAX_NAME {
            p8asm_line.name[p8asm_line.name_len] = p8asm_line.lower(filename[p8asm_line.name_len])
            p8asm_line.name_len++
        }
    }

    ; ---- .if ----

    ; kind: 0 true when the value is 0, 1 when it is not, 2 when it is not negative,
    ; 3 when it is
    sub if_begin(ubyte kind) {
        if nifs == MAX_IFS {
            error("too many .if inside each other")
            return
        }
        bool yes = false
        if expr_now() {
            when kind {
                0 -> yes = p8asm_expr.value == 0
                1 -> yes = p8asm_expr.value != 0
                2 -> yes = p8asm_expr.value >= 0
                else -> yes = p8asm_expr.value < 0
            }
            end_of_line()
        }
        ifs[nifs] = if yes IF_ACTIVE | IF_DONE else 0
        nifs++
    }

    ; .else and .elsif, in lines that are assembled or skipped
    sub if_else(bool condition) {
        if nifs == 0 {
            error("no .if is open")
            return
        }
        ubyte state = ifs[nifs - 1]
        if (state & IF_ELSE) != 0 {
            error("an .if has one .else, and it is the last")
            return
        }
        if not condition
            state |= IF_ELSE
        if (state & IF_DONE) != 0
            state &= ~IF_ACTIVE
        else if not condition
            state |= IF_ACTIVE | IF_DONE
        else if expr_now() and p8asm_expr.value != 0
            state |= IF_ACTIVE | IF_DONE
        ifs[nifs - 1] = state
    }

    sub if_end() {
        if nifs == 0
            error("no .if is open")
        else
            nifs--
    }

    ; a line that an .if leaves out: only what ends that is looked for
    sub skipped_line() {
        p8asm_line.skip()
        if p8asm_line.is_name_start(p8asm_line.cur()) {
            ; (a label in front)
            p8asm_line.name_here(false)
            if p8asm_line.cur() == ':'
                p8asm_line.pos++
            p8asm_line.skip()
        }
        if p8asm_line.cur() != '.'
            return
        p8asm_line.pos++
        p8asm_line.name_here(not case_sensitive)
        if p8asm_line.name_is("if") or p8asm_line.name_is("ifne") or p8asm_line.name_is("ifeq") or p8asm_line.name_is("ifpl") or p8asm_line.name_is("ifmi")
            skipped_ifs++
        else if p8asm_line.name_is("endif") or p8asm_line.name_is("fi") {
            if skipped_ifs != 0
                skipped_ifs--
            else
                nifs--
        } else if skipped_ifs == 0 {
            if p8asm_line.name_is("else")
                if_else(false)
            else if p8asm_line.name_is("elsif")
                if_else(true)
        }
    }

    ; ---- blocks ----

    ; A scope for names opens.  The label on the line, if there is one, is how they are
    ; reached from outside: label.name.
    sub block_begin(ubyte kind) {
        if p8asm_expr.nblocks == p8asm_expr.MAX_BLOCKS {
            error("too many blocks inside each other")
            return
        }
        scope_count++
        if last_label != 0
            p8asm_sym.set_child(last_label, scope_count)
        block_kind[p8asm_expr.nblocks] = kind
        block_local[p8asm_expr.nblocks] = p8asm_expr.scope
        p8asm_expr.blocks[p8asm_expr.nblocks] = scope_count
        p8asm_expr.nblocks++
        p8asm_expr.scope = scope_count
        if kind != EXPANSION
            end_of_line()
    }

    sub block_end(ubyte kind) {
        if p8asm_expr.nblocks == 0 or block_kind[p8asm_expr.nblocks - 1] != kind {
            if kind == BLOCK
                error("a .bend without its .block")
            else if kind == PROC
                error("a .pend without its .proc")
            else
                error("a macro ends inside a block that it opened")
            return
        }
        p8asm_expr.nblocks--
        p8asm_expr.scope = block_local[p8asm_expr.nblocks]
        if kind != EXPANSION
            end_of_line()
    }

    ; ---- .proc ----
    ; A .proc is a block whose label is a routine's.  When no line asks for that label
    ; or for a name inside, the routine is left out, as 64tass does: from the pass after
    ; the one that found it so.  What it used of the numbers for scopes and for labels
    ; without a name is kept under two names inside it that no source can have, so that
    ; everything behind it keeps its numbers.

    sub hidden(ubyte which) -> uword {
        p8asm_line.name[0] = which
        p8asm_line.name_len = 1
        p8asm_line.name_long = false
        uword sc = p8asm_expr.blocks[p8asm_expr.nblocks - 1]
        uword e = p8asm_sym.find(sc)
        if e == 0
            e = p8asm_sym.add(sc)
        return e
    }

    sub proc_begin() {
        uword label = last_label
        block_begin(PROC)
        if label == 0 or p8asm_expr.nblocks == 0
            return
        ubyte f = p8asm_sym.flags(label)
        p8asm_sym.set_flags(label, f | p8asm_sym.PROC)
        if (f & p8asm_sym.OMIT) != 0 {
            ; left out: go on behind its .pend with the numbers it had there
            uword e = hidden(1)
            if e != 0
                omit_scopes = lsw(p8asm_sym.value(e))
            e = hidden(2)
            if e != 0 {
                omit_plus = lsw(p8asm_sym.value(e))
                omit_minus = msw(p8asm_sym.value(e))
            }
            omitting = 1
        }
    }

    sub proc_end() {
        if p8asm_expr.nblocks != 0 and block_kind[p8asm_expr.nblocks - 1] == PROC {
            uword e = hidden(1)
            if e != 0
                p8asm_sym.set_value(e, scope_count as long)
            e = hidden(2)
            if e != 0
                p8asm_sym.set_value(e, mklong2(p8asm_expr.minus_seen, p8asm_expr.plus_seen))
        }
        block_end(PROC)
    }

    ; a line of a .proc that is left out: only its end is looked for
    sub omitted_line() {
        p8asm_line.skip()
        if p8asm_line.is_name_start(p8asm_line.cur()) {
            p8asm_line.name_here(false)
            if p8asm_line.cur() == ':'
                p8asm_line.pos++
            p8asm_line.skip()
        }
        if p8asm_line.cur() != '.'
            return
        p8asm_line.pos++
        p8asm_line.name_here(not case_sensitive)
        if p8asm_line.name_is("proc")
            omitting++
        else if p8asm_line.name_is("pend") or p8asm_line.name_is("endproc") {
            omitting--
            if omitting == 0 {
                scope_count = omit_scopes
                p8asm_expr.plus_seen = omit_plus
                p8asm_expr.minus_seen = omit_minus
                block_end(PROC)
            }
        }
    }

    ; ---- macros ----

    ; The name is no macro's.  In the first pass it may be one that is defined below:
    ; then the source is read again.
    sub no_macro() {
        if p8asm_expr.first_pass
            macro_missing = true
        else
            error_with("there is no macro or directive", p8asm_line.name)
    }

    ; name .macro [parameters]: the lines up to .endm are kept under the name
    sub macro_define() {
        uword e = define_begin(false)
        p8asm_line.pos += 6
        p8asm_line.skip()
        capturing = true
        keeping = false
        if e == 0
            return
        if p8asm_sym.pass_of(e) == pass {
            p8asm_sym.get_name(e)
            error_with("defined twice:", p8asm_line.name)
            return
        }
        p8asm_sym.set_pass(e, pass)
        if pass == 1 {
            keeping = true
            p8asm_sym.set_flags(e, p8asm_sym.KNOWN | p8asm_sym.MACRO)
            p8asm_sym.set_value(e, p8asm_sym.bottom as long)
            ; the first kept line is the one with the parameters' names
            ubyte n = 0
            while p8asm_line.text[p8asm_line.pos + n] != 0 and p8asm_line.text[p8asm_line.pos + n] != ';'
                n++
            keep(p8asm_line.pos, n)
        }
    }

    sub keep(ubyte from, ubyte n) {
        if keeping and not p8asm_sym.keep_line(from, n) {
            error("no memory left for a macro's lines")
            keeping = false
        }
    }

    ; a line between .macro and .endm
    sub capture_line() {
        p8asm_line.skip()
        if p8asm_line.cur() == '.' {
            ubyte keep_pos = p8asm_line.pos
            p8asm_line.pos++
            p8asm_line.name_here(true)
            if p8asm_line.name_is("endm") or p8asm_line.name_is("endmacro") {
                if keeping
                    p8asm_sym.keep_end()
                capturing = false
                return
            }
            p8asm_line.pos = keep_pos
        }
        ubyte n = 0
        while p8asm_line.text[n] != 0
            n++
        keep(0, n)
    }

    ; The name that was read is a macro's: its lines follow, with what is on the rest
    ; of this line as its arguments.  False when it is no macro.
    sub macro_call() -> bool {
        uword e = p8asm_expr.lookup()
        if e == 0 or (p8asm_sym.flags(e) & p8asm_sym.MACRO) == 0
            return false
        if nframes == MAX_FRAMES {
            error("too many macros inside each other")
            return true
        }
        uword place = lsw(p8asm_sym.value(e))
        frame_params[nframes] = place
        frame_line[nframes] = p8asm_sym.kept_next(place)
        ; the arguments: apart at the commas that are not in quotes or parentheses
        ubyte at = nframes * ARGS_SIZE
        ubyte room = ARGS_SIZE - 1
        ubyte count = 0
        ubyte depth = 0
        ubyte quote = 0
        bool any = false
        p8asm_line.skip()
        repeat {
            ubyte c = p8asm_line.cur()
            if c == 0 or (c == ';' and quote == 0)
                break
            p8asm_line.pos++
            if quote != 0 {
                if c == quote
                    quote = 0
            } else if c == '"' or c == '\''
                quote = c
            else if c == '('
                depth++
            else if c == ')'
                depth--
            else if c == ',' and depth == 0 {
                c = 0
                count++
                p8asm_line.skip()
            }
            if room == 0 {
                error("a macro's arguments are too long")
                return true
            }
            frame_args[at] = c
            at++
            room--
            any = true
        }
        ; (blanks behind the last one are not part of it)
        while any and frame_args[at - 1] == ' ' {
            at--
        }
        frame_args[at] = 0
        if any
            count++
        frame_nargs[nframes] = count
        nframes++
        block_begin(EXPANSION)
        return true
    }

    sub end_expansion() {
        nframes--
        block_end(EXPANSION)
    }

    ; which parameter has the name in p8asm_line.name (1 for the first)?  0: none
    sub parameter_named() -> ubyte {
        uword place = frame_params[nframes - 1]
        ubyte length = p8asm_sym.kept_len(place)
        ubyte number = 1
        ubyte i = 0
        while i < length {
            while i < length and p8asm_sym.kept_char(place, i) == ' '
                i++
            ubyte n = 0
            bool same = true
            while i < length and p8asm_line.is_name_char(p8asm_sym.kept_char(place, i)) {
                ubyte c = p8asm_sym.kept_char(place, i)
                if not case_sensitive
                    c = p8asm_line.lower(c)
                if n >= p8asm_line.name_len or p8asm_line.name[n] != c
                    same = false
                n++
                i++
            }
            if same and n == p8asm_line.name_len and n != 0
                return number
            while i < length and p8asm_sym.kept_char(place, i) != ','
                i++
            i++
            number++
        }
        return 0
    }

    ; The next line of the macro that is expanded into the line, with \1 to \9 and
    ; \name replaced by the arguments.  False at the macro's end.
    sub macro_line() -> bool {
        uword place = frame_line[nframes - 1]
        ubyte length = p8asm_sym.kept_len(place)
        if length == 255
            return false
        frame_line[nframes - 1] = p8asm_sym.kept_next(place)
        ubyte out = 0
        ubyte i = 0
        bool long_line = false
        while i < length {
            ubyte c = p8asm_sym.kept_char(place, i)
            i++
            ubyte number = 0
            if c == $5c and i < length {
                ubyte d = p8asm_sym.kept_char(place, i)
                if d >= '1' and d <= '9' {
                    number = d - '0'
                    i++
                } else if p8asm_line.is_name_start(d) {
                    ; \name
                    ubyte keep_i = i
                    p8asm_line.name_len = 0
                    while i < length and p8asm_line.is_name_char(p8asm_sym.kept_char(place, i)) and p8asm_line.name_len < p8asm_line.MAX_NAME {
                        d = p8asm_sym.kept_char(place, i)
                        p8asm_line.name[p8asm_line.name_len] = if case_sensitive d else p8asm_line.lower(d)
                        p8asm_line.name_len++
                        i++
                    }
                    number = parameter_named()
                    if number == 0
                        i = keep_i
                }
            }
            if number == 0 {
                if out == 255
                    long_line = true
                else {
                    p8asm_line.text[out] = c
                    out++
                }
            } else if number <= frame_nargs[nframes - 1] {
                ; the argument of that number
                ubyte at = (nframes - 1) * ARGS_SIZE
                while number != 1 {
                    while frame_args[at] != 0
                        at++
                    at++
                    number--
                }
                while frame_args[at] != 0 {
                    if out == 255
                        long_line = true
                    else {
                        p8asm_line.text[out] = frame_args[at]
                        out++
                    }
                    at++
                }
            }
        }
        p8asm_line.text[out] = 0
        if long_line
            error("a macro's line gets too long")
        return true
    }
}
