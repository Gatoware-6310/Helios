ASM = nasm
QEMU = qemu-system-i386

SRC = src
BUILD = build

STAGE2_SECTORS = 4
STAGE2_SIZE = $(shell expr $(STAGE2_SECTORS) \* 512)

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


# Browser demo images (normal, unsupported extensions, read failure).
DEMO_DIR ?= dist
.PHONY: demo
demo: $(BUILD)/helios.img $(BUILD)/helios-no-edd.img $(BUILD)/helios-read-error.img
	mkdir -p $(DEMO_DIR)
	cp $^ $(DEMO_DIR)/

$(BUILD)/stage1-no-edd.bin: $(SRC)/STAGE_1.asm | $(BUILD)
	$(ASM) -DDEMO_NO_EXTENDED_DISK=1 -f bin $< -o $@

$(BUILD)/stage1-read-error.bin: $(SRC)/STAGE_1.asm | $(BUILD)
	$(ASM) -DDEMO_DISK_READ_ERROR=1 -f bin $< -o $@

$(BUILD)/helios-no-edd.img: $(BUILD)/stage1-no-edd.bin $(BUILD)/stage2.bin
	cat $^ > $@

$(BUILD)/helios-read-error.img: $(BUILD)/stage1-read-error.bin $(BUILD)/stage2.bin
	cat $^ > $@
