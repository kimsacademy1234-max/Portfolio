#!/bin/bash
# type_test.c -> type_test.elf / .dump / .rom   (ROM 201 word, 빈 자리는 0)
set -e
G=riscv64-unknown-elf
$G-gcc -march=rv32i -mabi=ilp32 -mcmodel=medany -O1 -fwrapv -fno-strict-aliasing -fno-delete-null-pointer-checks \
	-fno-reorder-blocks -fno-guess-branch-probability -g -ffreestanding -nostdlib -fomit-frame-pointer -foptimize-sibling-calls \
	-Wall -Wno-array-bounds -T link.ld start.S type_test.c -o type_test.elf
$G-objdump -d -S type_test.elf > type_test.dump
$G-objcopy -O binary -j .text -j .rom_end --gap-fill 0 type_test.elf type_test.bin
od -An -v -t x4 -w4 type_test.bin | tr -d ' ' > type_test.rom
rm -f type_test.bin
