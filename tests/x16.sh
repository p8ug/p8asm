#!/bin/sh
# The module on a 6502: builds cli/asmtest.p8 for the Commander X16, lets it assemble
# sources of tests/ok in x16emu and compares each program with 64tass's.
#
# The sources are ASCII here and PETSCII on the machine, so each is converted first
# (small letters to PETSCII's small letters, capitals to its capitals); 64tass reads
# the ASCII file with -a, which makes the same of its texts.
#
# With OVERLAYS=1 the driver is built with the module spread over three overlays
# (tests/overlays.p8inc), its texts in them: what "%option overlay_data" asks of the
# module is tried that way.  A name with a directory (err/values) is a source of that
# directory of tests/; one with mistakes is tried by its messages (the .txt beside it).
#
# With XMEM=1 the names are kept in extended memory (p8asm_features.XMEM_NAMES).
#
# With CPU45=1 the module has the 45GS02's instructions (p8asm_features.CPU_45GS02): the
# assembler runs on the X16 and writes a program for the other processor.  With CPU816=1
# it has the 65816's.
#
# Usage: [OVERLAYS=1] [XMEM=1] [CPU45=1] [CPU816=1] tests/x16.sh [names...]      (needs p8c, 64tass, x16emu and python3)
here=$(cd "$(dirname "$0")" && pwd)
root=$here/..
work=$(mktemp -d "${TMPDIR:-/tmp}/p8asm_x16.XXXXXX")
trap 'rm -rf "$work"' EXIT
[ $# -eq 0 ] && set -- hello allopcodes forward labels data expr modes include gaps cpu cond blocks macro enc procs bss inner basicline longbranch err/cpu err/macroargs err/names err/nomacro err/says err/structure err/syntax err/tier3 err/unclosed err/undefined err/values
mkdir "$work/driver"
if [ -n "$OVERLAYS" ]; then
    cat "$here/overlays.p8inc" "$root/cli/asmtest.p8" > "$work/driver/asmtest.p8"
else
    cp "$root/cli/asmtest.p8" "$work/driver/asmtest.p8"
fi
# (XMEM=1: the names in extended memory, with the switch of tests/xmem)
own=
[ -n "$XMEM" ] && own=$here/xmem:
# (CPU45=1: with the 45GS02's instructions, the switch of cpu/45gs02)
[ -n "$CPU45" ] && own=$root/cpu/45gs02:
[ -n "$CPU816" ] && own=$root/cpu/65816:
if ! p8c -target cx16 -srcdirs "$own$root/src:$root/io:$root/out/stream" -out "$work" "$work/driver/asmtest.p8" > "$work/build.log" 2>&1; then
    cat "$work/build.log"
    exit 1
fi
petscii() {
    python3 -c '
import sys
out = bytearray()
for c in open(sys.argv[1], "rb").read():
    if 0x61 <= c <= 0x7a: c -= 0x20
    elif 0x41 <= c <= 0x5a: c += 0x80
    elif c == 0x0a: c = 0x0d
    out.append(c)
open(sys.argv[2], "wb").write(out)' "$1" "$2"
}
same=0
different=0
for name in "$@"; do
    rm -f "$work"/*.ASM "$work"/*.INC "$work"/TEST.PRG "$work/echo"
    source=$here/ok/$name.asm
    case $name in */*) source=$here/$name.asm ;; esac
    petscii "$source" "$work/TEST.ASM"
    for extra in "$here"/ok/*.inc; do
        petscii "$extra" "$work/$(basename "$extra" | tr a-z A-Z)"
    done
    cp "$here/ok/include.bin" "$work/INCLUDE.BIN"
    flags=$(sed -n '1s/^;! *//p' "$source")
    rm -f "$work/test.ref"
    (cd "$(dirname "$source")" && 64tass -q -a $flags -o "$work/test.ref" "$(basename "$source")" > "$work/tass.log" 2>&1)
    # (the options for the driver: letters in a file, in PETSCII's small letters)
    rm -f "$work/TEST.OPT"
    opt=
    case " $flags " in *" --long-branch "*) opt=${opt}L ;; esac
    case " $flags " in *" -C "*) opt=${opt}C ;; esac
    case " $flags " in *" -c "*) opt=${opt}2 ;; esac
    case " $flags " in *" --m45gs02 "*) opt=${opt}4 ;; esac
    case " $flags " in *" --m65816 "*) opt=${opt}8 ;; esac
    [ -n "$opt" ] && printf '%s' "$opt" > "$work/TEST.OPT"
    (cd "$work" && SDL_VIDEODRIVER=dummy SDL_AUDIODRIVER=dummy exec x16emu -prg asmtest.prg -run -warp -echo iso > echo 2>&1 < /dev/null) &
    emulator=$!
    ticks=0
    while kill -0 $emulator 2> /dev/null && [ $ticks -lt 300 ]; do
        if tr -d '\000\r' < "$work/echo" | grep -q 'OK \$\| ERRORS'; then
            break
        fi
        sleep 0.2
        ticks=$((ticks + 1))
    done
    sleep 0.3
    kill $emulator 2> /dev/null
    wait $emulator 2> /dev/null
    said=$(tr -d '\000\r' < "$work/echo" | grep -o 'OK \$.*\|[0-9]* ERRORS\|.*ERROR: .*' | tail -3 | tr '\n' ' ')
    if [ -f "${source%.asm}.txt" ]; then
        # (a source with mistakes: the messages, in small letters: the machine's are capitals,
        # and PETSCII's capitals other bytes)
        python3 -c '
import re, sys
text = open(sys.argv[1], "rb").read().decode("utf-8", "replace").replace("\0", "").replace("\r", "")
text = "".join(chr(ord(c) - 0x60) if 0xc1 <= ord(c) <= 0xda else c for c in text).lower()
for line in re.findall(r"test\.asm:(\d+: error: .*)", text): print(line)' "$work/echo" > "$work/said"
        grep 'error: ' "${source%.asm}.txt" | tr A-Z a-z | sed "s/^$(basename "$source")://" > "$work/expected"
        if cmp -s "$work/said" "$work/expected"; then
            same=$((same + 1))
            echo "ok: $name ($(wc -l < "$work/said" | tr -d ' ') messages)"
        else
            different=$((different + 1))
            echo "DIFFERENT: $name"
            diff "$work/expected" "$work/said" | head -10
        fi
    elif cmp -s "$work/test.ref" "$work/TEST.PRG"; then
        same=$((same + 1))
        echo "ok: $name ($said)"
    else
        different=$((different + 1))
        echo "DIFFERENT: $name: $said"
    fi
done
echo "p8asm on the X16: $same as expected, $different different"
[ $different -eq 0 ]
