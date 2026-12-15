PYTHON ?= python3
ZXCC ?= zxcc
CPM_TIMEOUT ?= 120
# Final images follow fm11-cpm80's directory convention.
MULTI_SECTOR ?= 0
CONSOLE_IRQ ?= 1
ifneq ($(filter $(MULTI_SECTOR),0 1),$(MULTI_SECTOR))
$(error MULTI_SECTOR must be 0 or 1)
endif
ifneq ($(filter $(CONSOLE_IRQ),0 1),$(CONSOLE_IRQ))
$(error CONSOLE_IRQ must be 0 or 1)
endif
IMAGE_ROOT := build
NATIVE8088 := build/cpm3/i8086
ifeq ($(MULTI_SECTOR)$(CONSOLE_IRQ),00)
IMAGE_ROOT := build/compat
NATIVE8088 := build/cpm3/compat/i8086
else ifneq ($(MULTI_SECTOR)$(CONSOLE_IRQ),01)
IMAGE_ROOT := build/multi$(MULTI_SECTOR)-irq$(CONSOLE_IRQ)
NATIVE8088 := build/cpm3/multi$(MULTI_SECTOR)-irq$(CONSOLE_IRQ)/i8086
endif
BANKED ?= 0
RAM_KIB ?= 128
ifneq ($(RAM_KIB),128)
$(error Banked images now support 128 KiB through 1 MiB at runtime; omit RAM_KIB)
endif
ifneq ($(filter $(BANKED),0 1),$(BANKED))
$(error BANKED must be 0 or 1)
endif
IMAGE_BUILD := $(IMAGE_ROOT)/images$(if $(filter 1,$(BANKED)),/banked)
BANKED_FLAG := $(if $(filter 1,$(BANKED)),--banked)
.PHONY: all check prepare cpm3-tools-test cpm3-core clean
all: prepare
check:
	$(PYTHON) tools/prepare_cpm3.py --check
prepare: check
	$(PYTHON) tools/prepare_cpm3.py --prepare
cpm3-tools-test: prepare
	$(PYTHON) tools/prepare_cpm3.py --smoke "$(ZXCC)"
cpm3-core: prepare
	$(PYTHON) tools/prepare_cpm3.py --core
	$(MAKE) -C build/cpm3/core ZXCC="$(ZXCC)" CPM_TIMEOUT="$(CPM_TIMEOUT)" bdos3.spr bnkbdos3.spr resbdos3.spr cpmldr.rel ccp.com
	$(PYTHON) tools/prepare_cpm3.py --check-core
clean:
	rm -rf build/cpm3 build/images build/compat/images build/multi1-irq1/images build/multi1-irq0/images

