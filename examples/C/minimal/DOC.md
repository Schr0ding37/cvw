# CV-Wally Bare-metal Build Flow Investigation

## 1. Investigation Goal

本次調查的目的，是在 CV-Wally RV64IMC configuration 下，建立一個可以由 Verilator testbench 載入並執行的 bare-metal ELF。

一開始並沒有直接撰寫 startup code 或 linker script，而是先從 CV-Wally repository 中調查：

1. Processor 的 reset vector 和 memory configuration。
2. CV-Wally 原本的 startup code 是否能使用。
3. 原本的 linker script 如何配置程式。
4. `wsim` 如何接收 ELF。
5. Testbench 如何將 ELF 轉成 memory initialization file。
6. IROM 和 DTIM 如何載入 memory initialization file。
7. Testbench 如何判斷程式成功或失敗。

最後才根據這些資訊設計獨立的 minimal bare-metal environment。

Repository:

```text
~/Desktop/EEproject/workspace/cvw
```

Target configuration:

```text
RV64IMC
Bare-metal
No operating system
No UART
No Zicsr
```

---

# 2. Step 1：確認 CV-Wally 的 Processor Configuration

## 2.1 檢查 config/rv64imc/config.vh

首先確認 CV-Wally 的 RV64IMC configuration：

```bash
cd ~/Desktop/EEproject/workspace/cvw

sed -n '1,180p' config/rv64imc/config.vh
```

也可以直接搜尋重要設定：

```bash
grep -nE \
'XLEN|RESET_VECTOR|IROM_SUPPORTED|IROM_BASE|IROM_RANGE|DTIM_SUPPORTED|DTIM_BASE|DTIM_RANGE|ZICSR_SUPPORTED|UART_SUPPORTED|F_SUPPORTED|D_SUPPORTED|V_SUPPORTED|ZCA_SUPPORTED' \
config/rv64imc/config.vh
```

實際確認的設定：

| Parameter | Value |
|---|---|
| XLEN | 64 |
| ISA | RV64IMC |
| ZCA_SUPPORTED | 1 |
| RESET_VECTOR | `0x80000000` |
| IROM_SUPPORTED | 1 |
| IROM_BASE | `0x80000000` |
| IROM_RANGE | `0x007FFFFF` |
| DTIM_SUPPORTED | 1 |
| DTIM_BASE | `0x80000000` |
| DTIM_RANGE | `0x007FFFFF` |
| ZICSR_SUPPORTED | 0 |
| UART | Disabled |
| F/D/V | Disabled |

## 2.2 推導 Memory Address Range

IROM：

```text
Base  = 0x80000000
Range = 0x007FFFFF
```

DTIM：

```text
Base  = 0x80000000
Range = 0x007FFFFF
```

Memory range 的計算：

```text
Memory size = RANGE + 1
            = 0x00800000
            = 8 MiB
```

因此：

```text
IROM: 0x80000000 ~ 0x807FFFFF
DTIM: 0x80000000 ~ 0x807FFFFF
```

兩者是不同的 memory instance，但 address range 相同。

### 推導結果

1. ELF entry point 必須符合 processor reset vector。
2. 程式的 load address 必須配置在 IROM 可存取的範圍。
3. Data、BSS、stack 必須配置在 DTIM 可存取的範圍。
4. 目前 IROM 與 DTIM 都只有 8 MiB，必須注意 code、data、tensor arena 和 stack 的總記憶體使用量。

注意：IROM 和 DTIM 的 address range 相同，不代表它們是同一個 memory。它們是不同的硬體 memory instance，分別供 instruction fetch 和 data access 使用。

---

# 3. Step 2：調查 CV-Wally 原有 Startup Code

## 3.1 找到原本的 crt.S

檢查：

```bash
nl -ba examples/C/common/crt.S | sed -n '1,240p'
```

搜尋 CSR 和 startup 相關指令：

```bash
grep -nE \
'csrr|csrw|csrs|csrc|mstatus|mtvec|mhartid|gp|sp|main' \
examples/C/common/crt.S
```

原本 startup code 包含：

- `mstatus` 初始化。
- `mtvec` 初始化。
- `mhartid` 讀取。
- Stack pointer 初始化。
- Global pointer 相關設定。
- 呼叫 `main()`。

## 3.2 為什麼不能直接使用原本的 crt.S？

目前 RV64IMC configuration：

```text
ZICSR_SUPPORTED = 0
```

