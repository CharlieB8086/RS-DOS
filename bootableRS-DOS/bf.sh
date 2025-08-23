#!/bin/bash
nasm -f bin boot.asm -o boot.bin
nasm -f bin kernel.asm -o kernel.bin
cat boot.bin kernel.bin > rsdos.img
truncate -s 1474560 rsdos.img
qemu-system-i386 -fda rsdos.img