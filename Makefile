PYTHON ?= python3
ZXCC ?= zxcc
CPM_TIMEOUT ?= 120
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
	rm -rf build/cpm3
