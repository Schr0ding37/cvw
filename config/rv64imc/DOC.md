
# 從既有 CV-Wally Configuration 建立 RV64IMC

## 1. 目標

本次工作的目標是根據 CV-Wally 既有的 configuration，建立一份符合專題需求的 RV64IMC configuration。

目標 ISA：

- RV64I：64-bit base integer ISA
- M：Integer Multiplication and Division
- C：Compressed Instructions
- 不啟用 A、F、D 等額外 extension
- 不啟用 Zicsr，避免使用 CSR instructions

預期 configuration：

| Parameter | Value | 說明 |
|---|---:|---|
| XLEN | 64 | RV64 |
| I_SUPPORTED | 1 | Base Integer ISA |
| M_SUPPORTED | 1 | M extension |
| ZMMUL_SUPPORTED | 1 | M 所需的乘法子集設定 |
| ZCA_SUPPORTED | 1 | Compressed integer instructions |
| ZCB_SUPPORTED | 0 | 不額外啟用 |
| ZCF_SUPPORTED | 0 | 不啟用浮點壓縮子集 |
| ZCD_SUPPORTED | 0 | 不啟用浮點壓縮子集 |
| A-related parameters | 0 | 不啟用 Atomic extension |
| F_SUPPORTED | 0 | 不啟用 Single-precision FP |
| D_SUPPORTED | 0 | 不啟用 Double-precision FP |
| ZICSR_SUPPORTED | 0 | 不啟用 CSR instructions |

注意：這是依據目前檢查到的 Wally configuration 定義所整理的目標值。實際是否完整符合 RV64IMC，仍須透過後續編譯、執行及 ISA 驗證確認。

---

## 2. 先確認 CV-Wally 的 Configuration 結構

進入 CV-Wally repository：

```bash
cd ~/Desktop/EEproject/workspace/cvw
```

查看既有 configuration：

```bash
echo "===== rv64i files ====="
ls -la config/rv64i

echo
echo "===== rv32imc files ====="
ls -la config/rv32imc
```

這一步的目的：

1. 確認每個 configuration 目錄包含哪些檔案。
2. 確認不同 configuration 是否使用相同的檔案結構。
3. 找出主要的硬體參數定義檔。

接著搜尋 extension 相關設定：

```bash
grep -RInE 'M_SUPPORTED|C_SUPPORTED|XLEN|EXTENSION|COMPRESSED' \
    config/rv64i config/shared

grep -RInE 'M_SUPPORTED|C_SUPPORTED|XLEN|EXTENSION|COMPRESSED' \
    config/rv32imc config/shared
```

搜尋結果顯示：

`config/shared/config-shared.vh` 會使用各 extension 的 `*_SUPPORTED` 參數組合 MISA。

例如：

```verilog
localparam MISA = {
    ...
    M_SUPPORTED,
    ...
    I_SUPPORTED,
    ...
    C_SUPPORTED,
    ...
};
```

因此，Wally 的 ISA 支援不是單純由 configuration 目錄名稱決定，而是由 configuration 中定義的硬體參數控制。

---

## 3. 比較 RV64I 與 RV32IMC

找到主要設定檔：

```text
config/rv64i/config.vh
config/rv32imc/config.vh
```

查看兩份設定：

```bash
sed -n '17,75p' config/rv64i/config.vh

sed -n '17,75p' config/rv32imc/config.vh
```

### 3.1 RV64I 的設定

從 `config/rv64i/config.vh` 確認：

```verilog
localparam XLEN = 32'd64;

localparam logic ZICSR_SUPPORTED = 0;

localparam logic M_SUPPORTED = 0;
localparam logic ZMMUL_SUPPORTED = 0;

localparam logic ZCA_SUPPORTED = 0;
localparam logic ZCB_SUPPORTED = 0;
localparam logic ZCF_SUPPORTED = 0;
localparam logic ZCD_SUPPORTED = 0;

localparam logic F_SUPPORTED = 0;
localparam logic D_SUPPORTED = 0;
```

可以確認：

