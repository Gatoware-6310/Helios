ASM = nasm
QEMU = qemu-system-x86_64

SRC = src
BUILD = build

STAGE2_SECTORS = 18
STAGE2_SIZE = $(shell expr $(STAGE2_SECTORS) \* 512)

LOGO_SECTORS = 143
LOGO_SIZE = $(shell expr $(LOGO_SECTORS) \* 512)

.PHONY: all run clean

all: $(BUILD)/helios.img

$(BUILD):
	mkdir -p $(BUILD)

$(BUILD)/stage1.bin: $(SRC)/STAGE_1.asm | $(BUILD)
	$(ASM) -f bin -I $(SRC)/ $< -o $@

$(BUILD)/stage2.bin: $(SRC)/STAGE_2.asm $(wildcard $(SRC)/*.asm) | $(BUILD)
	$(ASM) -f bin -I $(SRC)/ $< -o $@
	@test $$(stat -c%s $@) -le $(STAGE2_SIZE) || \
		{ echo "Error: Stage 2 exceeds $(STAGE2_SIZE) bytes"; rm -f $@; exit 1; }
	truncate -s $(STAGE2_SIZE) $@

$(BUILD)/helios_boot.bin: $(SRC)/assets/helios_boot.bin | $(BUILD)
	cp $< $@
	@test $$(stat -c%s $@) -le $(LOGO_SIZE) || \
		{ echo "Error: Logo exceeds $(LOGO_SIZE) bytes"; rm -f $@; exit 1; }
	truncate -s $(LOGO_SIZE) $@

$(BUILD)/placeholder_metadata.bin: $(SRC)/PLACEHOLDER_METADATA.asm $(BUILD)/kernel.bin $(BUILD)/initramfs.bin | $(BUILD)
	$(ASM) -f bin -I $(SRC)/ -DKERNEL_SECTORS=$$(($$(stat -c%s $(BUILD)/kernel.bin) / 512)) -DINITRAMFS_SECTORS=$$(($$(stat -c%s $(BUILD)/initramfs.bin) / 512)) $< -o $@
	@test $$(stat -c%s $@) -le 512 || \
		{ echo "Error: Kernel metadata exceeds 512 bytes"; rm -f $@; exit 1; }
	truncate -s 512 $@

$(BUILD)/kernel.bin: $(SRC)/linux_binaries/bzImage | $(BUILD)
	cp $< $@
	truncate -s $$((($$(stat -c%s $@) + 511) / 512 * 512)) $@

$(BUILD)/initramfs.bin: $(SRC)/linux_binaries/initramfs.cpio | $(BUILD)
	cp $< $@
	truncate -s $$((($$(stat -c%s $@) + 511) / 512 * 512)) $@

$(BUILD)/helios.img: $(BUILD)/stage1.bin $(BUILD)/stage2.bin $(BUILD)/helios_boot.bin $(BUILD)/placeholder_metadata.bin $(BUILD)/kernel.bin $(BUILD)/initramfs.bin
	cat $^ > $@

# Dummy disks for testing bootloader detection
$(BUILD)/dummy_bootable.img: | $(BUILD)
	truncate -s 1M $@
	printf '\353\376' | dd of=$@ bs=1 seek=0 conv=notrunc status=none
	printf '\125\252' | dd of=$@ bs=1 seek=510 conv=notrunc status=none

$(BUILD)/dummy_nonbootable.img: | $(BUILD)
	truncate -s 1M $@

$(BUILD)/dummy_bootable2.img: $(BUILD)/dummy_bootable.img
	cp $< $@

run: all $(BUILD)/dummy_bootable.img $(BUILD)/dummy_nonbootable.img $(BUILD)/dummy_bootable2.img
	$(QEMU) \
		-drive format=raw,file=$(BUILD)/helios.img,index=0 \
		-drive format=raw,file=$(BUILD)/dummy_bootable.img,index=1 \
		-drive format=raw,file=$(BUILD)/dummy_nonbootable.img,index=2 \
		-drive format=raw,file=$(BUILD)/dummy_bootable2.img,index=3 \
		-boot order=c \
		-display gtk

clean:
	rm -rf $(BUILD)


# Keep the normal boot image unchanged; the A20 failure image is only for the demo.
DEMO_DIR ?= dist
.PHONY: demo

$(BUILD)/stage2-a20-failure.bin: $(SRC)/STAGE_2.asm $(wildcard $(SRC)/*.asm) | $(BUILD)
	$(ASM) -DHELIOS_DEMO_A20_FAILURE=1 -f bin -I $(SRC)/ $< -o $@
	@test $$(stat -c%s $@) -le $(STAGE2_SIZE) || \
		{ echo "Error: Stage 2 exceeds $(STAGE2_SIZE) bytes"; rm -f $@; exit 1; }
	truncate -s $(STAGE2_SIZE) $@

$(BUILD)/helios-a20-failure.img: $(BUILD)/stage1.bin $(BUILD)/stage2-a20-failure.bin $(BUILD)/helios_boot.bin $(BUILD)/placeholder_metadata.bin $(BUILD)/kernel.bin $(BUILD)/initramfs.bin
	cat $^ > $@

demo: $(BUILD)/helios.img $(BUILD)/helios-a20-failure.img
	mkdir -p $(DEMO_DIR)
	cp $^ $(DEMO_DIR)/