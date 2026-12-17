; Timing on a C64: how long it takes to read TEST.ASM once, and to assemble it to
; TEST.PRG (tests/time64.sh).  Time is the first CIA's clock, in tenths of a second:
; that one goes on while the disk drive has the interrupts off.  What was measured is
; printed and written to the file TIMES; a write to $d7ff at the end stops VICE when
; it runs with -debugcart.

%import textio
%import conv
%import diskio
%import p8asm
%zeropage basicsafe

main {
    const uword HEAP = 12000
    ubyte[160] report
    ubyte report_len

    sub start() {
        p8asm_sym.init(memory("symbols", HEAP, 0), HEAP)
        p8asm_io.output_name = "@:test.prg"

        clock_start()
        uword lines = 0
        if p8asm_io.open("test.asm") {
            while p8asm_io.readline()
                lines++
            p8asm_io.close()
        }
        uword reading = clock()
        say("read ")
        number(reading)
        say(" lines ")
        number(lines)

        clock_start()
        bool good = p8asm.assemble("test.asm")
        uword assembling = clock()
        say(" asm ")
        number(assembling)
        say(" passes ")
        number(p8asm.passes)
        say(" bytes ")
        number(lsw(p8asm.end_address) - p8asm.first_address)
        say(" names ")
        number(p8asm_sym.count)
        say(" heap ")
        number(p8asm_sym.top + (HEAP - p8asm_sym.bottom))
        if not good
            say(" errors")
        txt.nl()
        ; (the drive is still busy with the program's end: asking how it went waits)
        void diskio.status()
        if diskio.f_open_w("@:times,s") {
            void diskio.f_write(report, report_len)
            diskio.f_close_w()
        }
        void diskio.status()
        @($d7ff) = 0
    }

    sub say(str text) {
        txt.print(text)
        ubyte i = 0
        while text[i] != 0 {
            report[report_len] = text[i]
            report_len++
            i++
        }
    }

    sub number(uword value) {
        say(conv.str_uw(value))
    }

    sub clock_start() {
        @($dc0e) |= $80             ; the mains are 50 Hz
        @($dc0f) &= $7f             ; writing sets the time
        @($dc0b) = 0
        @($dc0a) = 0
        @($dc09) = 0
        @($dc08) = 0                ; ... and starts it
    }

    sub bcd(ubyte value) -> ubyte {
        return (value >> 4) * 10 + (value & 15)
    }

    ; tenths of a second since clock_start()
    sub clock() -> uword {
        ubyte hours = @($dc0b)      ; (reading the hours holds the others still)
        ubyte minutes = bcd(@($dc0a))
        ubyte seconds = bcd(@($dc09))
        ubyte tenths = @($dc08)
        return (minutes as uword) * 600 + (seconds as uword) * 10 + tenths
    }
}