- XLEN 已經是 64。
- M extension 尚未啟用。
- Compressed instruction 尚未啟用。
- CSR、浮點等 extension 也沒有啟用。

因此，RV64I 是建立 RV64IMC 的合理基礎。

### 3.2 RV32IMC 的設定

從 `config/rv32imc/config.vh` 確認：

```verilog
localparam XLEN = 32'd32;

localparam logic ZICSR_SUPPORTED = 1;

localparam logic M_SUPPORTED = 1;
localparam logic ZMMUL_SUPPORTED = 1;

localparam logic ZCA_SUPPORTED = 1;
localparam logic ZCB_SUPPORTED = 0;
localparam logic ZCF_SUPPORTED = 0;
localparam logic ZCD_SUPPORTED = 0;

localparam logic F_SUPPORTED = 0;
localparam logic D_SUPPORTED = 0;
```

可以確認：

1. M extension 使用 `M_SUPPORTED = 1`。
2. 同時需要設定 `ZMMUL_SUPPORTED = 1`。
3. Wally 以 `ZCA_SUPPORTED = 1` 啟用基本 compressed integer instructions。
4. ZCB、ZCF、ZCD 並未啟用。
5. RV32IMC 的 `ZICSR_SUPPORTED = 1` 是獨立設定，並不是 M 或 C extension 的必要條件。

### 3.3 為什麼不能直接使用 RV32IMC？

因為：

```verilog
localparam XLEN = 32'd32;
```

RV32IMC 的 XLEN 是 32，不符合專題要求的 RV64。

因此，應以 RV64I 為基礎，參考 RV32IMC 中 M 與 C 的設定方式。

---

## 4. 建立新的 RV64IMC Configuration

### 4.1 複製既有 RV64I

不要修改原本的 RV64I 或 RV32IMC。

使用 RV64I 作為基礎：

```bash
cd ~/Desktop/EEproject/workspace/cvw

cp -a config/rv64i config/rv64imc
```

這樣可以保留 RV64I 原本的 XLEN、記憶體配置及其他硬體參數。

### 4.2 修改 config.vh

編輯：

```text
config/rv64imc/config.vh
```

修改以下參數：

```verilog
// XLEN 保持 64
localparam XLEN = 32'd64;

// 不使用 CSR instructions
localparam logic ZICSR_SUPPORTED = 0;

// 啟用 M extension
localparam logic M_SUPPORTED = 1;
localparam logic ZMMUL_SUPPORTED = 1;

// 啟用 compressed integer instructions
localparam logic ZCA_SUPPORTED = 1;

// 不啟用其他 compressed extensions
localparam logic ZCB_SUPPORTED = 0;
localparam logic ZCF_SUPPORTED = 0;
localparam logic ZCD_SUPPORTED = 0;

// 不啟用浮點
localparam logic F_SUPPORTED = 0;
localparam logic D_SUPPORTED = 0;
```

其他參數先沿用 RV64I。

特別注意：

- 不要將 RV32IMC 的 `ZICSR_SUPPORTED = 1` 複製過來。
- 不要因為啟用 M extension 而啟用 A extension。
- 不要因為啟用 C extension 而啟用浮點相關 extension。

### 4.3 確認設定

執行：

```bash
grep -nE \
'XLEN|ZICSR_SUPPORTED|M_SUPPORTED|ZMMUL_SUPPORTED|ZCA_SUPPORTED|ZCB_SUPPORTED|ZCF_SUPPORTED|ZCD_SUPPORTED|F_SUPPORTED|D_SUPPORTED' \
config/rv64imc/config.vh
```

確認結果符合目標設定。

---

## 5. 為什麼要分別設定 M_SUPPORTED 與 ZMMUL_SUPPORTED？

Wally 的原始設定檔中有註解：

```verilog
// M implies (and in the configuration file requires) Zmmul
```

因此，啟用 M extension 時，必須同時設定：

```verilog
localparam logic M_SUPPORTED = 1;
localparam logic ZMMUL_SUPPORTED = 1;
```

這是 Wally configuration 本身的參數相依關係，不應只修改其中一個。