因此不能假設原本 startup code 使用的 CSR instructions 在目前 configuration 下可用。

例如：

```asm
csrs mstatus, ...
csrw mtvec, ...
csrr mhartid
```

這些指令都依賴 Zicsr。

### 推導結果

不直接沿用原本的 `crt.S`。

改為自行建立一份 minimal startup code，只保留：

1. 設定 stack pointer。
2. 清除 BSS。
3. 呼叫 main。
4. main 返回後進入無限迴圈。

不需要初始化目前沒有使用的 CSR、interrupt、TLS 或 UART。

---

# 4. Step 3：調查原有 Syscall Implementation

檢查：

```bash
nl -ba examples/C/common/syscalls.c | sed -n '1,260p'
```

搜尋：

```bash
grep -nE \
'UART|tohost|ecall|write|read|exit|sbrk|mstatus|mhartid|tls' \
examples/C/common/syscalls.c
```

原有 syscall implementation 依賴多種執行環境功能，例如：

- UART 輸出。
- CSR。
- `tohost`。
- Heap / `_sbrk`。
- TLS。
- 部分系統呼叫支援。

但目前 configuration 並沒有啟用 UART，也沒有 Linux OS。

因此不應直接假設原本的 syscall implementation 可以在這個 minimal bare-metal environment 使用。

### 推導結果

第一版 minimal test 不需要完整 syscall implementation。

只使用：

- C global variables。
- Stack。
- BSS。
- `tohost`。
- 無限迴圈。

這樣可以先排除 UART、CSR 和 OS syscall 的依賴。

---

# 5. Step 4：調查原有 Linker Script

檢查：

```bash
nl -ba examples/C/common/test.ld | sed -n '1,240p'
```

搜尋：

```bash
grep -nE \
'OUTPUT_ARCH|ENTRY|SECTIONS|0x80000000|text|rodata|data|bss|stack|tohost' \
examples/C/common/test.ld
```

原本 linker script 的重要概念：

- 指定 RISC-V architecture。
- 指定 ELF entry symbol。
- 配置 `.text`。
- 配置 `.rodata`。
- 配置 `.data`。
- 配置 `.bss`。
- 使用固定的 memory address。

但原有 linker script 是搭配原本的 example runtime 使用，不能直接假設所有 section、stack 和 startup 假設都適合目前的 minimal program。

## 5.1 Linker Script 必須處理的問題

### Entry Point

CPU reset vector：

```text
0x80000000
```

因此 linker script 應該：

```ld
ENTRY(_start)
```

並且將 `_start` 放在：

```text
0x80000000
```

### Code

至少需要：

```ld
.text
.rodata
```

`.text` 保存程式指令。

`.rodata` 保存唯讀資料。

### Initialized Data

需要處理：

```ld
.data
.sdata
```

這些 section 需要有初始內容。

### BSS

需要處理：

```ld
.bss
.sbss
COMMON
```

BSS 是未初始化的 global/static data。

它在執行時需要佔用 memory，但不需要在 ELF 檔案中保存初始資料。

因此可以使用：

```ld
.bss (NOLOAD)
```

並且在 startup code 中清零。

### Stack

Stack 往低位址成長。

DTIM range end-exclusive：

```text
0x80800000
```

因此 minimal test 使用：

```ld
__stack_top = 0x80800000;
```

Startup code：

```asm
la sp, __stack_top
```

函式呼叫時，stack pointer 會往低位址移動。

---

# 6. Step 5：調查 wsim 如何載入 ELF

檢查：

```bash
nl -ba bin/wsim | sed -n '1,280p'
```

搜尋相關操作：

```bash
grep -nE \
'TEST|elf|testlist|testlists|simulator|TEST=' \
bin/wsim
```

調查結果：

`wsim` 不只是直接執行 ELF。

它會：

1. 接收 configuration。
2. 接收 ELF path。
3. 選擇 simulator。
4. 將 ELF path 加入對應 simulator 的 test list。
5. 啟動 Verilator testbench。
6. 傳入 `+TEST=...` 等參數。

因此，使用 `wsim` 時，ELF path 必須符合它的 test list 處理方式。

實際測試時：

在：

```text
examples/C/minimal
```

目錄執行：

```bash
wsim rv64imc test.elf --sim verilator
```

成功。

但執行：

```bash
wsim rv64imc examples/C/minimal/test.elf --sim verilator
```

出現：

```text
Test not found: examples/C/minimal/test.elf
```

