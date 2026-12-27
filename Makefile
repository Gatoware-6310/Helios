ASM = nasm
QEMU = qemu-system-x86_64

SRC = src
BUILD = build

STAGE2_SECTORS = 4
STAGE2_SIZE = $(shell expr $(STAGE2_SECTORS) \* 512)

.PHONY: all run clean

all: $(BUILD)/helios.img

$(BUILD):
	mkdir -p $(BUILD)

$(BUILD)/stage2.bin: $(SRC)/STAGE_2.asm $(SRC)/STAGE_3.asm $(SRC)/STAGE_4.asm $(SRC)/EFLAGS.asm | $(BUILD)

$(BUILD)/stage2.bin: $(SRC)/STAGE_2.asm $(SRC)/STAGE_3.asm | $(BUILD)
	$(ASM) -f bin -I $(SRC)/ $< -o $@
	@test $$(stat -c%s $@) -le $(STAGE2_SIZE) || \
		{ echo "Error: Stage 2 exceeds $(STAGE2_SIZE) bytes"; rm -f $@; exit 1; }
	truncate -s $(STAGE2_SIZE) $@

$(BUILD)/helios.img: $(BUILD)/stage1.bin $(BUILD)/stage2.bin
	cat $^ > $@

run: all
	$(QEMU) -drive format=raw,file=$(BUILD)/helios.img -display gtk

clean:
	rm -rf $(BUILD)


# Website demo uses the same unmodified boot image as the normal build.
DEMO_DIR ?= dist
.PHONY: demo
demo: $(BUILD)/helios.img
	mkdir -p $(DEMO_DIR)
	cp $< $(DEMO_DIR)/
