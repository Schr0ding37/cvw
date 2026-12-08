
#include <stdint.h>
#include <limits.h>

// --------------------------------------------------
// RV64I OP-32 instructions
// --------------------------------------------------

static inline int32_t execute_addw(int32_t a, int32_t b) {
    int32_t result;
    asm volatile ("addw %0, %1, %2"
                  : "=r"(result) : "r"(a), "r"(b));
    return result;
}

static inline int32_t execute_subw(int32_t a, int32_t b) {
    int32_t result;
    asm volatile ("subw %0, %1, %2"
                  : "=r"(result) : "r"(a), "r"(b));
    return result;
}

static inline int32_t execute_sllw(int32_t a, uint32_t shamt) {
    int32_t result;
    asm volatile ("sllw %0, %1, %2"
                  : "=r"(result) : "r"(a), "r"(shamt));
    return result;
}

static inline int32_t execute_srlw(uint32_t a, uint32_t shamt) {
    int32_t result;
    asm volatile ("srlw %0, %1, %2"
                  : "=r"(result) : "r"(a), "r"(shamt));
    return result;
}

static inline int32_t execute_sraw(int32_t a, uint32_t shamt) {
    int32_t result;
    asm volatile ("sraw %0, %1, %2"
                  : "=r"(result) : "r"(a), "r"(shamt));
    return result;
}

// --------------------------------------------------
// RV64M OP-32 instructions
// --------------------------------------------------

static inline int32_t execute_divw(int32_t a, int32_t b) {
    int32_t result;
    asm volatile ("divw %0, %1, %2"
                  : "=r"(result) : "r"(a), "r"(b));
    return result;
}

static inline uint32_t execute_divuw(uint32_t a, uint32_t b) {
    uint32_t result;
    asm volatile ("divuw %0, %1, %2"
                  : "=r"(result) : "r"(a), "r"(b));
    return result;
}

static inline int32_t execute_remw(int32_t a, int32_t b) {
    int32_t result;
    asm volatile ("remw %0, %1, %2"
                  : "=r"(result) : "r"(a), "r"(b));
    return result;
}

static inline uint32_t execute_remuw(uint32_t a, uint32_t b) {
    uint32_t result;
    asm volatile ("remuw %0, %1, %2"
                  : "=r"(result) : "r"(a), "r"(b));
    return result;
}

// --------------------------------------------------
// Test result
// --------------------------------------------------

volatile uint64_t tohost
    __attribute__((section(".tohost"), aligned(8))) = 0;

#define CHECK(id, condition) \
    do { \
        if (!(condition)) { \
            tohost = (id); \
            goto fail; \
        } \
    } while (0)

int main() {

    // ADDW: 32-bit overflow and sign extension
    CHECK(3, execute_addw(INT32_MAX, 1) == INT32_MIN);

    // SUBW: 32-bit underflow and sign extension
    CHECK(5, execute_subw(INT32_MIN, 1) == INT32_MAX);

    // SLLW: shift into bit 31
    CHECK(7, execute_sllw(1, 31) == INT32_MIN);

    // SRLW: logical right shift
    CHECK(9, execute_srlw(0x80000000u, 1) == 0x40000000);

    // SRAW: arithmetic right shift
    CHECK(11, execute_sraw(INT32_MIN, 4) == -134217728);

    // DIVW: signed division, truncation toward zero
    CHECK(13, execute_divw(-17, 5) == -3);

    // DIVUW: unsigned division
    CHECK(15, execute_divuw(0xfffffff0u, 3) == 1431655760u);

    // REMW: signed remainder
    CHECK(17, execute_remw(-17, 5) == -2);

    // REMUW: unsigned remainder
    CHECK(19, execute_remuw(0xfffffff0u, 7) == 2u);

    // DIVW: division by zero returns -1
    CHECK(21, execute_divw(123, 0) == -1);

    // DIVUW: division by zero returns UINT32_MAX
    CHECK(23, execute_divuw(123, 0) == UINT32_MAX);

    // REMW: division by zero returns dividend
    CHECK(25, execute_remw(-123, 0) == -123);

    // REMUW: division by zero returns dividend
    CHECK(27, execute_remuw(123, 0) == 123u);

    // DIVW: signed overflow, INT32_MIN / -1
    CHECK(29, execute_divw(INT32_MIN, -1) == INT32_MIN);

    // REMW: signed overflow case returns zero
    CHECK(31, execute_remw(INT32_MIN, -1) == 0);

    tohost = 1;

    while (1) {
    }

fail:
    while (1) {
    }

    return 0;
}
