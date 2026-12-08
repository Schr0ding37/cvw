
# RV64IMC OP-32 Regression Test

Standalone bare-metal regression test for RV64IMC OP-32 instructions.

## Tested instructions

### RV64I
- ADDW
- SUBW
- SLLW
- SRLW
- SRAW

### RV64M
- DIVW
- DIVUW
- REMW
- REMUW

## Build

```bash
make
make op32_test.objdump
```

## Run

```bash
wsim rv64imc op32_test.elf --sim verilator
```

## Result

- `tohost = 1`: all tests passed.
- Other values: test failure; the value identifies the failed test.

The test uses inline assembly to explicitly execute each instruction.
