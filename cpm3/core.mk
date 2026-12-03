# Explicit core-only rules. Imported upstream Makefile remains unchanged.
.DEFAULT_GOAL := all
.SUFFIXES:
MAKEFLAGS += -r
ZXCC ?= zxcc
CPM_TIMEOUT ?= 120
PYTHON ?= python3
CHECK_ASM := $(PYTHON) ../../../tools/prepare_cpm3.py --check-asm-log
.DELETE_ON_ERROR:
.PHONY: all
all: bdos3.spr bnkbdos3.spr resbdos3.spr cpmldr.rel ccp.com
# No implicit rules to build the prebuilt assembler or linker.
rmac.com mac.com link.com:
	@test -s $@
# Log each invocation; report its output even on timeout.
define run
	@echo "CP/M tool: $(1) $(2) (log: $@.log)"
	@timeout --foreground "$(CPM_TIMEOUT)s" "$(ZXCC)" $(1) $(2) > "$@.log" 2>&1 || { status=$$?; cat "$@.log"; echo "Tool failed: $(1) $(2), status $$status" >&2; exit $$status; }
	@cat "$@.log"
	@test -s "$@"
endef
cpmbdosx.asm: cpmbdos1.asm conbdos.asm bdos30.asm
	cat $^ > $@
cpmbdos.asm: cpmbdos2.asm conbdos.asm bdos30.asm
	cat $^ > $@
cpmbdosx.rel cpmbdos.rel resbdos.rel cpmldr.rel loader3.rel: %.rel: %.asm makedate.lib rmac.com
	$(call run,rmac.com,$*)
	$(CHECK_ASM) "$@.log"
bdos3.spr: cpmbdosx.rel link.com
	$(call run,link.com,bdos3 +-= cpmbdosx +-[os])
bnkbdos3.spr: cpmbdos.rel link.com
	$(call run,link.com,bnkbdos3 +-= cpmbdos +-[os])
resbdos3.spr: resbdos.rel link.com
	$(call run,link.com,resbdos3 +-= +resbdos +-[os])
loader3.prl: loader3.rel link.com
	$(call run,link.com,loader3 +-[OP])
ccp3.hex ccpdate.hex: %.hex: %.asm makedate.lib mac.com
	$(call run,mac.com,$*)
	$(CHECK_ASM) "$@.log"
hexpat: hexpat.c
	$(CC) -o $@ $<
loader3a.tmp: loader3.prl
	dd if=$< of=$@ bs=128 skip=2
loader3b.tmp:
	dd if=/dev/zero of=$@ bs=128 count=19
loader3c.tmp: loader3a.tmp loader3b.tmp
	cat $^ > $@
loader3d.tmp: loader3c.tmp hexpat ccp3.hex
	./hexpat $< $@ < ccp3.hex
ccp.com: loader3d.tmp hexpat ccpdate.hex
	./hexpat $< $@ < ccpdate.hex