LWASM ?= lwasm
LWASM_FLAGS := -DMULTI_SECTOR=$(MULTI_SECTOR)
LDR_BUILD := build/cpm3/loader
.PHONY: cpm3-loader cpm3-loader-2d
cpm3-loader: cpm3-core
	mkdir -p $(LDR_BUILD)
	$(PYTHON) -c 'from pathlib import Path; p=Path("cpm3/fm11/ldrbios.asm"); Path("$(LDR_BUILD)/ldrbios.asm").write_bytes(p.read_bytes().replace(b"\r\n",b"\n").replace(b"\n",b"\r\n"))'
	$(PYTHON) tools/prepare_cpm3_system.py --loader $(LDR_BUILD)
	cp build/cpm3/core/makedate.lib $(LDR_BUILD)/
	cp cpm3/dist/rmac.com $(LDR_BUILD)/
	cd $(LDR_BUILD) && timeout --foreground "$(CPM_TIMEOUT)s" "$(ZXCC)" rmac.com cpmldr > cpmldr.rel.log 2>&1
	cat $(LDR_BUILD)/cpmldr.rel.log
	$(PYTHON) tools/prepare_cpm3.py --check-asm-log $(LDR_BUILD)/cpmldr.rel.log
	cp cpm3/dist/rmac.com cpm3/dist/link.com $(LDR_BUILD)/
	cd $(LDR_BUILD) && timeout --foreground "$(CPM_TIMEOUT)s" "$(ZXCC)" rmac.com ldrbios > ldrbios.rel.log 2>&1
	cat $(LDR_BUILD)/ldrbios.rel.log
	$(PYTHON) tools/prepare_cpm3.py --check-asm-log $(LDR_BUILD)/ldrbios.rel.log
	cd $(LDR_BUILD) && timeout --foreground "$(CPM_TIMEOUT)s" "$(ZXCC)" link.com '+-cpmldr=cpmldr,ldrbios[oc]' > cpmldr.com.log 2>&1
	cat $(LDR_BUILD)/cpmldr.com.log
	test -s $(LDR_BUILD)/cpmldr.com
	$(LWASM) $(LWASM_FLAGS) --6809 --format=raw --define=CPM3_LOADER=1 -I include/6809 -I m6809 --list=$(LDR_BUILD)/ioserver.lst --symbols -o $(LDR_BUILD)/ioserver.bin m6809/ioserver.asm
	$(LWASM) $(LWASM_FLAGS) --6809 --format=raw -o $(LDR_BUILD)/ipl_2d.bin m6809/ipl_2d.asm
	$(LWASM) $(LWASM_FLAGS) --6809 --format=raw -I include/6809 -o $(LDR_BUILD)/ipl_2hd.bin m6809/ipl_2hd.asm
	$(LWASM) $(LWASM_FLAGS) --6809 --format=raw -I include/6809 -o $(LDR_BUILD)/ipl_hdd.bin m6809/ipl_hdd.asm
	$(PYTHON) -c 'from pathlib import Path; p=Path("$(LDR_BUILD)"); sizes=[(p/n,limit) for n,limit in (("ioserver.bin",0x1800),("ipl_2d.bin",512),("ipl_2hd.bin",512),("ipl_hdd.bin",512))]; print("\\n".join(f"{f}: {f.stat().st_size}/{limit} bytes" for f,limit in sizes)); assert all(0 < f.stat().st_size <= limit for f,limit in sizes), "native boot slot exceeded"'
cpm3-loader-2d: cpm3-loader
	$(PYTHON) tools/mk_cpm3_loader.py --ipl $(LDR_BUILD)/ipl_2d.bin --ioserver $(LDR_BUILD)/ioserver.bin --loader $(LDR_BUILD)/cpmldr.com --output $(IMAGE_BUILD)

MEDIA ?= 2d
SYS_BUILD := build/cpm3/$(if $(filter 2d,$(MEDIA)),system,system-$(MEDIA))$(if $(filter 1,$(BANKED)),-banked)
BIOS_NAME := $(if $(filter 1,$(BANKED)),bnkbios3,bios3)
.PHONY: cpm3-bios cpm3-system boot-2d
cpm3-bios: cpm3-loader
	$(PYTHON) tools/prepare_cpm3_system.py --media $(MEDIA) $(BANKED_FLAG)
	cd $(SYS_BUILD) && for src in bioskrnl scb fm11bios; do timeout --foreground "$(CPM_TIMEOUT)s" "$(ZXCC)" rmac.com $$src > $$src.rel.log 2>&1 || exit $$?; cat $$src.rel.log; $(PYTHON) ../../../tools/prepare_cpm3.py --check-asm-log $$src.rel.log || exit $$?; done
	rm -f $(SYS_BUILD)/$(BIOS_NAME).spr
	cd $(SYS_BUILD) && timeout --foreground "$(CPM_TIMEOUT)s" "$(ZXCC)" link.com '+-$(BIOS_NAME)=bioskrnl,scb,fm11bios[os]' > $(BIOS_NAME).spr.log 2>&1
	cat $(SYS_BUILD)/$(BIOS_NAME).spr.log
	test -s $(SYS_BUILD)/$(BIOS_NAME).spr
cpm3-system: cpm3-bios cpm3-commands
	rm -f $(SYS_BUILD)/cpm3.sys
	$(PYTHON) tools/run_gencpm.py --directory $(SYS_BUILD) --zxcc "$(ZXCC)" --timeout "$(CPM_TIMEOUT)" $(BANKED_FLAG)
	test -s $(SYS_BUILD)/cpm3.sys