### 推導結果

在 minimal test 目錄內執行時，使用：

```bash
wsim rv64imc test.elf --sim verilator
```

---

# 7. Step 6：調查 Testbench 如何將 ELF 轉換成 MEMFILE

這是決定 ELF 如何載入 IROM / DTIM 的關鍵。

## 7.1 檢查 testbench/Makefile

```bash
nl -ba testbench/Makefile | sed -n '1,180p'
```

找到：

```make
%.memfile: %
    elf2hex $< $@.tmp && mv $@.tmp $@
```

這表示：

```text
ELF
 ↓
elf2hex
 ↓
MEMFILE
```

Testbench 並不是直接把 ELF binary 當成 memory contents。

它會先呼叫 `elf2hex`，產生 `$readmemh` 可以讀取的 hex file。

## 7.2 找到 elf2hex script

先確認 PATH：

```bash
which elf2hex
```

查看 script：

```bash
nl -ba bin/elf2hex | sed -n '1,260p'
```

如果 `which elf2hex` 指向 CV-Wally repository：

```text
~/Desktop/EEproject/workspace/cvw/bin/elf2hex
```

就檢查這份 script。

也可以檢查：

```bash
file bin/elf2hex
```

## 7.3 elf2hex 的轉換流程

Script 的核心流程：

```python
objcopy(elf, "-O", "binary", output_bin)
```

先使用：

```text
riscv64-unknown-elf-objcopy -O binary
```

將 ELF 轉換成 raw binary。

接著依照 ELF class 決定每一行的 byte width：

```python
byte_width = bit_width // 8
```

ELF64：

```text
byte_width = 64 / 8 = 8 bytes
```

最後：

```python
for row in zip_longest(*args, fillvalue=0):
    out.write("".join(f"{b:02x}" for b in reversed(row)) + "\n")
```

這段程式會：

1. 每次處理 8 bytes。
2. 將每一組 byte 反轉順序。
3. 轉成 hexadecimal。
4. 每組輸出一行。
5. 不足 8 bytes 時使用 0 補齊。

例如：

原始 byte sequence：

```text
01 02 03 04 05 06 07 08
```

轉換後：

```text
0807060504030201
```

這符合 little-endian 64-bit word 的表示方式。

## 7.4 ELF 轉 raw binary 時的 Address 問題

這一步特別重要。

`objcopy -O binary` 產生的 raw binary：

- 不包含 ELF header。
- 不包含 ELF program header。
- 不包含 symbol table。
- 不包含原始 load address metadata。

因此，memory initialization 時必須依賴 testbench 的 memory loading 規則，以及 linker 配置的 load address。

另外，`objcopy -O binary` 會根據 loadable sections 的 load memory address 產生 binary image。

因此，不能只看 `.text` 的 VMA 就假設所有資料都會被正確載入。

必須透過以下命令確認實際 ELF：

```bash
riscv64-unknown-elf-readelf -l test.elf
```

```bash
riscv64-unknown-elf-objdump -h test.elf
```

尤其注意：

- VMA：Virtual Memory Address。
- LMA：Load Memory Address。
- FileSiz：ELF 中保存的 segment 大小。
- MemSiz：執行時需要的 segment 大小。

---

# 8. Step 7：調查 Testbench 如何載入 IROM / DTIM

檢查：

```bash
nl -ba testbench/testbench.sv | sed -n '300,530p'
```

搜尋關鍵字：

```bash
grep -nE \
'memfile|readmemh|IROM|DTIM|findSymbols|tohost|objdump' \
testbench/testbench.sv
```

## 8.1 Testbench 產生 MEMFILE

Testbench 會呼叫：

```make
%.memfile: %
    elf2hex $< $@.tmp && mv $@.tmp $@
```

產生 memory initialization file。

## 8.2 IROM Loading

Testbench 在 IROM supported 的情況下，會將 memfile 載入 IROM。

目前 configuration：

```text
IROM_SUPPORTED = 1
```

而且：

```text
IROM_BASE = 0x80000000
```

當 ZCA enabled 時，testbench 會將 64-bit words 拆成 32-bit，分別載入 interleaved instruction memory banks。

因此，不能只從 `elf2hex` 輸出的 64-bit word format 推論 IROM 的實際 bank layout；還必須看 testbench 的 loading implementation。

## 8.3 DTIM Loading

Testbench 也會在 DTIM supported 的情況下，載入同一份 memfile 至 DTIM RAM。

