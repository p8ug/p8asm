#!/usr/bin/env python3
"""What a .pgz puts into memory: one line "address byte" for each byte that is not 0,
the lowest address ("first") and the address where the program starts.  Two files that load the same program give
the same lines, however they are cut into segments (a gap that one fills with zeros and
the other leaves out is the same too).

usage: pgzimage.py file.pgz        (or - for hex digits on the standard input)
"""
import sys

def main():
    if sys.argv[1] == "-":
        data = bytes.fromhex("".join(sys.stdin.read().split()))
    else:
        data = open(sys.argv[1], "rb").read()
    if data[:1] != b"Z":
        sys.exit("not a .pgz")
    memory = {}
    start = None
    at = 1
    while at + 6 <= len(data):
        address = int.from_bytes(data[at:at + 3], "little")
        length = int.from_bytes(data[at + 3:at + 6], "little")
        at += 6
        if length == 0:
            start = address
            continue
        if at + length > len(data):
            sys.exit("a segment is longer than the file")
        for i in range(length):
            memory[address + i] = data[at + i]
        at += length
    if at != len(data):
        sys.exit("bytes behind the last segment")
    for address in sorted(memory):
        if memory[address] != 0:
            print("%06x %02x" % (address, memory[address]))
    print("first", "none" if not memory else "%06x" % min(memory))
    print("start", "none" if start is None else "%06x" % start)

main()
