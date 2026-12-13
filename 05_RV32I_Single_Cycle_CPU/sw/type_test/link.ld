OUTPUT_ARCH(riscv)
ENTRY(_start)
SECTIONS {
	.text 0x0      : { *(.text.start) *(.text.first) *(.text.leaf) *(.text.main) *(.text*) }
	.rom_end 0x320 : { *(.rom_end) }      /* ROM 201 word 의 마지막 word */
	/DISCARD/ : { *(.comment) *(.riscv.attributes) *(.eh_frame*) }
}
