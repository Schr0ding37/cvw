#ifndef MULW_TEST_H
#define MULW_TEST_H

#include <stdint.h>

static inline int32_t execute_mulw(int32_t a, int32_t b) {
    int32_t result;

    asm volatile (
        "mulw %0, %1, %2"
        : "=r"(result)
        : "r"(a), "r"(b)
    );

    return result;
}

#endif
