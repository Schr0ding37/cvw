#!/bin/bash
###########################################
## Tool chain install script.
##
## Written: Jordan Carlin, jcarlin@hmc.edu
## Created: May 30 2025
## Modified:
##
## Purpose: Spike installation script
##
## A component of the CORE-V-WALLY configurable RISC-V project.
## https://github.com/openhwfoundation/cvw
##
## Copyright (C) 2021-24 Harvey Mudd College & Oklahoma State University
##
## SPDX-License-Identifier: Apache-2.0 WITH SHL-2.1
##
################################################################################################

SPIKE_VERSION=5a760667bf0d0ab893173b9eeff9c109c8d7dd9a # Last commit as of October 16, 2026
SPIKE_PATCH_VERSION=1

set -e # break on error
# If run standalone, check environment. Otherwise, use info from main install script
if [ -z "$FAMILY" ]; then
    dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
    WALLY="$(dirname "$(dirname "$dir")")"
    export WALLY
    source "${dir}"/../wally-environment-check.sh
fi

SPIKE_PATCH="$WALLY/bin/installation/patches/spike-custom-extensions-and-mailbox.patch"


# Spike (https://github.com/riscv-software-src/riscv-isa-sim)
# Spike is a reference model for RISC-V. It is a functional simulator that can be used to run RISC-V programs.
section_header "Installing/Updating SPIKE"
STATUS="spike"
cd "$RISCV"
if check_tool_version "$SPIKE_VERSION" || \
   [ ! -f "$RISCV/versions/spike-custom-patch.version" ] || \
     [ "$(cat "$RISCV/versions/spike-custom-patch.version")" != "$SPIKE_PATCH_VERSION" ]; then
    git_checkout "riscv-isa-sim" "https://github.com/riscv-software-src/riscv-isa-sim" "$SPIKE_VERSION"
    cd "$RISCV"/riscv-isa-sim
    # Apply CVW custom Spike extensions and debug mailbox patch
    if [ ! -f "$SPIKE_PATCH" ]; then
        echo -e "${ERROR_COLOR}Spike custom patch not found: $SPIKE_PATCH${ENDC}"
        exit 1
    fi

    if ! git apply --check "$SPIKE_PATCH"; then
        echo -e "${ERROR_COLOR}Failed to apply CVW custom Spike patch.${ENDC}"
        exit 1
    fi

    git apply "$SPIKE_PATCH"
    echo "Applied CVW custom Spike patch."

    mkdir -p build
    cd build
    ../configure --prefix="$RISCV"
    make -j "${NUM_THREADS}" 2>&1 | logger; [ "${PIPESTATUS[0]}" == 0 ]
    make install 2>&1 | logger; [ "${PIPESTATUS[0]}" == 0 ]
    if [ "$clean" = true ]; then
        cd "$RISCV"
        rm -rf riscv-isa-sim
    fi
    echo "$SPIKE_PATCH_VERSION" > "$RISCV"/versions/spike-custom-patch.version # Record installed version
    echo "$SPIKE_VERSION" > "$RISCV"/versions/$STATUS.version # Record installed version
    echo -e "${SUCCESS_COLOR}Spike successfully installed/updated!${ENDC}"
else
    echo -e "${SUCCESS_COLOR}Spike already up to date.${ENDC}"
fi
