#!/bin/sh
# How fast is the module on a C64?  Builds cli/asmtime.p8, puts a source on a disk
# image and lets x64sc assemble it: once with a 1541 as it is, once with VICE's
# quick disk (the KERNAL's calls answered by the emulator), which is close to what
# the assembling alone costs.  The program must be 64tass's.
#
# With XMEM=1 the names are kept in a REU (p8asm_features.XMEM_NAMES).
#
# Usage: [XMEM=1] tests/time64.sh [source.asm]     (default: tools/gen_big.py's; ASCII, as for 64tass -a)
#        (needs p8c, 64tass, python3, VICE's x64sc and c1541)
here=$(cd "$(dirname "$0")" && pwd)
root=$here/..
work=$(mktemp -d "${TMPDIR:-/tmp}/p8asm_time.XXXXXX")
[ -n "$TIME64_KEEP" ] || trap 'rm -rf "$work"' EXIT
source=$1
if [ -z "$source" ]; then
    source=$work/big.asm
    python3 "$root/tools/gen_big.py" > "$source"
fi
own=
reu=
if [ -n "$XMEM" ]; then
    own=$here/xmem:
    reu="-reu -reusize 512"
fi
p8c -target c64 -srcdirs "$own$root/src:$root/io:$root/out/stream" -out "$work" "$root/cli/asmtime.p8" > "$work/build.log" 2>&1 || { cat "$work/build.log"; exit 1; }
python3 -c '
import sys
out = bytearray()
for c in open(sys.argv[1], "rb").read():
    if 0x61 <= c <= 0x7a: c -= 0x20
    elif 0x41 <= c <= 0x5a: c += 0x80
    elif c == 0x0a: c = 0x0d
    out.append(c)
open(sys.argv[2], "wb").write(out)' "$source" "$work/test.asm"
(cd "$(dirname "$source")" && 64tass -q -a -o "$work/test.ref" "$(basename "$source")") || exit 1
echo "$(wc -l < "$source" | tr -d ' ') lines, $(wc -c < "$source" | tr -d ' ') bytes of source; the program is $(($(wc -c < "$work/test.ref") - 2)) bytes"
run() {
    # run <name> <options of x64sc...>: the program ends the emulator itself (the debug
    # cartridge), so that VICE writes the disk image before it goes
    name=$1
    shift
    (cd "$work" && c1541 -format "p8asm,64" d64 disk.d64 -write test.asm "test.asm,s" > /dev/null 2>&1)
    (cd "$work" && timeout 1800 x64sc -console -warp -debugcart $reu "$@" -8 disk.d64 \
        -autostartprgmode 1 -autostart asmtime.prg > vice.log 2>&1 < /dev/null)
    (cd "$work" && rm -f out.prg times.txt && c1541 disk.d64 -read test.prg out.prg -read "times,s" times.txt > /dev/null 2>&1)
    printf '%s: ' "$name"
    if [ -f "$work/times.txt" ]; then
        tr 'A-Z' 'a-z' < "$work/times.txt"
        echo
    else
        echo "no times"
    fi
    cmp -s "$work/out.prg" "$work/test.ref" && echo "    the program is 64tass's" || echo "    THE PROGRAM IS DIFFERENT"
}
echo "times are tenths of a second"
run "quick disk" +drive8truedrive -trapdevice8
run "1541" -drive8truedrive +trapdevice8
