TARGET = mulw_test

CC = riscv64-unknown-elf-gcc
OBJDUMP = riscv64-unknown-elf-objdump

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

$(TARGET).elf: mulw_test.cc mulw_test.h \
               crt_minimal.S \
               minimal.ld
	$(CC) $(CFLAGS) $(LDFLAGS) \
	    -o $@ crt_minimal.S mulw_test.cc

$(TARGET).objdump: $(TARGET).elf
	$(OBJDUMP) -d -S $< > $@

clean:
	rm -f $(TARGET).elf $(TARGET).objdump

.PHONY: clean
