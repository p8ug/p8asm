#!/usr/bin/env python3
"""What a program file puts into memory: one line "address byte" for each byte that is
not 0, the lowest address ("first") and the address where the program starts.  Two
files that load the same program give the same lines, however they are cut into
pieces (a gap that one fills with zeros and the other leaves out is the same too).

    a .pgz (the Foenix F256): "Z", segments, the start
    a .rp6502 (the Picocomputer 6502): "#!RP6502", chunks, the start at $fffc;
        every length and check sum of the file is tried
    a .prg: a load address in two bytes, then the bytes; no start

usage: image.py file        (or - for a .pgz as hex digits on the standard input)
"""
import sys
import zlib


def pgz(data):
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
    return memory, start


def number(text):
    if not text.startswith("$"):
        sys.exit("a number without $: " + text)
    return int(text[1:], 16)


def line_at(data, at):
    end = data.find(b"\r\n", at)
    if end < 0:
        sys.exit("a line without an end")
    return data[at:end].decode("ascii"), end + 2


def rp6502(data):
    first, at = line_at(data, 0)
    if first != "#!RP6502":
        sys.exit("not a .rp6502")
    group, at = line_at(data, at)
    if not group.startswith("#>"):
        sys.exit("no group of chunks")
    words = group[2:].split()
    length, crc = number(words[0]), number(words[1])
    if at + length != len(data):
        sys.exit("the group's length is %d, the file has %d" % (length, len(data) - at))
    if zlib.crc32(data[at:]) != crc:
        sys.exit("the group's check sum is wrong")
    memory = {}
    while at < len(data):
        line, at = line_at(data, at)
        words = line.split()
        address, length, crc = number(words[0]), number(words[1]), number(words[2])
        if length > 1024 or at + length > len(data):
            sys.exit("a chunk is too long")
        if zlib.crc32(data[at:at + length]) != crc:
            sys.exit("the check sum of the chunk at $%04x is wrong" % address)
        for i in range(length):
            memory[address + i] = data[at + i]
        at += length
    if 0xfffc not in memory or 0xfffd not in memory:
        sys.exit("no start at $fffc")
    start = memory.pop(0xfffc) + memory.pop(0xfffd) * 256
    return memory, start


def main():
    if sys.argv[1] == "-":
        data = bytes.fromhex("".join(sys.stdin.read().split()))
    else:
        data = open(sys.argv[1], "rb").read()
    if data[:8] == b"#!RP6502":
        memory, start = rp6502(data)
    elif sys.argv[1].endswith(".prg"):
        address = data[0] + data[1] * 256
        memory, start = {address + i: b for i, b in enumerate(data[2:])}, None
    elif data[:1] == b"Z":
        memory, start = pgz(data)
    else:
        sys.exit("not a .pgz or a .rp6502")
    for address in sorted(memory):
        if memory[address] != 0:
            print("%06x %02x" % (address, memory[address]))
    print("first", "none" if not memory else "%06x" % min(memory))
    print("start", "none" if start is None else "%06x" % start)


main()
