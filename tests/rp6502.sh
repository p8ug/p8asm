#!/bin/sh
# The module on a Picocomputer 6502: builds cli/asmtest.p8 for it, lets it assemble
# sources of tests/ok in the machine's emulator and compares each program, a .rp6502,
# with 64tass's: the ROM file's lengths and check sums must be right and its bytes
# 64tass's at their addresses (tools/image.py).
#
# Then tests/rp6502/hello.asm, a program for the machine itself: the ROM file that the
# module makes of it there is started in the emulator and must say its line.
#
# The emulator's drive is the directory it is started in.  RP6502_EMU names it
# (default: rp6502-emu in the path).
#
# Usage: tests/rp6502.sh [names...]      (needs p8c, 64tass, rp6502-emu and python3)
here=$(cd "$(dirname "$0")" && pwd)
root=$here/..
emu=${RP6502_EMU:-rp6502-emu}
if ! command -v "$emu" > /dev/null 2>&1; then
    echo "rp6502.sh: no rp6502-emu (RP6502_EMU names it)" >&2
    exit 2
fi
work=$(mktemp -d "${TMPDIR:-/tmp}/p8asm_rp6502.XXXXXX")
trap 'rm -rf "$work"' EXIT
[ $# -eq 0 ] && set -- hello allopcodes forward labels data expr modes include gaps cpu cond blocks macro enc procs bss inner basicline longbranch
if ! p8c -target rp6502 -srcdirs "$root/src:$root/io/rp6502:$root/out/rp6502" -out "$work" "$root/cli/asmtest.p8" > "$work/build.log" 2>&1; then
    cat "$work/build.log"
    exit 1
fi
# assembles $1 with the options $2 on the machine: what it said, and test.rp6502
machine() {
    rm -f "$work"/test.* "$work"/*.inc
    cp "$1" "$work/test.asm"
    cp "$here"/ok/*.inc "$here/ok/include.bin" "$work/"
    [ -n "$2" ] && printf '%s' "$2" > "$work/test.opt"
    (cd "$work" && timeout 120 "$emu" --headless --phi2 0 --memfill 0 --mute asmtest.rp6502 < /dev/null 2> /dev/null | tr -d '\r' > said)
    grep -o -E 'ok \$.*|[0-9]* errors|.*error: .*' "$work/said" | tail -3 | tr '\n' ' '
}
same=0
different=0
for name in "$@"; do
    source=$here/ok/$name.asm
    flags=$(sed -n '1s/^;! *//p' "$source")
    (cd "$here/ok" && 64tass -q $flags -o "$work/ref.prg" "$name.asm" > "$work/tass.log" 2>&1)
    opt=
    case " $flags " in *" --long-branch "*) opt=${opt}l ;; esac
    case " $flags " in *" -C "*) opt=${opt}c ;; esac
    case " $flags " in *" -c "*) opt=${opt}2 ;; esac
    case " $flags " in *" -a "*) opt=${opt}a ;; esac
    said=$(machine "$source" "$opt")
    python3 "$root/tools/image.py" "$work/ref.prg" | grep -v -e '^start' -e '^first' > "$work/ref.image"
    python3 "$root/tools/image.py" "$work/test.rp6502" > "$work/got.all" 2> "$work/got.err"
    grep -v -e '^start' -e '^first' "$work/got.all" > "$work/got.image"
    first=$(sed -n 's/^first //p' "$work/got.all")
    if [ -s "$work/ref.image" ] && cmp -s "$work/ref.image" "$work/got.image" && grep -q "^start $first\$" "$work/got.all"; then
        same=$((same + 1))
        echo "ok: $name ($said)"
    else
        different=$((different + 1))
        echo "DIFFERENT: $name: $said $(cat "$work/got.err")"
        diff "$work/ref.image" "$work/got.image" | head -4
    fi
done
# the machine's own program: assembled there, then started
said=$(machine "$here/rp6502/hello.asm" s)
line=$(cd "$work" && timeout 60 "$emu" --headless --phi2 0 --memfill 0 --mute test.rp6502 < /dev/null 2> /dev/null | tr -d '\r')
if [ "$line" = "p8asm on the rp6502" ]; then
    same=$((same + 1))
    echo "ok: rp6502/hello runs ($said)"
else
    different=$((different + 1))
    echo "DIFFERENT: rp6502/hello: $said it says: $line"
fi
echo "p8asm on the rp6502: $same as expected, $different different"
[ $different -eq 0 ]