目前 configuration：

```text
DTIM_SUPPORTED = 1
DTIM_BASE = 0x80000000
```

因此：

```text
Same MEMFILE
    |
    +----> IROM
    |
    +----> DTIM
```

同一份 memory image 同時載入 IROM 和 DTIM。

這讓程式可以：

- 從 IROM 取指令。
- 透過 DTIM 進行 data load/store。

注意：這是 testbench 的 initialization 行為，不代表 IROM 和 DTIM 在硬體上是同一個 memory。

## 8.4 對 Linker Script 的影響

因為同一份 memfile 會載入兩個 memory instance，所以目前 minimal test 可以將 code 和 data 放在相同的 address range：

```text
0x80000000 ~ 0x807FFFFF
```

但仍需確保：

- ELF 的 load image 正確。
- `.bss` 的 runtime memory 有足夠空間。
- Stack 不與其他 runtime data 重疊。
- 後續大型 workload 不會超出 8 MiB。

---

# 9. Step 8：調查 Testbench 如何判斷 SUCCESS

檢查：

```bash
nl -ba testbench/testbench.sv | sed -n '360,520p'
```

搜尋：

```bash
grep -nE \
'tohost|findSymbols|SUCCESS|succeeded|failed' \
testbench/testbench.sv
```

調查結果：

Testbench 會透過 objdump 產生的 symbol information 找到 `tohost` symbol。

並且觀察 `tohost` 對應的 memory value：

| tohost value | Testbench interpretation |
|---|---|
| 0 | Halt without reporting success |
| 1 | Success |
| Other nonzero | Failure |

因此 minimal test 需要提供一個 global `tohost` symbol。

## 9.1 為什麼要使用 section attribute？

C code：

```c
volatile uint64_t tohost
    __attribute__((section(".tohost"), aligned(8))) = 0;
```

目的：

1. 保留 global symbol 名稱 `tohost`。
2. 將變數放進 `.tohost` section。
3. 保證 8-byte alignment。
4. 讓 linker script 可以明確配置它的位置。

Linker script：

```ld
.tohost : ALIGN(8)
{
    KEEP(*(.tohost))
}
```

`KEEP()` 避免 linker garbage collection 移除這個 section。

---

# 10. Step 9：根據調查結果建立 minimal Startup Code

檔案：

```text
examples/C/minimal/crt_minimal.S
```

```asm
.section .text.init, "ax", @progbits

.globl _start
.type _start, @function

_start:
    # Initialize stack pointer
    la sp, __stack_top

    # Clear BSS section
    la t0, __bss_start
    la t1, __bss_end

1:
    bgeu t0, t1, 2f
    sd zero, 0(t0)
    addi t0, t0, 8
    j 1b

2:
    # Call main()
    call main

3:
    j 3b

.size _start, .-_start
```

## 10.1 Startup Code 的設計理由

### Stack Initialization

```asm
la sp, __stack_top
```

Stack top 由 linker script 定義。

### BSS Initialization

```asm
la t0, __bss_start
la t1, __bss_end
```

取得 BSS 範圍。

```asm
sd zero, 0(t0)
addi t0, t0, 8
```

每次清除 8 bytes。

因此 linker script 必須確保：

```text
__bss_start % 8 == 0
__bss_end % 8 == 0
```

### Call main

```asm
call main
```

將控制權交給 C program。

### Main Return

```asm
j 3b
```

目前 minimal startup 不依賴 OS exit syscall。

---

# 11. Step 10：根據 Memory Configuration 建立 Linker Script

檔案：

```text
examples/C/minimal/minimal.ld
```

```ld
OUTPUT_ARCH("riscv")
ENTRY(_start)

SECTIONS
{
    . = 0x80000000;

    .text :
    {
        KEEP(*(.text.init))
        *(.text)
        *(.text.*)
    }

    .rodata :
    {
        *(.rodata)
        *(.rodata.*)
    }

    .tohost : ALIGN(8)
    {
        KEEP(*(.tohost))
    }

    .data : ALIGN(8)
    {
        *(.data)
        *(.data.*)
    }

    .sdata : ALIGN(8)
    {
        *(.sdata)
        *(.sdata.*)
    }

    .bss (NOLOAD) :
    {
        . = ALIGN(8);
        __bss_start = .;

        *(.sbss)
        *(.sbss.*)
        *(.bss)
        *(.bss.*)
        *(COMMON)

        . = ALIGN(8);
        __bss_end = .;
    }

    . = ALIGN(16);
    __image_end = .;

    /* DTIM ends at 0x80800000 */
    __stack_top = 0x80800000;

    /DISCARD/ :
    {
        *(.comment)
        *(.note*)
        *(.eh_frame*)
    }
}
```

