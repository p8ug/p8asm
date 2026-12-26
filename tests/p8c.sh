#!/bin/sh
# Programs that p8c writes: each Prog8 source is built with p8c (which has 64tass
# assemble it) and its assembly is given to p8asm with the same options; the two
# programs must be the same.
#
# Usage: tests/p8c.sh <target>[:65816] <program.p8>...      (needs p8c with 64tass, and build/p8asm)
#        P8ASM names the command (default: build/p8asm)
here=$(cd "$(dirname "$0")" && pwd)
p8asm=${P8ASM:-$here/../build/p8asm}
target=$1
shift
# (p8c names the processor to 64tass on its command line, and ".cpu default" in the
# library's assembly goes back to that one)
cpu=
[ "$target" = mega65 ] && cpu=--m45gs02
# (a target as cx16:65816 is p8c's -target cx16 -cpu 65816)
p8cpu=
case $target in
    *:65816) p8cpu="-cpu 65816"; cpu=--m65816; target=${target%:*} ;;
esac
work=$(mktemp -d "${TMPDIR:-/tmp}/p8asm_p8c.XXXXXX")
trap 'rm -rf "$work"' EXIT
same=0
different=0
skipped=0
passes=0
for f in "$@"; do
    name=$(basename "$f" .p8)
    rm -f "$work"/*
    if ! p8c -target "$target" $p8cpu -out "$work" "$f" > "$work/p8c.log" 2>&1 || [ ! -f "$work/$name.prg" ] || [ ! -f "$work/$name.asm" ]; then
        skipped=$((skipped + 1))
        continue
    fi
    if "$p8asm" -a -C --long-branch $cpu -o "$work/$name.p8a" "$work/$name.asm" > "$work/out.log" 2>&1 && cmp -s "$work/$name.p8a" "$work/$name.prg"; then
        same=$((same + 1))
        passes=$((passes + $(sed -n 's/.* \([0-9]*\) passes.*/\1/p' "$work/out.log")))
    else
        different=$((different + 1))
        echo "DIFFERENT: $f: $(grep -m 1 'error' "$work/out.log" | sed 's|.*/||' | cut -c1-110)"
    fi
done
[ $same -gt 0 ] && echo "passes: $((passes * 10 / same)) tenths on average"
echo "p8c's programs ($target${p8cpu:+ $p8cpu}): $same the same as 64tass's, $different different, $skipped not built by p8c"
[ $different -eq 0 ]
