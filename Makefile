# p8asm: a 6502 assembler as a Prog8 module, and its command for the host.
#
#   make            build/p8asm, the command (needs p8c)
#   make test       every file of tests/ against 64tass and the expected errors
#   make x16        the module on a Commander X16 in x16emu, against 64tass
#   make f256       the module on a Foenix F256 in MAME, against 64tass (F256RUN: p8p8's
#                   tests/f256run.sh, with the environment that script asks for)
#   make rp6502     the module on a Picocomputer 6502 in rp6502-emu, against 64tass
#   make check      does the module build for the 6502 machines?
#   make p8c        programs that p8c writes (P8SOURCES: Prog8 sources), against 64tass

P8C ?= p8c
SRCDIRS = src:io:out/stream
HOSTDIRS = cpu/all:src:io:out/memory
SOURCES = $(wildcard src/*.p8 io/*.p8 out/*/*.p8 cpu/*/*.p8) cli/p8asmcli.p8

build/p8asm: $(SOURCES)
	@mkdir -p build
	$(P8C) -target llvm64 -srcdirs $(HOSTDIRS) -o $@ cli/p8asmcli.p8

src/p8asm_ops.p8: tools/gen_ops.py
	python3 tools/gen_ops.py > $@

src/p8asm_ops45.p8: tools/gen_ops45.py
	python3 tools/gen_ops45.py > $@

src/p8asm_ops816.p8: tools/gen_ops816.py
	python3 tools/gen_ops816.py > $@

test: build/p8asm
	@tests/run.sh build/p8asm

x16:
	@tests/x16.sh
	@OVERLAYS=1 tests/x16.sh
	@XMEM=1 tests/x16.sh
	@OVERLAYS=1 XMEM=1 tests/x16.sh
	@CPU45=1 tests/x16.sh allopcodes allopcodes45 branches45 cpu45 longbranch err/cpu err/ops45 err/values45
	@CPU816=1 tests/x16.sh allopcodes allopcodes816 wide816 branches816 cpu816 longbranch err/ops816 err/values816

f256:
	@tests/f256.sh

rp6502:
	@tests/rp6502.sh

check:
	@for t in cx16 c64 c128 mega65 f256; do \
		rm -rf build/$$t; mkdir -p build/$$t; \
		dirs=$(SRCDIRS); [ $$t = mega65 ] && dirs=cpu/45gs02:$$dirs; \
		$(P8C) -target $$t -srcdirs $$dirs -out build/$$t cli/asmtest.p8 > build/check.log 2>&1 \
			&& echo "$$t: $$(cat build/$$t/asmtest.prg build/$$t/asmtest.pgz 2> /dev/null | wc -c | tr -d ' ') bytes" \
			|| { echo "$$t: does not build"; grep -v warning build/check.log | head -3; exit 1; }; \
	done
	@mkdir -p build/rp6502; \
	$(P8C) -target rp6502 -srcdirs src:io/rp6502:out/rp6502 -out build/rp6502 cli/asmtest.p8 > build/check.log 2>&1 \
		&& echo "rp6502: $$(wc -c < build/rp6502/asmtest.rp6502 | tr -d ' ') bytes" \
		|| { echo "rp6502: does not build"; grep -v warning build/check.log | head -3; exit 1; }

p8c: build/p8asm
	@tests/p8c.sh c64 $(P8SOURCES)
	@tests/p8c.sh cx16 $(P8SOURCES)
	@tests/p8c.sh mega65 $(P8SOURCES)
	@tests/p8c.sh cx16:65816 $(P8SOURCES)

clean:
	rm -rf build

.PHONY: test x16 f256 rp6502 check p8c clean
