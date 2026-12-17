#!/bin/sh
# Assembles every file of tests/ok with 64tass and with p8asm and compares the two
# programs, then every file of tests/err with p8asm and compares what it says with
# the .txt beside it.
#
# Usage: tests/run.sh [p8asm]         (default: build/p8asm; 64tass must be in the PATH)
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
echo "p8asm tests: $same as expected, $different different"
[ $different -eq 0 ]
