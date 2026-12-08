#include <stdint.h>

volatile uint64_t result;

volatile uint64_t tohost
    __attribute__((section(".tohost"), aligned(8))) = 0;

int main(void)
{
    volatile uint64_t a = 10;
    volatile uint64_t b = 20;

    result = a + b;

    if (result == 30) {
        tohost = 1;
    } else {
        tohost = 3;
    }

    while (1) {
        asm volatile("nop");
    }

    return 0;
}
