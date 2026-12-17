ASM = nasm
QEMU = qemu-system-i386

SRC = src
BUILD = build

STAGE2_SECTORS = 4
STAGE2_SIZE = $(shell expr $(STAGE2_SECTORS) \* 512)
PATCH = python3 -c "import sys; p=sys.argv[1]; o=bytes.fromhex(sys.argv[2]); n=bytes.fromhex(sys.argv[3]); d=open(p,'rb').read(); assert d.count(o)==1; open(p,'wb').write(d.replace(o,n,1))"

.PHONY: all run clean

all: $(BUILD)/helios.img

$(BUILD):
	mkdir -p $(BUILD)

$(BUILD)/stage1.bin: $(SRC)/STAGE_1.asm | $(BUILD)
	$(ASM) -f bin $< -o $@

$(BUILD)/stage2.bin: $(SRC)/STAGE_2.asm | $(BUILD)
	$(ASM) -f bin $< -o $@
	@test $$(stat -c%s $@) -le $(STAGE2_SIZE) || \
		{ echo "Error: Stage 2 exceeds $(STAGE2_SIZE) bytes"; rm -f $@; exit 1; }
	truncate -s $(STAGE2_SIZE) $@

$(BUILD)/helios.img: $(BUILD)/stage1.bin $(BUILD)/stage2.bin
	cat $^ > $@

run: all
	$(QEMU) -drive format=raw,file=$(BUILD)/helios.img -display gtk

clean:
	rm -rf $(BUILD)


# Browser demo images (normal, unsupported extensions, read failure, bad SMAP).
# Demo faults are patched into copies of compiled stages, not the source.
DEMO_DIR ?= dist
.PHONY: demo
demo: $(BUILD)/helios.img $(BUILD)/helios-no-edd.img $(BUILD)/helios-read-error.img $(BUILD)/helios-smap-error.img $(BUILD)/helios-e820-error.img
	mkdir -p $(DEMO_DIR)
	cp $^ $(DEMO_DIR)/

$(BUILD)/stage1-no-edd.bin: $(BUILD)/stage1.bin
	cp $< $@
	$(PATCH) $@ B441BBAA55CD13 B401BBAA55F990

$(BUILD)/stage1-read-error.bin: $(BUILD)/stage1.bin
	cp $< $@
	$(PATCH) $@ B4428A16A17C8D36247DCD13 B4208A16A17C8D36247DF990

$(BUILD)/helios-no-edd.img: $(BUILD)/stage1-no-edd.bin $(BUILD)/stage2.bin
	cat $^ > $@

$(BUILD)/helios-read-error.img: $(BUILD)/stage1-read-error.bin $(BUILD)/stage2.bin
	cat $^ > $@

$(BUILD)/stage2-smap-error.bin: $(BUILD)/stage2.bin
	cp $< $@
	$(PATCH) $@ 663D50414D53 663D00000000

$(BUILD)/helios-smap-error.img: $(BUILD)/stage1.bin $(BUILD)/stage2-smap-error.bin
	cat $^ > $@

$(BUILD)/stage2-e820-error.bin: $(BUILD)/stage2.bin
	cp $< $@
	$(PATCH) $@ CD157212663D50414D53 CD15EB12663D50414D53

$(BUILD)/helios-e820-error.img: $(BUILD)/stage1.bin $(BUILD)/stage2-e820-error.bin
	cat $^ > $@