---

## 6. 為什麼 C extension 使用 ZCA_SUPPORTED？

Wally 的設定檔將 compressed instructions 拆分為不同子集合。

原始註解：

```verilog
// C extension is Zca + Zcf (if RV32 and F supported) + Zcd (if D supported)

// All compressed extensions require Zca
```

本專題使用 RV64，且不啟用 F、D。

因此，依照目前 Wally configuration 的定義，基本 compressed integer instructions 使用：

```verilog
localparam logic ZCA_SUPPORTED = 1;
```

而以下設定保持關閉：

```verilog
localparam logic ZCB_SUPPORTED = 0;
localparam logic ZCF_SUPPORTED = 0;
localparam logic ZCD_SUPPORTED = 0;
```

---

## 7. 使用 wsim 測試新的 Configuration

建立 configuration 後，先使用 Wally 的 HelloWally 範例確認設定能否正常使用。

```bash
cd ~/Desktop/EEproject/workspace/cvw/examples/C/hello

make clean
make
```

接著執行：

```bash
wsim --sim verilator rv64imc --elf hello
```

這個測試主要確認：

1. Wally 是否能找到 `config/rv64imc`。
2. Verilator 是否能使用新的 configuration 建置。
3. HelloWally 是否能在新 configuration 下執行。

注意：HelloWally 範例原本的 Makefile 可能使用 RV64GC 等不同 ISA 參數。正式驗證 RV64IMC 前，還必須檢查 ELF 的編譯參數及 ISA attributes，不能只因為 `wsim` 成功啟動就認定 ELF 符合 RV64IMC。

---

## 8. 後續驗證項目

完成 configuration 建立後，仍須進行以下驗證：

### 8.1 檢查 ELF ISA attributes

```bash
riscv64-unknown-elf-readelf -A hello
```

確認 ELF 沒有不應存在的 extension，例如：

- A
- F
- D
- Zicsr
- Zifencei

並確認 ELF 使用 RV64IMC 所需的指令集合。

### 8.2 檢查 disassembly

```bash
riscv64-unknown-elf-objdump -d hello
```

確認：

- 是否存在 M extension 指令。
- 是否存在 compressed instructions。
- 是否意外產生 CSR instructions。
- 是否使用不支援的 extension。

### 8.3 確認 Wally 實際硬體設定

除了檢查 `config.vh`，還要確認：

- Verilator 編譯時實際使用的 configuration。
- Wally 產生的 MISA 設定。
- M extension datapath 是否正常工作。
- Compressed instruction decode 是否正常工作。

### 8.4 最後再整合自訂指令

確認 RV64IMC baseline 正常後，再加入：

- Xqmac8
- Xrequant

如此才能將標準 ISA configuration 問題與自訂指令 RTL 問題分開。

---

## 9. 本次推導結論

建立 RV64IMC 的依據如下：

| 參考來源 | 用途 |
|---|---|
| `config/rv64i/config.vh` | 保留 RV64、無浮點、無 CSR 的基礎設定 |
| `config/rv32imc/config.vh` | 參考 M、ZMMUL、ZCA 的啟用方式 |
| `config/shared/config-shared.vh` | 確認 extension 參數如何組合成 MISA |
| `config/shared/parameter-defs.vh` | 確認參數如何傳遞到 Wally modules |

最終做法：

```text
config/rv64i
     |
     | cp -a
     v
config/rv64imc
     |
     | 修改 M_SUPPORTED
     | 修改 ZMMUL_SUPPORTED
     | 修改 ZCA_SUPPORTED
     | 保持 ZICSR_SUPPORTED = 0
     v
RV64IMC Configuration
     |
     | wsim + Verilator
     v
HelloWally Validation
     |
     | ELF attributes / disassembly / RTL validation
     v
RV64IMC Baseline
```

**重要：建立 configuration 只代表設定了預期的硬體參數，不等於已經完成 ISA 相容性驗證。必須搭配正確的 compiler flags、ELF attributes、disassembly 與實際 RTL 執行結果，才能確認最終平台確實是 RV64IMC。**
