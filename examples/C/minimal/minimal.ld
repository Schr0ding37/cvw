OUTPUT_ARCH("riscv")
ENTRY(_start)

SECTIONS
{
    . = 0x80000000;

    .text :
    {
        KEEP(*(.text.init))
        *(.text)
        *(.text.*)
    }

    .rodata :
    {
        *(.rodata)
        *(.rodata.*)
    }

    .tohost : ALIGN(8)
    {
        KEEP(*(.tohost))
    }

    .data : ALIGN(8)
    {
        *(.data)
        *(.data.*)
    }

    .sdata : ALIGN(8)
    {
        *(.sdata)
        *(.sdata.*)
    }

    .bss (NOLOAD) :
    {
        . = ALIGN(8);
        __bss_start = .;

        *(.sbss)
        *(.sbss.*)
        *(.bss)
        *(.bss.*)
        *(COMMON)

        . = ALIGN(8);
        __bss_end = .;
    }

    . = ALIGN(16);
    __image_end = .;

    /* DTIM ends at 0x80800000 */
    __stack_top = 0x80800000;

    /DISCARD/ :
    {
        *(.comment)
        *(.note*)
        *(.eh_frame*)
    }
}
