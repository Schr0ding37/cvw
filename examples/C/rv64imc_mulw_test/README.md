
# RV64IMC MULW Decode Regression Test

## 1. Background

This test reproduces and verifies a MULW instruction decode issue in CV-Wally's RV64IMC configuration.

MULW is an RV64 instruction belonging to the M extension. It uses the OP-32 opcode (`0111011`), with:

| Field | Value |
|---|---|
| Opcode | `0111011` |
| funct3 | `000` |
| funct7 | `0000001` |

In `src/ieu/controller.sv`, the original decode assignments are:

```systemverilog
assign RWFunctD = 1'b1;
assign MWFunctD = 1'b1;
```

The OP-32 decode checks `RWFunctD` before `MWFunctD`. Since both signals are always asserted, MULW enters the general W-type decode path instead of the M-extension W-type path.

Consequently, the MDU is not activated for MULW.

## 2. Patch

The assignments are changed to:

```systemverilog
assign RWFunctD = RFunctD;
assign MWFunctD = MFunctD;
```

This allows the decoder to distinguish general W-type instructions from M-extension W-type instructions according to their instruction fields.

For MULW, the expected decode behavior is:

| Signal | Expected value |
|---|---:|
| RFunctD | 0 |
| MFunctD | 1 |
| RWFunctD | 0 |
| MWFunctD | 1 |
| MDUD | 1 |
| MDUE | 1 |

## 3. Test Program

`mulw_test.cc` contains three directed MULW tests:

| Test | Operation | Expected result |
|---|---|---:|
| 1 | `4 * 2` | 8 |
| 2 | `-4 * 2` | -8 |
| 3 | `-4 * -2` | 8 |

The test program uses inline assembly to explicitly execute MULW.

The Wally testbench's `tohost` mechanism is used to report the test result:

- `tohost = 1`: All tests passed.
- `tohost = 3`: Test 1 failed.
- `tohost = 5`: Test 2 failed.
- `tohost = 7`: Test 3 failed.

## 4. Directory Structure

```text
rv64imc_mulw_test/
├── Makefile
├── mulw_test.cc
├── mulw_test.h
├── crt_minimal.S
├── minimal.ld
├── run_test.sh
└── README.md
```

## 5. Requirements

- CV-Wally source tree
- RISC-V GCC toolchain
- Verilator
- Wally `wsim` command
- Python 3

The test targets RV64IMC:

```text
-march=rv64imc
-mabi=lp64
```

No floating-point or vector extension is required.

## 6. Running the Test

From the CV-Wally root directory:

```bash
chmod +x examples/C/rv64imc_mulw_test/run_test.sh

./examples/C/rv64imc_mulw_test/run_test.sh
```

The script automatically performs two tests.

### Test A: Original RTL

The script temporarily changes the assignments to:

```systemverilog
assign RWFunctD = 1'b1;
assign MWFunctD = 1'b1;
```

Expected result:

```text
tohost = 3
```

This confirms that MULW is incorrectly decoded and the first test fails.

### Test B: Patched RTL

The script changes the assignments to:

```systemverilog
assign RWFunctD = RFunctD;
assign MWFunctD = MFunctD;
```

Expected result:

```text
mulw_test.elf succeeded.
```

This confirms that MULW is correctly decoded and all directed tests pass.

After both tests, the script restores `controller.sv` to its original state before the script was executed.

## 7. Expected Summary

```text
Original RTL : FAIL as expected
Patched RTL  : PASS as expected
```

This regression test demonstrates the MULW decode issue and verifies the proposed RTL fix under the RV64IMC configuration.
