#!/bin/sh
# Assembles every file of tests/ok with 64tass and with p8asm and compares the two
# programs, then every file of tests/err with p8asm and compares what it says with
# the .txt beside it.
#
# Usage: tests/run.sh [p8asm]         (default: build/p8asm; 64tass and python3 must be in the PATH)
# A file's first line can have options for both: ;! -a -c
here=$(cd "$(dirname "$0")" && pwd)
p8asm=${1:-$here/../build/p8asm}
case $p8asm in /*) ;; *) p8asm=$(pwd)/$p8asm ;; esac
work=$(mktemp -d "${TMPDIR:-/tmp}/p8asm_test.XXXXXX")
trap 'rm -rf "$work"' EXIT
same=0
different=0
cd "$here/ok" || exit 1
for f in *.asm; do
    flags=$(sed -n '1s/^;! *//p' "$f")
    name=${f%.asm}
    if ! 64tass -q $flags -o "$work/$name.ref" "$f" > "$work/$name.tass" 2>&1; then
        different=$((different + 1))
        echo "DIFFERENT: ok/$f: 64tass does not take it: $(head -1 "$work/$name.tass")"
        continue
    fi
    if "$p8asm" -q $flags -o "$work/$name.prg" "$f" > "$work/$name.out" 2>&1 && cmp -s "$work/$name.ref" "$work/$name.prg"; then
        same=$((same + 1))
        echo "ok: ok/$f"
    else
        different=$((different + 1))
        echo "DIFFERENT: ok/$f"
        head -3 "$work/$name.out"
        [ -f "$work/$name.prg" ] && cmp "$work/$name.ref" "$work/$name.prg" | head -1
    fi
done
cd "$here/err" || exit 1
for f in *.asm; do
    [ -f "$f" ] || continue
    flags=$(sed -n '1s/^;! *//p' "$f")
    name=${f%.asm}
    "$p8asm" -q $flags -o "$work/$name.prg" "$f" > "$work/$name.out" 2>&1
    code=$?
    if [ $code -eq 1 ] && [ ! -f "$work/$name.prg" ] && cmp -s "$name.txt" "$work/$name.out"; then
        same=$((same + 1))
        echo "ok: err/$f"
    else
        different=$((different + 1))
        echo "DIFFERENT: err/$f (ended with $code)"
        diff "$name.txt" "$work/$name.out" | head -6
    fi
done
# a .pgz (the Foenix F256's program file): the same file as 64tass's for a program in one
# piece, and for one in several the same bytes at the same addresses
cd "$here/ok" || exit 1
for name in hello gaps sections; do
    exec_flag=
    [ $name = hello ] && exec_flag=--output-exec=start
    flags=$(sed -n '1s/^;! *//p' "$name.asm")
    64tass -q $flags --c256-pgz $exec_flag -o "$work/$name.ref.pgz" "$name.asm" > /dev/null 2>&1
    "$p8asm" -q $flags --c256-pgz $exec_flag -o "$work/$name.pgz" "$name.asm" > "$work/$name.out" 2>&1
    python3 "$here/../tools/image.py" "$work/$name.ref.pgz" | grep -v -e '^start' -e '^first' > "$work/ref.image"
    python3 "$here/../tools/image.py" "$work/$name.pgz" 2> /dev/null | grep -v -e '^start' -e '^first' > "$work/got.image"
    if [ -n "$exec_flag" ] && ! cmp -s "$work/$name.ref.pgz" "$work/$name.pgz"; then
        different=$((different + 1))
        echo "DIFFERENT: ok/$name.asm as a .pgz (the file)"
    elif [ -s "$work/ref.image" ] && cmp -s "$work/ref.image" "$work/got.image"; then
        same=$((same + 1))
        echo "ok: ok/$name.asm as a .pgz"
    else
        different=$((different + 1))
        echo "DIFFERENT: ok/$name.asm as a .pgz"
    fi
done
# a .rp6502 (the Picocomputer 6502's ROM file): its lengths and check sums are right, and
# it puts the bytes of 64tass's program at their addresses
for name in hello sections longbranch; do
    flags=$(sed -n '1s/^;! *//p' "$name.asm")
    64tass -q $flags -o "$work/$name.ref.prg" "$name.asm" > /dev/null 2>&1
    "$p8asm" -q $flags --rp6502 -o "$work/$name.rp6502" "$name.asm" > "$work/$name.out" 2>&1
    python3 "$here/../tools/image.py" "$work/$name.ref.prg" | grep -v '^start' > "$work/ref.image"
    python3 "$here/../tools/image.py" "$work/$name.rp6502" 2> "$work/got.err" | grep -v '^start' > "$work/got.image"
    if [ -s "$work/ref.image" ] && cmp -s "$work/ref.image" "$work/got.image"; then
        same=$((same + 1))
        echo "ok: ok/$name.asm as a .rp6502"
    else
        different=$((different + 1))
        echo "DIFFERENT: ok/$name.asm as a .rp6502 $(cat "$work/got.err")"
    fi
done
echo "p8asm tests: $same as expected, $different different"
[ $different -eq 0 ]