boot-2d: cpm3-system
	$(PYTHON) tools/mk_cpm3_loader.py --runtime $(BANKED_FLAG) --media $(MEDIA) --ipl $(LDR_BUILD)/ipl_$(MEDIA).bin --ioserver $(LDR_BUILD)/ioserver.bin --loader $(LDR_BUILD)/cpmldr.com --system $(SYS_BUILD)/cpm3.sys --ccp $(SYS_BUILD)/ccp.com --commands cpm3/dist --extra-command build/cpm3/commands/MEM.COM --extra-command build/cpm3/commands/FORMAT.COM --output $(IMAGE_BUILD)

.PHONY: boot-2hd cpm3-loader-2hd
boot-2hd:
	$(MAKE) boot-2d MEDIA=2hd
cpm3-loader-2hd: cpm3-loader
	$(PYTHON) tools/mk_cpm3_loader.py --media 2hd --ipl $(LDR_BUILD)/ipl_2hd.bin --ioserver $(LDR_BUILD)/ioserver.bin --loader $(LDR_BUILD)/cpmldr.com --output $(IMAGE_BUILD)

# The Z80 system is identical for both native processors. Only the
# reserved-track IPL and native server differ.
NASM ?= nasm
NASM_FLAGS := -DMULTI_SECTOR=$(MULTI_SECTOR) -DCONSOLE_IRQ=$(CONSOLE_IRQ)
.PHONY: cpm3-native8088 boot8088-2d boot8088-2hd cpm3-loader8088-2d cpm3-loader8088-2hd
cpm3-native8088:
	mkdir -p $(NATIVE8088)
	$(NASM) $(NASM_FLAGS) -DCPM3_LOADER=1 -f bin -l $(NATIVE8088)/ioserver.lst -o $(NATIVE8088)/ioserver.bin i8086/ioserver.asm
	$(NASM) $(NASM_FLAGS) -f bin -o $(NATIVE8088)/ipl_2d.bin i8086/ipl_2d.asm
	$(NASM) $(NASM_FLAGS) -f bin -o $(NATIVE8088)/ipl_2hd.bin i8086/ipl_2hd.asm
	$(NASM) $(NASM_FLAGS) -f bin -o $(NATIVE8088)/ipl_hdd.bin i8086/ipl_hdd.asm
boot8088-2d: cpm3-system cpm3-native8088
	$(PYTHON) tools/mk_cpm3_loader.py --cpu 8088 --runtime $(BANKED_FLAG) --media $(MEDIA) --ipl $(NATIVE8088)/ipl_$(MEDIA).bin --ioserver $(NATIVE8088)/ioserver.bin --loader $(LDR_BUILD)/cpmldr.com --system $(SYS_BUILD)/cpm3.sys --ccp $(SYS_BUILD)/ccp.com --commands cpm3/dist --extra-command build/cpm3/commands/MEM.COM --extra-command build/cpm3/commands/FORMAT.COM --output $(IMAGE_BUILD)
boot8088-2hd:
	$(MAKE) boot8088-2d MEDIA=2hd
cpm3-loader8088-2d: cpm3-loader cpm3-native8088
	$(PYTHON) tools/mk_cpm3_loader.py --cpu 8088 --media $(MEDIA) --ipl $(NATIVE8088)/ipl_$(MEDIA).bin --ioserver $(NATIVE8088)/ioserver.bin --loader $(LDR_BUILD)/cpmldr.com --output $(IMAGE_BUILD)
cpm3-loader8088-2hd:
	$(MAKE) cpm3-loader8088-2d MEDIA=2hd

HDD_MODEL ?= m2233b
.PHONY: boot-hdd boot8088-hdd
boot-hdd:
	$(MAKE) cpm3-system MEDIA=hdd
	$(PYTHON) tools/mk_cpm3_loader.py --runtime $(BANKED_FLAG) --media hdd --model $(HDD_MODEL) --ipl $(LDR_BUILD)/ipl_hdd.bin --ioserver $(LDR_BUILD)/ioserver.bin --loader $(LDR_BUILD)/cpmldr.com --system build/cpm3/system-hdd$(if $(filter 1,$(BANKED)),-banked)/cpm3.sys --ccp build/cpm3/system-hdd$(if $(filter 1,$(BANKED)),-banked)/ccp.com --commands cpm3/dist --extra-command build/cpm3/commands/MEM.COM --extra-command build/cpm3/commands/FORMAT.COM --output $(IMAGE_BUILD)
