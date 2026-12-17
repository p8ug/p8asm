; p8asm: the line that is being read, and the place in it; the message of an error.
%import strings

p8asm_line {
    %option ignore_unused, overlay_safe

    const ubyte MAX_NAME = 47       ; a name's longest length

    ubyte[256] text                 ; the line, ended by a 0
    ubyte pos                       ; the place in it

    ubyte[MAX_NAME + 1] name        ; the name that name_here() read
    ubyte name_len
    bool name_long                  ; it was longer than MAX_NAME: the rest is cut off

    ; The other blocks have "%option overlay_data": in a program with overlays their
    ; texts are in the overlay of the code that names them, where no other overlay and
    ; no code in main memory finds them.  So a text that leaves its subroutine is given
    ; to this block first, which is called with the overlay still there ("%option
    ; overlay_safe") and belongs in main memory.
    const ubyte MAX_MESSAGE = 63
    ubyte[MAX_MESSAGE + 1] message  ; the message that keep() or fail() was given last
    ubyte[1] nothing                ; an empty text
    bool failed                     ; an expression is wrong: message says how

    ; a copy of a message in main memory
    sub keep(str words) -> str {
        void strings.ncopy(words, message, MAX_MESSAGE)
        return message
    }

    ; an expression is wrong; its first mistake is the one that is said
    sub fail(str words) {
        if not failed {
            failed = true
            void strings.ncopy(words, message, MAX_MESSAGE)
        }
    }

    ; the character at the place, 0 at the line's end
    inline sub cur() -> ubyte {
        return text[pos]
    }

    sub skip() {
        while text[pos] == ' ' or text[pos] == 9 or text[pos] == 160
            pos++
    }

    ; skips blanks; true when nothing but a comment follows
    sub at_end() -> bool {
        skip()
        return text[pos] == 0 or text[pos] == ';'
    }

    ; (bytes above 127 are letters too: a name can be in UTF-8, as p8c writes floats.π)
    sub is_letter(ubyte c) -> bool {
        return (c >= 'a' and c <= 'z') or (c >= 'A' and c <= 'Z') or (c > 127 and c != 160)
    }

    sub is_digit(ubyte c) -> bool {
        return c >= '0' and c <= '9'
    }

    ; (an underscore is $5f in ASCII; PETSCII has it at $a4, and $5f is the arrow to the
    ;  left there, which sources that came from ASCII have in its place)
    sub is_underscore(ubyte c) -> bool {
        return c == $5f or c == $a4
    }

    sub is_name_start(ubyte c) -> bool {
        return is_letter(c) or is_underscore(c)
    }

    sub is_name_char(ubyte c) -> bool {
        return is_letter(c) or is_digit(c) or is_underscore(c)
    }

    sub lower(ubyte c) -> ubyte {
        if c >= 'A' and c <= 'Z'
            return c - 'A' + 'a'
        return c
    }

    ; Reads the name at the place into `name` (in lower case when `fold`) and moves
    ; behind it.
    sub name_here(bool fold) {
        name_len = 0
        name_long = false
        while is_name_char(text[pos]) {
            if name_len < MAX_NAME {
                name[name_len] = if fold lower(text[pos]) else text[pos]
                name_len++
            } else
                name_long = true
            pos++
        }
        name[name_len] = 0
    }

    ; is the name that was read this word?
    sub name_is(str wanted) -> bool {
        ubyte i = 0
        while i < name_len {
            if name[i] != wanted[i]
                return false
            i++
        }
        return wanted[i] == 0
    }
}
