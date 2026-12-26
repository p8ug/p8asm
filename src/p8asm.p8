; p8asm: a 6502 and 65C02 assembler for source in 64tass's syntax, as a module.
;
;       p8asm_sym.init(memory("symbols", 8192, 0), 8192)
;       if p8asm.assemble("game.asm") ...
;
; Where the source comes from and what is done with an error is the module p8asm_io's,
; where the program goes p8asm_out's: a program can have its own of both.
;
; The source is read several times: once for the addresses of the labels, again when
; an instruction's size was decided before a name had its value and that name turned
; out to fit in a byte, and once more for the program's bytes.

%import p8asm_line
%import p8asm_sym
%import p8asm_expr
%import p8asm_ops
%import p8asm_ops45
%import p8asm_ops816
%import p8asm_io
%import p8asm_out

p8asm {
    %option ignore_unused, overlay_data

    ; ---- options, set before assemble() ----
    bool case_sensitive = false     ; names in capitals and in small letters are different
    bool ascii = false              ; the source is ASCII: characters become PETSCII (64tass -a)
    bool start_65c02 = false        ; the 65C02's instructions without a .cpu line
    bool long_branches = false      ; a branch that is too far becomes one around a jmp
    bool start_45gs02 = false       ; the 45GS02's instructions without a .cpu line (in a
                                    ; build with p8asm_features.CPU_45GS02)
    bool start_65816 = false        ; the 65816's (... CPU_65816)
    ^^ubyte start_name = 0          ; the name of the label where the program starts
                                    ; (for a file that says so, a .pgz); 0: its first byte

    ; ---- the result ----
    uword errors
    ubyte passes
    bool any_output                 ; the program has bytes: from first_address ...
    uword first_address
    long end_address                ; ... to before this one
    uword start_address             ; where it starts: start_name's value, or first_address

    const ubyte MAX_PASSES = 14
    const uword WANTED = $fffe      ; the scope of names that the first pass could not place
    const ubyte MAX_ERRORS = 20     ; then the pass is given up

    const bool HAS45 = p8asm_features.CPU_45GS02
    const bool HAS816 = p8asm_features.CPU_65816
    const ubyte EXTRA_ONLY = 254    ; an instruction that p8asm_ops45 or p8asm_ops816 alone has
    ubyte pass
    bool c02
    bool c45                        ; the 45GS02 (c02 is true with it)
    bool c816                       ; the 65816 (c02 is true with it)
    bool wide_a                     ; ... after .al: # is 16 bits for the accumulator
    bool wide_x                     ; ... after .xl: for x and y
    ubyte forced                    ; @b, @w, @l in front of an address: 1, 2, 3
    ubyte extra                     ; the instruction's number in the processor's own table, or NONE
    ubyte in_front                  ; what its opcode has in front (p8asm_ops45.Q, LONG)
    bool resize                     ; pass 1: a size was decided too large
    bool changed                    ; a name got another value than in the pass before
    uword scope_count
    bool dry                        ; data is counted, not written
    uword dry_count
    bool gave_up
    bool fractions_ok               ; the expression is a name's value: 1.5 is let through
    long struct_return              ; in a .struct: the address to go on with behind it
    bool flipped                    ; a .proc is left out, or comes back, from the next pass on
    bool quiet                      ; errors are counted (unsaid_errors), not said
    uword unsaid_errors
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
    const ubyte STRUCT = 5
    const ubyte OUTER = 4           ; (a block that a name with dots put the next one in)
    ubyte[p8asm_expr.MAX_BLOCKS] block_kind
    uword[p8asm_expr.MAX_BLOCKS] block_local    ; the scope of local names before it

    ; macros
    ; sections: what is between .section and .send is placed where .dsection says
    const ubyte MAX_SECTIONS = 7
    const ubyte SECTION_NAME = 20
    ubyte[MAX_SECTIONS * SECTION_NAME] section_names
    long[MAX_SECTIONS] section_start    ; where it was placed in the pass before
    long[MAX_SECTIONS] section_size     ; ... and how long it was
    long[MAX_SECTIONS] section_placed   ; where this pass placed it (-1: not yet)
    long[MAX_SECTIONS] section_fill     ; how much of it this pass has had
    ubyte nsections
    const ubyte MAX_OPEN = 4
    ubyte[MAX_OPEN] open_section        ; the .section lines that are open
    long[MAX_OPEN] open_return          ; the address to go on with at the .send
    long[MAX_OPEN] open_from            ; the address where the piece started
    ubyte nopen

    ; the last jmp instructions that long branches made, for the next one to the same place
    const ubyte JUMPS = 16
    uword[JUMPS] jump_to
    uword[JUMPS] jump_at            ; 0: none
    ubyte jump_next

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
    ;
    ; The first pass finds the names.  A pass that leaves something open that changes
    ; what is assembled (a size decided too early, a .proc that turns out unused) is
    ; followed by another of its kind.  Then the program is written; when values still
    ; moved while it was, it is written again.  Such a pass keeps its errors to itself,
    ; since they may be gone with the next: when it is the last and has some, one more
    ; pass says them.
    sub assemble(str name) -> bool {
        errors = 0
        gave_up = false
        pass = 1
        p8asm_expr.reserved = WANTED - 1
        nsections = 0
        resize = false
        flipped = false
        quiet = false
        p8asm_expr.final = false
        p8asm_expr.case_sensitive = case_sensitive
        p8asm_expr.ascii = ascii
        run_pass(name)
        bool loud = false
        while errors == 0 {
            if pass == MAX_PASSES {
                error(p8asm_line.keep("the sizes of the instructions do not settle"))
                break
            }
            bool open_ends = resize or p8asm_expr.unsure or macro_missing or flipped
            resize = false
            pass++
            if open_ends {
                run_pass(name)
                continue
            }
            p8asm_expr.final = true
            quiet = not loud
            unsaid_errors = 0
            run_pass(name)
            quiet = false
            p8asm_expr.final = false
            find_start()
            if any_output and not p8asm_out.end()
                error(p8asm_line.keep("cannot write the program"))
            if loud
                break
            if changed or flipped
                continue
            if unsaid_errors == 0
                break
            loud = true
        }
        passes = pass
        return errors == 0
    }

    ; where the program starts, for the output module: before it ends the file
    sub find_start() {
        start_address = first_address
        if start_name == 0
            return
        ubyte n = 0
        while start_name[n] != 0 and n < p8asm_line.MAX_NAME {
            p8asm_line.name[n] = start_name[n]
            if not case_sensitive
                p8asm_line.name[n] = p8asm_line.lower(start_name[n])
            n++
        }
        p8asm_line.name[n] = 0
        p8asm_line.name_len = n
        uword e = p8asm_sym.find(0)
        if e != 0 and (p8asm_sym.flags(e) & p8asm_sym.KNOWN) != 0
            start_address = lsw(p8asm_sym.value(e))
        else
            error(p8asm_line.keep("the name of the program's start is not a label"))
    }

    sub run_pass(str name) {
        p8asm_expr.pc = 0
        p8asm_expr.scope = 0
        p8asm_expr.plus_seen = 0
        p8asm_expr.minus_seen = 0
        p8asm_expr.first_pass = pass == 1
        p8asm_expr.pass = pass
        p8asm_expr.shift = 0
        p8asm_expr.shifting = false
        scope_count = 0
        c45 = HAS45 and start_45gs02
        c816 = HAS816 and start_65816 and not c45
        c02 = start_65c02 or c45 or c816
        wide_a = false
        wide_x = false
        any_output = false
        back_said = false
        dry = false
        changed = false
        p8asm_expr.unnoticed = false
        nifs = 0
        fractions_ok = false
        p8asm_expr.in_struct = false
        jump_next = 0
        ubyte j
        for j in 0 to JUMPS - 1
            jump_at[j] = 0
        path_used = false
        nopen = 0
        ubyte k
        for k in 0 to MAX_SECTIONS - 1 {
            section_placed[k] = -1
            section_fill[k] = 0
        }
        omitting = 0
        macro_missing = false
        skipped_ifs = 0
        capturing = false
        nframes = 0
        p8asm_expr.nblocks = 0
        p8asm_expr.screen = false
        p8asm_expr.unsure = false
        flipped = false
        if not p8asm_io.open(name) {
            error_with(p8asm_line.keep("cannot read"), name)
            return
        }
        stop = false
        while not stop and next_line() {
            statement()
            if errors >= MAX_ERRORS or unsaid_errors >= MAX_ERRORS {
                if not gave_up and not quiet
                    p8asm_io.report(p8asm_line.keep("too many errors"), p8asm_line.nothing)
                gave_up = not quiet
                break
            }
        }
        procs_used()
        sections_end()

        if errors == 0 {
            if capturing
                error(p8asm_line.keep("a .macro has no .endm"))
            else if nifs != 0
                error(p8asm_line.keep("an .if has no .endif"))
            else if p8asm_expr.nblocks != 0
                error(p8asm_line.keep("a .block or .proc has no end"))
        }
        p8asm_io.close()
    }

    ; After a pass: a .proc that no line asked for is left out from the next pass on,
    ; and one that is asked for after all comes back.  Either is a change.
    sub procs_used() {
        uword e = p8asm_sym.first()
        while e != 0 {
            ubyte f = p8asm_sym.flags(e)
            if pass == 1 and (f & (p8asm_sym.PROC | p8asm_sym.USED)) == p8asm_sym.PROC {
                ; (a line above the routine asked for a name like its: that may be it)
                p8asm_sym.get_name(e)
                if p8asm_sym.find(WANTED) != 0
                    f |= p8asm_sym.USED
            }
            ubyte now = f & ~(p8asm_sym.USED | p8asm_sym.WAS_USED)
            if (f & p8asm_sym.USED) != 0
                now |= p8asm_sym.WAS_USED
            if (f & p8asm_sym.PROC) != 0 {
                now &= ~p8asm_sym.OMIT
                if (f & p8asm_sym.USED) == 0
                    now |= p8asm_sym.OMIT
                if (now & p8asm_sym.OMIT) != (f & p8asm_sym.OMIT)
                    flipped = true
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

    ; A mistake inside a .proc is said in the last pass only: before that the routine
    ; may be one that nothing asks for (the library's for another processor), which a
    ; later pass leaves out.
    sub in_proc_unsaid() -> bool {
        if p8asm_expr.final
            return false
        ubyte i = p8asm_expr.nblocks
        while i != 0 {
            i--
            if block_kind[i] == PROC
                return true
        }
        return false
    }

    sub error(str message) {
        if dry or in_proc_unsaid()
            return
        if quiet {
            unsaid_errors++
            return
        }
        errors++
        p8asm_io.report(message, p8asm_line.nothing)
    }

    sub error_with(str message, str detail) {
        if dry or in_proc_unsaid()
            return
        if quiet {
            unsaid_errors++
            return
        }
        errors++
        p8asm_io.report(message, detail)
    }

    ; an expression at the place; false, with the error said, when it is wrong
    sub expr() -> bool {
        if p8asm_expr.eval() {
            if p8asm_expr.inexact {
                ; (name = 1.5 is taken, as a name without a value)
                if not fractions_ok
                    error(p8asm_line.keep("a number with a fraction has no value here"))
                p8asm_expr.known = false
                p8asm_expr.missing = false
                return true
            }
            if p8asm_expr.missing {
                if p8asm_expr.missing_named
                    error_with(p8asm_line.keep("not defined:"), p8asm_expr.missing_name)
                else
                    error(p8asm_line.keep("there is no such + or - label"))
            }
            return true
        }
        error(p8asm_line.message)
        return false
    }

    ; ... that must have its value in the first pass already (a size, an address)
    sub expr_now() -> bool {
        if not expr()
            return false
        if not p8asm_expr.known {
            if p8asm_expr.first_pass
                error(p8asm_line.keep("this needs a value that is defined before the line"))
            return false
        }
        return true
    }

    sub end_of_line() {
        if not p8asm_line.at_end()
            error(p8asm_line.keep("more on the line than is understood"))
    }

    ; ---- the program's bytes ----

    sub emit(ubyte value) {
        if dry {
            dry_count++
            return
        }
        if p8asm_expr.final and not p8asm_expr.in_struct {
            if p8asm_expr.pc > $ffff or p8asm_expr.pc < 0 {
                if not back_said
                    error(p8asm_line.keep("the program goes beyond $ffff"))
                back_said = true
            } else {
                if not any_output {
                    any_output = true
                    first_address = lsw(p8asm_expr.pc)
                    end_address = p8asm_expr.pc
                    if not p8asm_out.begin(first_address) {
                        error(p8asm_line.keep("cannot write the program"))
                        back_said = true
                    }
                }
                if p8asm_out.RANDOM {
                    p8asm_out.put(lsw(p8asm_expr.pc), value)
                    if p8asm_expr.pc < (first_address as long)
                        first_address = lsw(p8asm_expr.pc)
                    if p8asm_expr.pc >= end_address
                        end_address = p8asm_expr.pc + 1
                } else if p8asm_expr.pc < end_address {
                    if not back_said
                        error(p8asm_line.keep("the address goes back to before bytes that are written"))
                    back_said = true
                } else {
                    ; (a gap in the middle is filled with zeros, as 64tass does)
                    while end_address < p8asm_expr.pc {
                        p8asm_out.put(lsw(end_address), 0)
                        end_address++
                    }
                    p8asm_out.put(lsw(end_address), value)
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
            error_with(p8asm_line.keep("name too long:"), p8asm_line.name)
            return 0
        }
        uword sc = 0
        if p8asm_expr.nblocks != 0
            sc = p8asm_expr.blocks[p8asm_expr.nblocks - 1]
        if path_used
            sc = path[path_len - 1]
        else if p8asm_line.is_underscore(p8asm_line.name[0])
            sc = p8asm_expr.scope
        if label and (path_used or not p8asm_line.is_underscore(p8asm_line.name[0])) {
            ; a label is where local names belong to from here on
            scope_count++
            p8asm_expr.scope = scope_count
        }
        uword e = p8asm_sym.find(sc)
        if e == 0
            e = p8asm_sym.add(sc)
        if e == 0
            error(p8asm_line.keep("no memory left for names"))
        return e
    }

    sub define_end(uword e, long value, bool known, bool label) {
        if e == 0
            return
        ubyte f = p8asm_sym.flags(e)
        if p8asm_sym.pass_of(e) == pass {
            p8asm_sym.get_name(e)
            if p8asm_line.name[0] == '+' or p8asm_line.name[0] == '-'
                error(p8asm_line.keep("p8asm: a label without a name twice"))
            else
                error_with(p8asm_line.keep("defined twice:"), p8asm_line.name)
            return
        }
        if pass == 1 {
            if (f & p8asm_sym.SIZED) != 0 and (not known or (value >= 0 and value < 256))
                resize = true
        } else if label and nopen == 0 and (f & p8asm_sym.KNOWN) != 0
            p8asm_expr.shift = value - p8asm_sym.value(e)
        if pass == 1 {
            ; (nothing to compare with)
        } else if ((f & p8asm_sym.KNOWN) != 0) != known or p8asm_sym.value(e) != value {
            changed = true
        }
        f &= p8asm_sym.SIZED | p8asm_sym.PROC | p8asm_sym.USED | p8asm_sym.OMIT | p8asm_sym.WAS_USED
        if known
            f |= p8asm_sym.KNOWN
        if label
            f |= p8asm_sym.LABEL
        p8asm_sym.set_value(e, value)
        p8asm_sym.set_flags(e, f)
        p8asm_sym.set_pass(e, pass)
        ; (a label in a section moves with the section: see sections_end)
        if label and nopen != 0
            p8asm_sym.set_section(e, open_section[nopen - 1] + 1)
        else
            p8asm_sym.set_section(e, 0)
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
        fractions_ok = true
        bool good = expr()
        fractions_ok = false
        p8asm_expr.unnoticed = false
        if not good
            return
        define_end(e, p8asm_expr.value, p8asm_expr.known, false)
        end_of_line()
    }

    ; name :?= value: the name gets the value unless a line above gave it one
    sub assignment_unless_defined() {
        uword sc = 0
        if p8asm_expr.nblocks != 0
            sc = p8asm_expr.blocks[p8asm_expr.nblocks - 1]
        uword e = p8asm_sym.find(sc)
        if e != 0 and p8asm_sym.pass_of(e) == pass
            return
        assignment()
    }

    ; outer.inner at the start of a line: a name inside a block, defined from outside
    ; (also above the block itself, which gets the scope then that the name was given).
    ; It is a value (= ...) or a label, which can be a block's again: the lines of that
    ; one see the names of the blocks it is in.
    const ubyte MAX_PATH = 4
    uword[MAX_PATH] path                ; the scopes of the names in front of the last
    ubyte path_len
    bool path_used                      ; ... are what the line's definition is in

    sub inner_definition() {
        uword e = p8asm_expr.lookup()
        if e == 0 {
            uword sc = 0
            if p8asm_expr.nblocks != 0
                sc = p8asm_expr.blocks[p8asm_expr.nblocks - 1]
            e = p8asm_sym.add(sc)
        }
        path_len = 0
        uword inside = 0
        while p8asm_line.cur() == '.' and p8asm_line.is_name_start(p8asm_line.text[p8asm_line.pos + 1]) {
            if e == 0 or path_len == MAX_PATH {
                error(p8asm_line.keep("no memory left for names, or too many dots"))
                return
            }
            inside = p8asm_sym.child(e)
            if inside == 0 {
                inside = p8asm_expr.reserved
                p8asm_expr.reserved--
                p8asm_sym.set_child(e, inside)
            }
            path[path_len] = inside
            path_len++
            p8asm_line.pos++
            p8asm_line.name_here(not case_sensitive)
            ; (the last name is looked up by what follows)
            if p8asm_line.cur() == '.' and p8asm_line.is_name_start(p8asm_line.text[p8asm_line.pos + 1]) {
                e = p8asm_sym.find(inside)
                if e == 0
                    e = p8asm_sym.add(inside)
            }
        }
        path_used = true
        if p8asm_line.cur() == ':' {
            p8asm_line.pos++
            define_label()
            rest_of_line()
        } else {
            p8asm_line.skip()
            if p8asm_line.cur() == '=' {
                p8asm_line.pos++
                assignment()
            } else {
                define_label()
                rest_of_line()
            }
        }
        path_used = false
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
            error(p8asm_line.keep("no memory left for names"))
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
                error(p8asm_line.keep("= expected behind *"))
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
            error(p8asm_line.keep("this is no label, instruction or directive"))
            return
        }
        p8asm_line.name_here(not case_sensitive)
        if p8asm_line.cur() == ':' {
            p8asm_line.pos++
            define_label()
            rest_of_line()
            return
        }
        if p8asm_line.cur() == '.' and p8asm_line.is_name_start(p8asm_line.text[p8asm_line.pos + 1]) {
            inner_definition()
            return
        }
        ubyte behind_name = p8asm_line.pos
        p8asm_line.skip()
        if p8asm_line.cur() == '=' {
            p8asm_line.pos++
            assignment()
            return
        }
        if p8asm_line.cur() == ':' and p8asm_line.text[p8asm_line.pos + 1] == '?' and p8asm_line.text[p8asm_line.pos + 2] == '=' {
            p8asm_line.pos += 3
            assignment_unless_defined()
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
        str macro_word = "macro"
        ubyte i
        for i in 0 to 4 {
            if p8asm_line.lower(p8asm_line.text[p + 1 + i]) != macro_word[i]
                return false
        }
        return not p8asm_line.is_name_char(p8asm_line.text[p + 6])
    }

    ; the number of the instruction whose name is p8asm_line.name
    sub instruction_named() -> ubyte {
        if p8asm_line.name_len != 3
            return p8asm_ops.NONE
        ; (with names in two cases, an instruction is in small letters, as for 64tass)
        ubyte c1 = p8asm_line.name[0]
        ubyte c2 = p8asm_line.name[1]
        ubyte c3 = p8asm_line.name[2]
        if not case_sensitive {
            c1 = p8asm_line.lower(c1)
            c2 = p8asm_line.lower(c2)
            c3 = p8asm_line.lower(c3)
        }
        ubyte found = p8asm_ops.find(c1, c2, c3)
        if HAS45 and c45 {
            extra = p8asm_ops45.find(c1, c2, c3)
            ; (wai and stp are not this processor's: their opcodes are asw and phz here)
            if found != p8asm_ops.NONE and p8asm_ops.has(found, p8asm_ops.IMP, true)
                    and (p8asm_ops.found_opcode == $cb or p8asm_ops.found_opcode == $db)
                found = p8asm_ops.NONE
            if found == p8asm_ops.NONE and extra != p8asm_ops.NONE
                found = EXTRA_ONLY
        }
        if HAS816 and c816 {
            extra = p8asm_ops816.find(c1, c2, c3)
            if found == p8asm_ops.NONE and extra != p8asm_ops.NONE
                found = EXTRA_ONLY
        }
        return found
    }

    ; Has the instruction this addressing mode on the processor of the moment?  Its
    ; opcode is in p8asm_ops.found_opcode then (emit_opcode() writes it).
    sub has(ubyte instruction, ubyte mode) -> bool {
        if HAS45 and c45 {
            if extra != p8asm_ops.NONE and p8asm_ops45.has(extra, mode) {
                p8asm_ops.found_opcode = p8asm_ops45.found_opcode
                in_front = p8asm_ops45.found_flags
                return true
            }
            ; ((zp) is written (zp),z for this one)
            if mode == p8asm_ops.IZP or instruction == EXTRA_ONLY
                return false
            in_front = 0
        }
        if HAS816 and c816 {
            if extra != p8asm_ops.NONE and p8asm_ops816.has(extra, mode) {
                p8asm_ops.found_opcode = p8asm_ops816.found_opcode
                return true
            }
            if instruction == EXTRA_ONLY
                return false
        }
        return p8asm_ops.has(instruction, mode, c02)
    }

    ; ... on the 65C02, whatever the processor of the moment is?
    sub has_c02(ubyte instruction, ubyte mode) -> bool {
        if (HAS45 or HAS816) and instruction == EXTRA_ONLY
            return false
        return p8asm_ops.has(instruction, mode, true)
    }

    sub emit_opcode() {
        if HAS45 and c45 {
            if in_front & p8asm_ops45.Q != 0 {
                emit($42)
                emit($42)
            }
            if in_front & p8asm_ops45.LONG != 0
                emit($ea)
        }
        emit(p8asm_ops.found_opcode)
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
            error(p8asm_line.keep("more on the line than is understood"))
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
            error_with(p8asm_line.keep("no instruction and no macro:"), p8asm_line.name)
            return
        }
        error(p8asm_line.keep("more on the line than is understood"))
    }

    ; * = address
    sub set_address() {
        if not expr_now()
            return
        if p8asm_expr.value < 0 or p8asm_expr.value > $ffff {
            error(p8asm_line.keep("an address is 0 to $ffff"))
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
        if not c02 and (has_c02(instruction, mode1) or has_c02(instruction, mode2))
            error(p8asm_line.keep("that is the 65C02's (.cpu \"65c02\")"))
        else
            error(p8asm_line.keep("the instruction has no such operand"))
    }

    sub one_byte(ubyte instruction, ubyte mode) {
        if not has(instruction, mode) {
            no_such_operand(instruction, mode, mode)
            return
        }
        emit_opcode()
        if p8asm_expr.final and p8asm_expr.known and (p8asm_expr.value < -128 or p8asm_expr.value > 255)
            error(p8asm_line.keep("the value does not fit in a byte"))
        emit(lsb(p8asm_expr.value))
        end_of_line()
    }

    ; an address: in a byte when it fits and the instruction has that form
    sub byte_or_word(ubyte instruction, ubyte short_mode, ubyte long_mode) {
        bool small = p8asm_expr.known and p8asm_expr.value >= 0 and p8asm_expr.value < 256
        if HAS816 {
            if c816 and (long_mode == p8asm_ops.ABS or long_mode == p8asm_ops.ABX) {
                ; an address of 24 bits: when it is asked for (@l), when the value is
                ; larger than 16 bits, or when the instruction has nothing else (jsl)
                ubyte far_mode = p8asm_ops816.ALG
                if long_mode == p8asm_ops.ABX
                    far_mode = p8asm_ops816.ALX
                bool far = forced == 3 or (forced == 0 and p8asm_expr.known and p8asm_expr.value > $ffff)
                if not far
                    far = not has(instruction, short_mode) and not has(instruction, long_mode)
                if far and has(instruction, far_mode) {
                    emit_opcode()
                    if p8asm_expr.final and p8asm_expr.known and (p8asm_expr.value < 0 or p8asm_expr.value > $ffffff)
                        error(p8asm_line.keep("the address does not fit in 24 bits"))
                    emit_value(p8asm_expr.value, 3)
                    end_of_line()
                    return
                }
            }
            if forced == 1
                small = true
            else if forced != 0
                small = false
        }
        if small and has(instruction, short_mode) {
            emit_opcode()
            emit(lsb(p8asm_expr.value))
        } else if has(instruction, long_mode) {
            emit_opcode()
            if p8asm_expr.final and p8asm_expr.known and (p8asm_expr.value < 0 or p8asm_expr.value > $ffff)
                error(p8asm_line.keep("the address does not fit in 16 bits"))
            emit_word(lsw(p8asm_expr.value))
        } else if has(instruction, short_mode) {
            emit_opcode()
            if p8asm_expr.final and p8asm_expr.known
                error(p8asm_line.keep("the address must be in the zero page here"))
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
            if has(instruction, p8asm_ops.IMP) or has(instruction, p8asm_ops.ACC)
                emit_opcode()
            else if has_c02(instruction, p8asm_ops.IMP) or has_c02(instruction, p8asm_ops.ACC)
                error(p8asm_line.keep("that is the 65C02's (.cpu \"65c02\")"))
            else
                error(p8asm_line.keep("the instruction needs an operand"))
            return
        }
        ubyte c = p8asm_line.cur()
        if HAS816 {
            forced = 0
            if c816 and has(instruction, p8asm_ops816.MV) {
                ; mvn from,to: the two banks, the second one first in the program
                if c == '#'
                    p8asm_line.pos++
                if not expr()
                    return
                long from_bank = p8asm_expr.value
                bool from_known = p8asm_expr.known
                p8asm_line.skip()
                if p8asm_line.cur() != ',' {
                    error(p8asm_line.keep(", expected"))
                    return
                }
                p8asm_line.pos++
                p8asm_line.skip()
                if p8asm_line.cur() == '#'
                    p8asm_line.pos++
                if not expr()
                    return
                if p8asm_expr.final and ((from_known and (from_bank < 0 or from_bank > 255)) or (p8asm_expr.known and (p8asm_expr.value < 0 or p8asm_expr.value > 255)))
                    error(p8asm_line.keep("the value does not fit in a byte"))
                void has(instruction, p8asm_ops816.MV)
                emit_opcode()
                emit(lsb(p8asm_expr.value))
                emit(lsb(from_bank))
                end_of_line()
                return
            }
        }
        if c == '#' {
            p8asm_line.pos++
            if not expr()
                return
            if HAS816 and has(instruction, p8asm_ops.IMM) {
                ; after .al, .xl the value is 16 bits (whatever the processor: so for 64tass)
                ubyte op = p8asm_ops.found_opcode
                if (wide_a and (op & $0f) == $09) or (wide_x and (op == $a0 or op == $a2 or op == $c0 or op == $e0)) {
                    emit_opcode()
                    if p8asm_expr.final and p8asm_expr.known and (p8asm_expr.value < -32768 or p8asm_expr.value > $ffff)
                        error(p8asm_line.keep("the value does not fit in 16 bits"))
                    emit_word(lsw(p8asm_expr.value))
                    end_of_line()
                    return
                }
            }
            if (HAS45 or HAS816) and (c45 or c816) and has(instruction, p8asm_ops45.IMW) {
                ; phw #word, pea #word
                emit_opcode()
                if p8asm_expr.final and p8asm_expr.known and (p8asm_expr.value < -32768 or p8asm_expr.value > $ffff)
                    error(p8asm_line.keep("the value does not fit in 16 bits"))
                emit_word(lsw(p8asm_expr.value))
                end_of_line()
                return
            }
            one_byte(instruction, p8asm_ops.IMM)
            return
        }
        if HAS45 and c45 {
            if p8asm_line.lower(c) == 'q' and not p8asm_line.is_name_char(p8asm_line.text[p8asm_line.pos + 1]) and has(instruction, p8asm_ops45.ACQ) {
                ; asl q
                ubyte keep_q = p8asm_line.pos
                p8asm_line.pos++
                if p8asm_line.at_end() {
                    emit_opcode()
                    return
                }
                p8asm_line.pos = keep_q
            }
            if c == '[' {
                ; [zp],z and [zp]: through a pointer of four bytes
                p8asm_line.pos++
                if not expr()
                    return
                p8asm_line.skip()
                if p8asm_line.cur() != ']' {
                    error(p8asm_line.keep("] expected"))
                    return
                }
                p8asm_line.pos++
                p8asm_line.skip()
                if index_register('z')
                    one_byte(instruction, p8asm_ops45.ILZ)
                else
                    one_byte(instruction, p8asm_ops45.ILP)
                return
            }
        }
        if p8asm_line.lower(c) == 'a' and not p8asm_line.is_name_char(p8asm_line.text[p8asm_line.pos + 1]) and has(instruction, p8asm_ops.ACC) {
            ; asl a
            ubyte keep = p8asm_line.pos
            p8asm_line.pos++
            if p8asm_line.at_end() {
                emit_opcode()
                return
            }
            p8asm_line.pos = keep
        }
        if HAS816 and c816 and c == '[' {
            ; [dp],y and [dp]: through a pointer of three bytes; jmp [address]
            p8asm_line.pos++
            if not expr()
                return
            p8asm_line.skip()
            if p8asm_line.cur() != ']' {
                error(p8asm_line.keep("] expected"))
                return
            }
            p8asm_line.pos++
            p8asm_line.skip()
            if index_register('y')
                one_byte(instruction, p8asm_ops816.ILY)
            else if has(instruction, p8asm_ops816.ILA) {
                emit_opcode()
                emit_word(lsw(p8asm_expr.value))
                end_of_line()
            } else
                one_byte(instruction, p8asm_ops816.ILP)
            return
        }
        if c == '(' and indirect_here() {
            p8asm_line.pos++
            if not expr()
                return
            p8asm_line.skip()
            if (HAS45 or HAS816) and (c45 or c816) and index_register('s') {
                ; (n,s),y
                p8asm_line.skip()
                if p8asm_line.cur() != ')' {
                    error(p8asm_line.keep(") expected"))
                    return
                }
                p8asm_line.pos++
                p8asm_line.skip()
                if index_register('y')
                    one_byte(instruction, p8asm_ops45.ISY)
                else
                    error(p8asm_line.keep("the instruction has no such operand"))
                return
            }
            if index_register('x') {
                p8asm_line.skip()
                if p8asm_line.cur() != ')' {
                    error(p8asm_line.keep(") expected"))
                    return
                }
                p8asm_line.pos++
                if has(instruction, p8asm_ops.IAX) {
                    emit_opcode()
                    emit_word(lsw(p8asm_expr.value))
                    end_of_line()
                } else
                    one_byte(instruction, p8asm_ops.IZX)
                return
            }
            if p8asm_line.cur() != ')' {
                error(p8asm_line.keep(") expected"))
                return
            }
            p8asm_line.pos++
            p8asm_line.skip()
            if index_register('y') {
                one_byte(instruction, p8asm_ops.IZY)
                return
            }
            if HAS45 and c45 and index_register('z') {
                one_byte(instruction, p8asm_ops45.IZZ)
                return
            }
            if has(instruction, p8asm_ops.IND) {
                emit_opcode()
                emit_word(lsw(p8asm_expr.value))
                end_of_line()
            } else
                one_byte(instruction, p8asm_ops.IZP)
            return
        }
        if HAS816 and c == '@' {
            ; @b, @w, @l: the address in one, two or three bytes whatever its value
            when p8asm_line.lower(p8asm_line.text[p8asm_line.pos + 1]) {
                'b' -> forced = 1
                'w' -> forced = 2
                'l' -> forced = 3
                else -> { }
            }
            if forced != 0 {
                p8asm_line.pos += 2
                p8asm_line.skip()
            }
        }
        p8asm_expr.shifting = has_c02(instruction, p8asm_ops.REL)
        bool good = expr()
        p8asm_expr.shifting = false
        if not good
            return
        p8asm_line.skip()
        if HAS816 and c816 and index_register('s') {
            one_byte(instruction, p8asm_ops816.SR)
            return
        }
        if index_register('x') {
            byte_or_word(instruction, p8asm_ops.ZPX, p8asm_ops.ABX)
            return
        }
        if index_register('y') {
            byte_or_word(instruction, p8asm_ops.ZPY, p8asm_ops.ABY)
            return
        }
        if not c02 and has_c02(instruction, p8asm_ops.REL) and not p8asm_ops.has(instruction, p8asm_ops.REL, false) {
            error(p8asm_line.keep("that is the 65C02's (.cpu \"65c02\")"))
            return
        }
        if HAS45 and c45 and has(instruction, p8asm_ops45.RLW) {
            ; bsr: always 16 bits
            long away = p8asm_expr.value - p8asm_expr.pc - 2
            emit_opcode()
            emit_word(lsw(away))
            end_of_line()
            return
        }
        if HAS816 and c816 and has(instruction, p8asm_ops816.RLW) {
            ; brl, per: 16 bits, from behind the instruction
            long from_next = p8asm_expr.value - p8asm_expr.pc - 3
            emit_opcode()
            emit_word(lsw(from_next))
            end_of_line()
            return
        }
        if has(instruction, p8asm_ops.REL) {
            long distance = p8asm_expr.value - p8asm_expr.pc - 2
            bool far = p8asm_expr.known and (distance < -128 or distance > 127)
            if HAS45 and c45 and far {
                ; the processor's own long branch: the opcode plus 3, 16 bits
                emit(p8asm_ops.found_opcode + 3)
                emit_word(lsw(distance))
            } else if far and long_branches {
                ; A jmp that an earlier branch to the same place left close by is used
                ; again (so does 64tass); else the opposite branch over a jmp (a bra is
                ; the jmp alone).
                long hop = 0
                ubyte k
                for k in 0 to JUMPS - 1 {
                    if jump_at[k] != 0 and jump_to[k] == lsw(p8asm_expr.value)
                        hop = (jump_at[k] as long) - p8asm_expr.pc - 2
                }
                if hop < 0 and hop >= -128 and p8asm_ops.found_opcode != $80 {
                    emit(p8asm_ops.found_opcode)
                    emit(lsb(hop))
                } else {
                    if p8asm_ops.found_opcode != $80 {
                        emit(p8asm_ops.found_opcode ^ $20)
                        emit(3)
                        ; (the jmp of a bra is not one that 64tass uses again)
                        jump_to[jump_next] = lsw(p8asm_expr.value)
                        jump_at[jump_next] = lsw(p8asm_expr.pc)
                        jump_next = (jump_next + 1) & (JUMPS - 1)
                    }
                    if HAS816 and c816 {
                        ; (the 65816: a brl in the jmp's place)
                        long from_brl = p8asm_expr.value - p8asm_expr.pc - 3
                        emit($82)
                        emit_word(lsw(from_brl))
                    } else {
                        emit($4c)
                        emit_word(lsw(p8asm_expr.value))
                    }
                }
            } else {
                emit(p8asm_ops.found_opcode)
                if far and p8asm_expr.final
                    error(p8asm_line.keep("the branch is too far"))
                emit(lsb(distance))
            }
            ; (how far it is can only be said when the label is known)
            if (long_branches or c45) and not p8asm_expr.known and p8asm_expr.first_pass
                p8asm_expr.unsure = true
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
        else if p8asm_line.name_is("dint")
            data_list(4, -2147483647 - 1, 2147483647, false)
        else if p8asm_line.name_is("section")
            section_begin()
        else if p8asm_line.name_is("send") or p8asm_line.name_is("endsection")
            section_end()
        else if p8asm_line.name_is("dsection")
            section_place()
        else if p8asm_line.name_is("cerror")
            conditional_error(true)
        else if p8asm_line.name_is("error")
            conditional_error(false)
        else if p8asm_line.name_is("cwarn") or p8asm_line.name_is("warn") {
            ; a warning: not said
        }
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
        else if HAS816 and p8asm_line.name_len == 2 and (p8asm_line.name_is("as") or p8asm_line.name_is("al") or p8asm_line.name_is("xs") or p8asm_line.name_is("xl")) {
            ; how wide # is from here on: for the accumulator, for x and y
            if p8asm_line.name[0] == 'a' or p8asm_line.name[0] == 'A'
                wide_a = p8asm_line.name[1] == 'l' or p8asm_line.name[1] == 'L'
            else
                wide_x = p8asm_line.name[1] == 'l' or p8asm_line.name[1] == 'L'
            end_of_line()
        }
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
        else if p8asm_line.name_is("struct")
            struct_begin()
        else if p8asm_line.name_is("endstruct") or p8asm_line.name_is("ends")
            struct_end()
        else if p8asm_line.name_is("macro")
            error(p8asm_line.keep("a .macro needs a name in front"))
        else if p8asm_line.name_is("endm") or p8asm_line.name_is("endmacro")
            error(p8asm_line.keep("an .endm without a .macro"))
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
                error(p8asm_line.keep("a text has no end"))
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
            else if texts and format_here()
                format_item()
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
                    error(p8asm_line.keep("a value does not fit"))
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
            error(p8asm_line.keep("a .ptext is longer than 255 bytes"))
        emit(lsb(dry_count))
        data_list(1, 0, 255, true)
    }

    ; .fill count [, value]
    sub fill() {
        if not expr_now()
            return
        long count = p8asm_expr.value
        if count < 0 or count > 65536 {
            error(p8asm_line.keep("the count of .fill is 0 to 65536"))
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
            error(p8asm_line.keep("the step of .align is 1 to 65536"))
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
            error(p8asm_line.keep("a file's name in quotes expected"))
            return false
        }
        p8asm_line.pos++
        ubyte n = 0
        while p8asm_line.cur() != quote {
            if p8asm_line.cur() == 0 or n == len(filename) - 1 {
                error(p8asm_line.keep("a file's name has no end, or is too long"))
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
            error_with(p8asm_line.keep("cannot read"), filename)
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
            error_with(p8asm_line.keep("cannot read"), filename)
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
        c45 = false
        c816 = false
        if p8asm_line.name_is("6502")
            c02 = false
        else if p8asm_line.name_is("65c02") or p8asm_line.name_is("w65c02")
            c02 = true
        else if HAS45 and p8asm_line.name_is("45gs02") {
            c02 = true
            c45 = true
        }
        else if HAS816 and p8asm_line.name_is("65816") {
            c02 = true
            c816 = true
        }
        else if p8asm_line.name_is("default") {
            c45 = HAS45 and start_45gs02
            c816 = HAS816 and start_65816 and not c45
            c02 = start_65c02 or c45 or c816
        }
        else
            error_with(p8asm_line.keep("no such processor here:"), filename)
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
            error_with(p8asm_line.keep("no such encoding here:"), filename)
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
            error(p8asm_line.keep("too many .if inside each other"))
            return
        }
        bool yes = false
        if condition_value() {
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

    ; The value that an .if asks about.  A name in it can be defined below: the first
    ; pass takes such a condition as false and another pass follows.
    sub condition_value() -> bool {
        if not expr()
            return false
        if not p8asm_expr.known {
            if p8asm_expr.first_pass
                p8asm_expr.unsure = true
            else if not p8asm_expr.final
                changed = true
            p8asm_expr.value = 0
        }
        return true
    }

    ; .else and .elsif, in lines that are assembled or skipped
    sub if_else(bool condition) {
        if nifs == 0 {
            error(p8asm_line.keep("no .if is open"))
            return
        }
        ubyte state = ifs[nifs - 1]
        if (state & IF_ELSE) != 0 {
            error(p8asm_line.keep("an .if has one .else, and it is the last"))
            return
        }
        if not condition
            state |= IF_ELSE
        if (state & IF_DONE) != 0
            state &= ~IF_ACTIVE
        else if not condition
            state |= IF_ACTIVE | IF_DONE
        else if condition_value() and p8asm_expr.value != 0
            state |= IF_ACTIVE | IF_DONE
        ifs[nifs - 1] = state
    }

    sub if_end() {
        if nifs == 0
            error(p8asm_line.keep("no .if is open"))
        else
            nifs--
    }

    ; in a line that is not assembled: go past the label in front (outer.inner too)
    sub label_passed() {
        if not p8asm_line.is_name_start(p8asm_line.cur())
            return
        p8asm_line.name_here(false)
        while p8asm_line.cur() == '.' and p8asm_line.is_name_start(p8asm_line.text[p8asm_line.pos + 1]) {
            p8asm_line.pos++
            p8asm_line.name_here(false)
        }
        if p8asm_line.cur() == ':'
            p8asm_line.pos++
        p8asm_line.skip()
    }

    ; a line that an .if leaves out: only what ends that is looked for
    sub skipped_line() {
        p8asm_line.skip()
        label_passed()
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
        if p8asm_expr.nblocks + (if path_used path_len else 0) >= p8asm_expr.MAX_BLOCKS {
            error(p8asm_line.keep("too many blocks inside each other"))
            return
        }
        if path_used {
            ; outer.inner .proc: its lines are inside outer too
            ubyte k
            for k in 0 to path_len - 1 {
                block_kind[p8asm_expr.nblocks] = OUTER
                block_local[p8asm_expr.nblocks] = p8asm_expr.scope
                p8asm_expr.blocks[p8asm_expr.nblocks] = path[k]
                p8asm_expr.nblocks++
            }
            path_used = false
        }
        scope_count++
        uword id = scope_count
        if last_label != 0 {
            ; (a name can have its scope already: name.inner = value above the block)
            if p8asm_sym.child(last_label) != 0
                id = p8asm_sym.child(last_label)
            else
                p8asm_sym.set_child(last_label, id)
        }
        block_kind[p8asm_expr.nblocks] = kind
        block_local[p8asm_expr.nblocks] = p8asm_expr.scope
        p8asm_expr.blocks[p8asm_expr.nblocks] = id
        p8asm_expr.nblocks++
        p8asm_expr.scope = id
        if kind != EXPANSION and kind != STRUCT
            end_of_line()
    }

    ; name .struct [parameters] ... .endstruct: the pattern of a record.  Its lines make
    ; no bytes: the labels in them are the places of the fields, counted from 0, as
    ; name.field.  (Records made from it, .dstruct, are not there.)
    sub struct_begin() {
        if p8asm_expr.in_struct {
            error(p8asm_line.keep("a .struct inside a .struct"))
            return
        }
        block_begin(STRUCT)
        struct_return = p8asm_expr.pc
        p8asm_expr.pc = 0
        p8asm_expr.in_struct = true
    }

    sub struct_end() {
        if not p8asm_expr.in_struct {
            error(p8asm_line.keep("an .endstruct without its .struct"))
            return
        }
        p8asm_expr.in_struct = false
        p8asm_expr.pc = struct_return
        block_end(STRUCT)
    }

    sub block_end(ubyte kind) {
        if p8asm_expr.nblocks == 0 or block_kind[p8asm_expr.nblocks - 1] != kind {
            if kind == BLOCK
                error(p8asm_line.keep("a .bend without its .block"))
            else if kind == STRUCT
                error(p8asm_line.keep("an .endstruct without its .struct"))
            else if kind == PROC
                error(p8asm_line.keep("a .pend without its .proc"))
            else
                error(p8asm_line.keep("a macro ends inside a block that it opened"))
            return
        }
        p8asm_expr.nblocks--
        p8asm_expr.scope = block_local[p8asm_expr.nblocks]
        while p8asm_expr.nblocks != 0 and block_kind[p8asm_expr.nblocks - 1] == OUTER {
            p8asm_expr.nblocks--
            p8asm_expr.scope = block_local[p8asm_expr.nblocks]
        }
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
        label_passed()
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
            error_with(p8asm_line.keep("there is no macro or directive"), p8asm_line.name)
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
            error_with(p8asm_line.keep("defined twice:"), p8asm_line.name)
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
            error(p8asm_line.keep("no memory left for a macro's lines"))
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
            error(p8asm_line.keep("too many macros inside each other"))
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
                error(p8asm_line.keep("a macro's arguments are too long"))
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
            error(p8asm_line.keep("a macro's line gets too long"))
        return true
    }

    ; ---- format("text %d", value) in a list of texts ----

    sub format_here() -> bool {
        str format_word = "format"
        ubyte i
        for i in 0 to 5 {
            if p8asm_line.lower(p8asm_line.text[p8asm_line.pos + i]) != format_word[i]
                return false
        }
        return p8asm_line.text[p8asm_line.pos + 6] == '('
    }

    ; The text with each %d replaced by the number that follows it as an argument.
    ; (Of 64tass's format() this much is there: what a line of BASIC with SYS needs.)
    sub format_item() {
        p8asm_line.pos += 7
        p8asm_line.skip()
        ubyte quote = p8asm_line.cur()
        if quote != '"' and quote != '\'' {
            error(p8asm_line.keep("format() starts with a text"))
            return
        }
        ubyte at = p8asm_line.pos + 1
        ; where the arguments start
        ubyte args = at
        while p8asm_line.text[args] != quote {
            if p8asm_line.text[args] == 0 {
                error(p8asm_line.keep("a text has no end"))
                return
            }
            args++
        }
        args++
        repeat {
            ubyte c = p8asm_line.text[at]
            at++
            if c == quote
                break
            if c == '%' and p8asm_line.lower(p8asm_line.text[at]) == 'd' {
                at++
                p8asm_line.pos = args
                p8asm_line.skip()
                if p8asm_line.cur() != ',' {
                    error(p8asm_line.keep("format() has fewer values than %d"))
                    return
                }
                p8asm_line.pos++
                if not expr()
                    return
                args = p8asm_line.pos
                if not p8asm_expr.known and p8asm_expr.first_pass
                    p8asm_expr.unsure = true        ; (how many digits?)
                decimal(p8asm_expr.value)
            } else
                emit(p8asm_expr.converted(c))
        }
        p8asm_line.pos = args
        p8asm_line.skip()
        if p8asm_line.cur() != ')' {
            error(p8asm_line.keep(") expected behind format()'s values"))
            return
        }
        p8asm_line.pos++
    }

    ubyte[12] digits
    sub decimal(long value) {
        if value < 0 {
            emit(p8asm_expr.converted('-'))
            value = -value
        }
        ubyte n = 0
        repeat {
            digits[n] = lsb(value % 10) + '0'
            n++
            value /= 10
            if value == 0
                break
        }
        while n != 0 {
            n--
            emit(p8asm_expr.converted(digits[n]))
        }
    }

    ; .cerror condition, "message" and .error "message"
    sub conditional_error(bool condition) {
        bool said = true
        if condition {
            if not expr()
                return
            said = p8asm_expr.known and p8asm_expr.value != 0
            p8asm_line.skip()
            if p8asm_line.cur() == ','
                p8asm_line.pos++
        }
        if not said or not p8asm_expr.final
            return
        ; the message: the first text on the rest of the line
        p8asm_line.skip()
        ubyte quote = p8asm_line.cur()
        ubyte n = 0
        if quote == '"' or quote == '\'' {
            p8asm_line.pos++
            while p8asm_line.cur() != 0 and p8asm_line.cur() != quote and n < len(filename) - 1 {
                filename[n] = p8asm_line.cur()
                n++
                p8asm_line.pos++
            }
        }
        filename[n] = 0
        error_with(p8asm_line.keep("the source says:"), filename)
    }

    ; ---- sections ----
    ; What is between .section name and .send goes where .dsection name is, which can be
    ; below.  So such a piece is assembled at the address it had in the pass before
    ; (the first pass does not know one: there is always another), and the .dsection
    ; leaves the room that the pieces took then.

    ; the number of the section whose name is at the place (made when it is new);
    ; 255 when there is no room for another
    sub section_named() -> ubyte {
        p8asm_line.skip()
        p8asm_line.name_here(false)
        if p8asm_line.name_len == 0 or p8asm_line.name_len >= SECTION_NAME {
            error(p8asm_line.keep("a section's name expected (up to 19 characters)"))
            return 255
        }
        ubyte n = 0
        ubyte i
        while n < nsections {
            ubyte at = n * SECTION_NAME
            i = 0
            while i <= p8asm_line.name_len and section_names[at + i] == p8asm_line.name[i]
                i++
            if i > p8asm_line.name_len
                return n
            n++
        }
        if nsections == MAX_SECTIONS {
            error(p8asm_line.keep("too many sections"))
            return 255
        }
        for i in 0 to p8asm_line.name_len
            section_names[nsections * SECTION_NAME + i] = p8asm_line.name[i]
        section_start[nsections] = 0
        section_size[nsections] = 0
        section_placed[nsections] = -1
        section_fill[nsections] = 0
        nsections++
        p8asm_expr.unsure = true
        return nsections - 1
    }

    sub section_begin() {
        ubyte n = section_named()
        if n == 255
            return
        if nopen == MAX_OPEN {
            error(p8asm_line.keep("too many sections inside each other"))
            return
        }
        open_section[nopen] = n
        open_return[nopen] = p8asm_expr.pc
        p8asm_expr.pc = section_start[n] + section_fill[n]
        open_from[nopen] = p8asm_expr.pc
        nopen++
        end_of_line()
    }

    sub section_end() {
        if nopen == 0 {
            error(p8asm_line.keep("a .send without its .section"))
            return
        }
        nopen--
        ubyte n = open_section[nopen]
        section_fill[n] += p8asm_expr.pc - open_from[nopen]
        p8asm_expr.pc = open_return[nopen]
    }

    ; .dsection name: here it is
    sub section_place() {
        ubyte n = section_named()
        if n == 255
            return
        if section_placed[n] != -1 {
            error(p8asm_line.keep("a section is placed once"))
            return
        }
        section_placed[n] = p8asm_expr.pc
        p8asm_expr.pc += section_size[n]
        end_of_line()
    }

    ; after a pass: where the sections were placed and how long they got is what the
    ; next pass goes by
    sub sections_end() {
        if nopen != 0 and errors == 0
            error(p8asm_line.keep("a .section has no .send"))
        ubyte n = 0
        while n < nsections {
            if section_placed[n] == -1 and section_fill[n] == 0
                section_placed[n] = section_start[n]
            n++
        }
        ; The labels in a section got their addresses from where the section was in the
        ; pass before.  When it is somewhere else now, they are moved along, so that the
        ; next pass has them right from its first line.
        uword e = p8asm_sym.first()
        while e != 0 {
            n = p8asm_sym.section_of(e)
            if n != 0 and n <= nsections and section_placed[n - 1] != -1 and section_placed[n - 1] != section_start[n - 1]
                p8asm_sym.set_value(e, p8asm_sym.value(e) + section_placed[n - 1] - section_start[n - 1])
            e = p8asm_sym.next(e)
        }
        n = 0
        while n < nsections {
            if section_placed[n] == -1 {
                if section_fill[n] != 0 and errors == 0 and not p8asm_expr.first_pass {
                    error(p8asm_line.keep("a section is used and nowhere placed (.dsection)"))
                    return
                }
                section_placed[n] = 0
            }
            if section_placed[n] != section_start[n] or section_fill[n] != section_size[n]
                changed = true
            section_start[n] = section_placed[n]
            section_size[n] = section_fill[n]
            n++
        }
    }
}
