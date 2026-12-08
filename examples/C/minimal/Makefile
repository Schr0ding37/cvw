TARGET = test

CC = riscv64-unknown-elf-gcc
OBJDUMP = riscv64-unknown-elf-objdump
READELF = riscv64-unknown-elf-readelf

CFLAGS = \
    -march=rv64imc \
    -mabi=lp64 \
    -mcmodel=medany \
    -msmall-data-limit=0 \
    -O1 \
    -ffreestanding \
    -fno-builtin \
    -fno-stack-protector \
    -fno-pic \
    -fno-pie

LDFLAGS = \
    -nostdlib \
    -nostartfiles \
    -static \
    -Wl,--build-id=none \
    -Wl,-T,minimal.ld

$(TARGET).elf: test.c crt_minimal.S minimal.ld
	$(CC) $(CFLAGS) $(LDFLAGS) \
	    -o $@ crt_minimal.S test.c

$(TARGET).objdump: $(TARGET).elf
	$(OBJDUMP) -d -S $< > $@

$(TARGET).memfile: $(TARGET).elf
	elf2hex $< $@

clean:
	rm -f $(TARGET).elf $(TARGET).objdump $(TARGET).memfile

.PHONY: clean
