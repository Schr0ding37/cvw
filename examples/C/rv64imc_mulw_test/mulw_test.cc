#include "mulw_test.h"

volatile uint64_t tohost
    __attribute__((section(".tohost"), aligned(8))) = 0;

int main() {
    int32_t result;

    // Test 1: 4 * 2 = 8
    result = execute_mulw(4, 2);
    if (result != 8) {
        tohost = 3;
        goto fail;
    }

    // Test 2: -4 * 2 = -8
    result = execute_mulw(-4, 2);
    if (result != -8) {
        tohost = 5;
        goto fail;
    }

    // Test 3: -4 * -2 = 8
    result = execute_mulw(-4, -2);
    if (result != 8) {
        tohost = 7;
        goto fail;
    }

    tohost = 1;

    while (1) {
    }

fail:
    while (1) {
    }

    return 0;
}