## 11.1 設計決策總結

| Linker setting | Reason |
|---|---|
| `OUTPUT_ARCH("riscv")` | 指定 RISC-V architecture |
| `ENTRY(_start)` | 指定 ELF entry symbol |
| `. = 0x80000000` | 符合 reset vector |
| `KEEP(*(.text.init))` | 保留 startup code |
| `.tohost : ALIGN(8)` | 配置 tohost 並確保 alignment |
| `.bss (NOLOAD)` | BSS 不需要保存初始內容 |
| `__bss_start` / `__bss_end` | 供 startup code 清除 BSS |
| `__stack_top = 0x80800000` | 使用 DTIM end-exclusive address |

---

# 12. Step 11：建立 minimal Makefile

檔案：

```text
examples/C/minimal/Makefile
```

```make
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
```

注意：Makefile recipe 必須以 Tab 開頭。

## 12.1 編譯參數的調查與選擇

| Flag | Reason |
|---|---|
| `-march=rv64imc` | 避免產生 CV-Wally 不支援的 ISA instructions |
| `-mabi=lp64` | 使用 LP64 ABI |
| `-mcmodel=medany` | 使用適合目前記憶體配置的 PC-relative addressing |
| `-msmall-data-limit=0` | 避免依賴未初始化的 GP |
| `-O1` | Minimal test 使用的 optimization level |
| `-ffreestanding` | 不假設有 hosted environment |
| `-fno-builtin` | 避免使用 compiler builtin 替代標準函式 |
| `-fno-stack-protector` | 不引入 stack protector runtime dependency |
| `-fno-pic` | 不產生 position-independent code |
| `-fno-pie` | 不產生 position-independent executable |
| `-nostdlib` | 不自動連結標準 library |
| `-nostartfiles` | 不使用預設 startup files |
| `-static` | 產生 static executable |
| `--build-id=none` | 不產生 build ID |
| `-T,minimal.ld` | 使用自訂 linker script |

注意：這是 minimal test 的 Makefile。大型 TFLM program 需要重新評估 library dependencies，不能直接假設 `-nostdlib` 足夠。

---

# 13. Step 12：編譯與 ELF Inspection

在：

```text
examples/C/minimal
```

執行：

```bash
make clean
make
```

接著依序檢查。

## 13.1 ELF Header

```bash
riscv64-unknown-elf-readelf -h test.elf
```

實際確認：

```text
Class:                             ELF64
Data:                              2's complement, little endian
Type:                              EXEC
Machine:                           RISC-V
Entry point address:               0x80000000
Flags:                             0x1, RVC, soft-float ABI
```

## 13.2 Program Headers

```bash
riscv64-unknown-elf-readelf -l test.elf
```

實際確認：

```text
LOAD
VirtAddr  0x0000000080000000
PhysAddr  0x0000000080000000
FileSiz   0x70
MemSiz    0x78
Flags     RWE
```

其中：

```text
FileSiz = 0x70
MemSiz  = 0x78
```

差異：

```text
0x78 - 0x70 = 0x08
```

對應 `.bss` 的 8 bytes。

這表示 `.bss` 需要 runtime memory，但不需要在 ELF file 中保存初始內容。

## 13.3 Section Headers

```bash
riscv64-unknown-elf-objdump -h test.elf
```

實際確認：

```text
.text
VMA = 0x80000000
Size = 0x66

.tohost
VMA = 0x80000068
Size = 0x08

.bss
VMA = 0x80000070
Size = 0x08
```

## 13.4 Disassembly

```bash
riscv64-unknown-elf-objdump -d test.elf
```

確認：

- `_start` 位於 `0x80000000`。
- startup code 正確初始化 SP。
- startup code 正確清除 BSS。
- startup code 呼叫 main。
- main 使用 RV64IMC instructions。
- Stack pointer 使用 DTIM 範圍內的位址。

實際 disassembly 顯示：

```asm
80000000: auipc sp,0x800
80000004: mv sp,sp
```

這是：

```asm
la sp, __stack_top
```

的實際展開結果。

---

# 14. Step 13：執行 Verilator Simulation

在：

