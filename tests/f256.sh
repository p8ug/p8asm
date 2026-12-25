#!/bin/sh
# The module on a Foenix F256: builds cli/asmtest.p8 for it, lets it assemble sources
# of tests/ok in MAME's F256K and compares each program, a .pgz, with 64tass's.
#
# The driver shows the file it wrote in hex; what that file and 64tass's put into
# memory must be the same (tools/pgzimage.py: the module writes a segment for every
# piece that it writes, 64tass one for every run of bytes).
#
# The machine is run by p8p8's tests/f256run.sh: F256RUN names that script, and the
# environment has what it asks for (F256_MAME, F256_ROMS, F256_SDCARD).
#
# Usage: F256RUN=.../tests/f256run.sh tests/f256.sh [names...]   (needs p8c, 64tass, mtools and python3)
here=$(cd "$(dirname "$0")" && pwd)
root=$here/..
if [ -z "$F256RUN" ] || [ ! -f "$F256RUN" ]; then
    echo "f256.sh: F256RUN must name p8p8's tests/f256run.sh" >&2
    exit 2
fi
work=$(mktemp -d "${TMPDIR:-/tmp}/p8asm_f256.XXXXXX")
trap 'rm -rf "$work"' EXIT
[ $# -eq 0 ] && set -- hello allopcodes forward labels data expr modes include gaps cpu cond blocks macro enc procs bss inner basicline longbranch
if ! p8c -target f256 -srcdirs "$root/src:$root/io:$root/out/stream" -out "$work" "$root/cli/asmtest.p8" > "$work/build.log" 2>&1; then
    cat "$work/build.log"
    exit 1
fi
same=0
different=0
for name in "$@"; do
    source=$here/ok/$name.asm
    rm -rf "$work/card"
    mkdir "$work/card"
    cp "$source" "$work/card/test.asm"
    cp "$here"/ok/*.inc "$here/ok/include.bin" "$work/card/"
    flags=$(sed -n '1s/^;! *//p' "$source")
    (cd "$here/ok" && 64tass -q $flags --c256-pgz -o "$work/ref.pgz" "$name.asm" > "$work/tass.log" 2>&1)
    opt=x
    case " $flags " in *" --long-branch "*) opt=${opt}l ;; esac
    case " $flags " in *" -C "*) opt=${opt}c ;; esac
    case " $flags " in *" -c "*) opt=${opt}2 ;; esac
    case " $flags " in *" -a "*) opt=${opt}a ;; esac
    printf '%s' "$opt" > "$work/card/test.opt"
    F256_FILES=$(echo "$work"/card/*) "$F256RUN" "$work/asmtest.pgz" | tr '\r' '\n' > "$work/said"
    said=$(grep -o -E 'ok \$.*|[0-9]* errors|.*error: .*' "$work/said" | tail -3 | tr '\n' ' ')
    # (64tass's file has no start; the module's starts at the first byte)
    python3 "$root/tools/pgzimage.py" "$work/ref.pgz" | grep -v -e '^start' -e '^first' > "$work/ref.image"
    sed -n '/^file$/,/^end$/p' "$work/said" | grep -v -e '^file$' -e '^end$' \
        | python3 "$root/tools/pgzimage.py" - > "$work/got.all" 2> "$work/got.err"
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
echo "p8asm on the F256: $same as expected, $different different"
[ $different -eq 0 ]
