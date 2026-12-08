#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CVW_ROOT="$(cd "$SCRIPT_DIR/../../.." && pwd)"
CONTROLLER="$CVW_ROOT/src/ieu/controller.sv"
ELF="$SCRIPT_DIR/mulw_test.elf"

BACKUP="$(mktemp)"

cp "$CONTROLLER" "$BACKUP"

restore_controller() {
    cp "$BACKUP" "$CONTROLLER"
    rm -f "$BACKUP"
}

trap restore_controller EXIT

trap 'exit 130' INT
trap 'exit 143' TERM

cd "$CVW_ROOT"

echo "======================================"
echo " Building MULW regression test"
echo "======================================"

make -C "$SCRIPT_DIR" clean
make -C "$SCRIPT_DIR"

if [ ! -f "$ELF" ]; then
    echo "ERROR: ELF not found."
    exit 1
fi

# Modify the two active assignments in controller.sv.
# MODE: original or patched

set_controller_mode() {
    local mode="$1"

    python3 - "$CONTROLLER" "$mode" <<'PY'
import re
import sys

path = sys.argv[1]
mode = sys.argv[2]

with open(path, "r") as f:
    source = f.read()

if mode == "original":
    rw = "assign RWFunctD = 1'b1;"
    mw = "assign MWFunctD = 1'b1;"

elif mode == "patched":
    rw = "assign RWFunctD = RFunctD;"
    mw = "assign MWFunctD = MFunctD;"

else:
    raise SystemExit("Invalid mode")

def replace_assignment(source, signal, replacement):
    pattern = rf"(?m)^([ \t]*)assign {signal} = [^;]+;[^\n]*$"

    matches = list(re.finditer(pattern, source))

    if len(matches) != 1:
        raise SystemExit(
            f"Expected exactly one active assignment for {signal}, "
            f"found {len(matches)}"
        )

    return re.sub(
        pattern,
        lambda m: m.group(1) + replacement,
        source,
        count=1
    )

source = replace_assignment(source, "RWFunctD", rw)
source = replace_assignment(source, "MWFunctD", mw)

with open(path, "w") as f:
    f.write(source)

print(f"RTL mode set to: {mode}")
PY
}

run_case() {
    local mode="$1"
    local expected="$2"
    local log="$SCRIPT_DIR/${mode}.log"

    echo
    echo "======================================"
    echo " Running $mode RTL"
    echo "======================================"

    set_controller_mode "$mode"

    # Run wsim and capture its output.
    set +e
    wsim rv64imc "$ELF" --sim verilator 2>&1 | tee "$log"
    set -e

    if grep -Fq "$expected" "$log"; then
        echo
        echo "[PASS] Expected result observed: $expected"
    else
        echo
        echo "[FAIL] Expected result not observed: $expected"
        echo "See log: $log"
        return 1
    fi
}

# Test A: Original RTL must fail.
run_case original "tohost = 3"

# Test B: Patched RTL must succeed.
run_case patched "mulw_test.elf succeeded"

echo
echo "======================================"
echo " MULW regression test completed"
echo "======================================"
echo "Original RTL : FAIL as expected"
echo "Patched RTL  : PASS as expected"
echo
