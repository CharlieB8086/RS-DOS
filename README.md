# RS-DOS

A tiny, command-line 16-bit OS written in x86 assembly. Boots from a floppy image and provides a minimal shell with a few built-ins (calculator, clear screen, and **DLR** to display the last result).

> “Batteries not included, but the boot sector is.” — you, probably

---

## ✨ Features (Current)

- **DLR** — *Display Last Result* from the calculator after screen clears.
- **CALC** — integer `ADD` and `MUL` (signed 16-bit).  
  Examples:
  - `calc add 1 1` → `2`
  - `calc mul 2 2` → `4`
- **CLEAR / CLS** — clears the screen.
- **HELP / ECHO / GREET** — small utilities.
- **REBOOT** — warm boot via INT 19h.

### Commands (cheat sheet)

| Command                      | Description                               |
|-----------------------------|-------------------------------------------|
| `HELP`                      | Show help                                 |
| `CLS` / `CLEAR`             | Clear screen                              |
| `ECHO <text…>`              | Print text                                |
| `GREET [NAME] [-S]`         | Say hello (shout with `-S`)               |
| `CALC ADD a b`              | Add two integers                          |
| `CALC MUL a b`              | Multiply two integers                     |
| `DLR`                       | Display last calculator result            |
| `REBOOT`                    | Warm reboot                               |

---

## 🧪 Build & Run

You need **NASM** and **QEMU** (MSYS2/Windows or Linux/macOS).

### 1) Build the floppy image (1.44 MB)

From the folder that contains `boot.asm` and `kernel.asm`:

```bash
nasm -f bin boot.asm   -o boot.bin
nasm -f bin kernel.asm -o kernel.bin

# create & pad to 1.44MB (1,474,560 bytes)
cat boot.bin kernel.bin > rsdos.img
truncate -s 1474560 rsdos.img

# sanity: check 0x55AA signature at offset 510
od -An -t x1 -N 2 -j 510 rsdos.img   # should print: 55 aa