```text
examples/C/minimal
```

執行：

```bash
wsim rv64imc test.elf --sim verilator
```

實際結果：

```text
Config=rv64imc test=minimal_test elfs=1 sim=verilator

Running Verilator on rv64imc minimal_test
Running 1 test

/home/user/Desktop/EEproject/workspace/cvw/examples/C/minimal/test.elf succeeded. Brilliant!!!

SUCCESS! All tests ran without failures.
```

這表示：

1. ELF 可以被 wsim 接受。
2. Testbench 可以產生 memfile。
3. Testbench 可以載入 IROM / DTIM。
4. Processor 可以從 reset vector 開始執行。
5. Startup code 可以執行。
6. Main function 可以執行。
7. Testbench 可以透過 tohost 判斷成功。

---

# 15. Investigation Result：整體執行流程

```text
                RISC-V C / Assembly
                         |
                         v
                   GCC Compiler
                         |
                         v
                    Linker
                         |
                         v
                    test.elf
                         |
                         v
                  wsim / testbench
                         |
                         v
                      elf2hex
                         |
                         v
                     test.memfile
                         |
              +----------+----------+
              |                     |
              v                     v
            IROM                  DTIM
              |                     |
              v                     v
        Instruction Fetch       Data Access
              |                     |
              +----------+----------+
                         |
                         v
                   CV-Wally Core
                         |
                         v
                    tohost = 1
                         |
                         v
                  Verilator SUCCESS
```

---

# 16. Important Findings for Future TFLM Integration

目前 minimal test 已經通過，但大型 TFLM program 仍有以下問題需要另外處理。

## 16.1 Memory Capacity

IROM：

```text
8 MiB
```

DTIM：

```text
8 MiB
```

ResNet-18 inference 至少需要考慮：

- TFLM code。
- Model weights。
- Input image。
- Tensor arena。
- Global variables。
- Stack。
- Runtime temporary data。

必須透過 ELF section inspection 和實際 memory usage 確認沒有超出範圍。

## 16.2 BSS Initialization

Tensor arena：

```cpp
alignas(16) uint8_t tensor_arena[2 * 1024 * 1024];
```

會佔用 BSS。

因此 startup code 必須正確清除 BSS。

## 16.3 Stack

Stack 由：

```ld
__stack_top = 0x80800000;
```

開始向低位址成長。

必須確認 stack 不會與 `.data`、`.bss` 或其他 runtime data 重疊。

## 16.4 Runtime Library

Minimal test 使用：

```text
-nostdlib
```

但 TFLM 可能需要：

- memcpy
- memset
- memmove
- libm
- libgcc helpers
- C/C++ runtime functions

必須根據 linker unresolved symbols 決定所需 library。

## 16.5 Debug Output

Spike + pk 使用的 Linux syscall：

```asm
ecall
```

不能直接視為 CV-Wally bare-metal 的 console output。

目前可以先用 `tohost` 回報 inference success/failure。

若需要取得完整 INT8 output vector，則需要額外設計可用的輸出機制。

---

# 17. References: Files Investigated

本次調查的主要檔案：

| File | Investigation purpose |
|---|---|
| `config/rv64imc/config.vh` | ISA、reset vector、IROM、DTIM configuration |
| `examples/C/common/crt.S` | 原始 startup code |
| `examples/C/common/syscalls.c` | 原始 syscall implementation |
| `examples/C/common/test.ld` | 原始 linker script |
| `bin/wsim` | ELF path、test list、simulator invocation |
| `testbench/Makefile` | ELF to MEMFILE rule |
| `bin/elf2hex` | ELF to raw binary and hex conversion |
| `testbench/testbench.sv` | MEMFILE generation、IROM / DTIM loading、tohost detection |

---

# 18. Final Conclusion

本次不是直接照抄 CV-Wally 原有的 example，而是先確認：

1. Processor reset vector。
2. IROM / DTIM memory map。
3. ISA configuration。
4. 原本 startup code 的硬體依賴。
5. ELF loading flow。
6. MEMFILE conversion。
7. Testbench memory initialization。
8. Testbench success detection。

再依照這些資訊建立：

```text
crt_minimal.S
minimal.ld
Makefile
test.c
```

最後透過：

```bash
wsim rv64imc test.elf --sim verilator
```

成功完成 bare-metal execution。

這份 minimal environment 可以作為後續 B0、B1、Xqmac8 bare-metal workload 的移植基礎。