boot8088-hdd:
	$(MAKE) cpm3-system cpm3-native8088 MEDIA=hdd
	$(PYTHON) tools/mk_cpm3_loader.py --cpu 8088 --runtime $(BANKED_FLAG) --media hdd --model $(HDD_MODEL) --ipl $(NATIVE8088)/ipl_hdd.bin --ioserver $(NATIVE8088)/ioserver.bin --loader $(LDR_BUILD)/cpmldr.com --system build/cpm3/system-hdd$(if $(filter 1,$(BANKED)),-banked)/cpm3.sys --ccp build/cpm3/system-hdd$(if $(filter 1,$(BANKED)),-banked)/ccp.com --commands cpm3/dist --extra-command build/cpm3/commands/MEM.COM --extra-command build/cpm3/commands/FORMAT.COM --output $(IMAGE_BUILD)

# Standalone read-only native bank/DMA diagnostic (Ubuntu: z80asm).
Z80ASM ?= z80asm
ASM8080 ?= asm8080
.PHONY: cpm3-commands
cpm3-commands: cpm3-loader cpm3-native8088
	mkdir -p build/cpm3/commands
	$(Z80ASM) -o build/cpm3/commands/MEM.COM command/mem.asm
	$(PYTHON) tools/mk_format_ipls.py build/cpm3/commands/ipls.asm $(LDR_BUILD)/ipl_2d.bin $(LDR_BUILD)/ipl_2hd.bin $(LDR_BUILD)/ipl_hdd.bin $(NATIVE8088)/ipl_2d.bin $(NATIVE8088)/ipl_2hd.bin $(NATIVE8088)/ipl_hdd.bin
	cat command/FORMAT.ASM build/cpm3/commands/ipls.asm > build/cpm3/commands/format.asm
	$(ASM8080) build/cpm3/commands/format.asm -obuild/cpm3/commands/format
	cp build/cpm3/commands/format.bin build/cpm3/commands/FORMAT.COM
	$(PYTHON) tests/check_format.py build/cpm3/commands/FORMAT.COM $(LDR_BUILD)/ipl_2d.bin $(LDR_BUILD)/ipl_2hd.bin $(LDR_BUILD)/ipl_hdd.bin $(NATIVE8088)/ipl_2d.bin $(NATIVE8088)/ipl_2hd.bin $(NATIVE8088)/ipl_hdd.bin
.PHONY: banktest
banktest:
	mkdir -p build/cpm3/tests
	$(Z80ASM) -o build/cpm3/tests/BANKTEST.COM tests/banktest.asm
	$(Z80ASM) -o build/cpm3/tests/MOVETEST.COM tests/movetest.asm
	$(Z80ASM) -o build/cpm3/tests/BANKWRITE.COM tests/bankwrite.asm

# Host regressions do not require ROMs, ZXCC or native assemblers.
.PHONY: test release-builds
test: check
	$(PYTHON) tests/test_cpm3_text.py
	$(PYTHON) tests/test_ram_requirement.py
	$(PYTHON) tests/test_raw2d88.py
	$(PYTHON) tests/test_runtime_layout.py
	$(PYTHON) tests/test_boot_drive.py
	$(PYTHON) tests/test_native_compat.py
	$(PYTHON) tests/test_nonbanked_probe.py

# Sequential builds share staging directories. Existing HDD images are
# deliberately protected; move them aside before running this target.
release-builds: test
	@set -e; for bank in 0 1; do \
	  for target in boot-2d boot-2hd boot-hdd boot8088-2d boot8088-2hd boot8088-hdd; do \
	    $(MAKE) $$target BANKED=$bank MULTI_SECTOR=$(MULTI_SECTOR) CONSOLE_IRQ=$(CONSOLE_IRQ); \
	  done; \
	done

.PHONY: test-native-compat
test-native-compat: cpm3-loader cpm3-native8088
	$(PYTHON) tests/test_native_compat.py $(LDR_BUILD) $(NATIVE8088) $(MULTI_SECTOR) $(CONSOLE_IRQ)
