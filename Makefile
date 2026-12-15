ASM = nasm
QEMU = qemu-system-i386

SRC = src
BUILD = build

.PHONY: all run clean

all: $(BUILD)/helios.img

$(BUILD):
	mkdir -p $(BUILD)

$(BUILD)/stage1.bin: $(SRC)/STAGE_1.asm | $(BUILD)
	$(ASM) -f bin $< -o $@

$(BUILD)/helios.img: $(BUILD)/stage1.bin
	cp $< $@

run: all
	$(QEMU) -drive format=raw,file=$(BUILD)/helios.img -display gtk
clean:
	rm -rf $(BUILD)
