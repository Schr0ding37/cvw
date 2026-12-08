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
