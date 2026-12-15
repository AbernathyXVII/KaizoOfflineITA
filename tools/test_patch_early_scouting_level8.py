"""Test the actual ROM level-selection Thumb code with isolated synthetic RAM.

This deliberately executes the small native routine byte-by-byte; the only
external call is FlagGet, represented by a controlled 0/1 flag. No emulator,
game state, save, or original ROM file is changed.
"""
from pathlib import Path
import struct
from patch_early_scouting_level8 import apply_patch, RECORD_TABLE

root = Path(__file__).resolve().parents[3]
rom = (root / 'outputs/FR and patched ROM/patched_rom.gba').read_bytes()
patched = apply_patch(rom)


def run_native(data: bytes, levels: bytes, selector: int, sage: int, matrix: int) -> int:
    regs = [0] * 16
    regs[0], regs[14] = selector, 0xDEADBEEF
    pc = 0x081B55A0
    stack = []
    z = False
    memory = {0x030017B3: sage, **{0x02029822+i: value for i, value in enumerate(levels)}}

    def read8(addr):
        if 0x08000000 <= addr < 0x0A000000:
            return data[addr - 0x08000000]
        return memory.get(addr, 0)

    def read32(addr):
        return sum(read8(addr+i) << (8*i) for i in range(4))

    for _ in range(100):
        op = read8(pc) | (read8(pc+1) << 8)
        next_pc = pc + 2
        if op & 0xF800 == 0xF000:  # BL FlagGet
            lo = read8(pc+2) | (read8(pc+3) << 8)
            assert lo & 0xF800 == 0xF800
            offset = ((op & 0x7FF) << 12) | ((lo & 0x7FF) << 1)
            if offset & 0x400000:
                offset -= 0x800000
            assert pc + 4 + offset == 0x080FE224
            assert regs[0] == 0x082B
            regs[0], next_pc = matrix, pc + 4
        elif op & 0xFE00 == 0xB400:  # PUSH
            stack = [regs[r] for r in range(8) if op & (1 << r)] + ([regs[14]] if op & 0x100 else []) + stack
        elif op & 0xFE00 == 0xBC00:  # POP
            for r in range(8):
                if op & (1 << r):
                    regs[r] = stack.pop(0)
        elif op & 0xF800 == 0x4800:  # LDR literal
            regs[(op >> 8) & 7] = read32(((pc + 4) & ~3) + ((op & 255) * 4))
        elif op & 0xF800 == 0x7800:  # LDRB immediate
            regs[op & 7] = read8(regs[(op >> 3) & 7] + ((op >> 6) & 31))
        elif op & 0xFE00 == 0x5C00:  # LDRB register
            regs[op & 7] = read8(regs[(op >> 3) & 7] + regs[(op >> 6) & 7])
        elif op & 0xF800 == 0x2000:  # MOVS immediate
            regs[(op >> 8) & 7] = op & 255
            z = (op & 255) == 0
        elif op & 0xF800 == 0x2800:  # CMP immediate
            z = regs[(op >> 8) & 7] == (op & 255)
        elif op & 0xF800 == 0x3000:  # ADDS immediate
            r = (op >> 8) & 7
            regs[r] = (regs[r] + (op & 255)) & 0xFFFFFFFF
            z = regs[r] == 0
        elif op & 0xFFC0 == 0x4000:  # ANDS register
            rd, rm = op & 7, (op >> 3) & 7
            regs[rd] &= regs[rm]
            z = regs[rd] == 0
        elif op & 0xFFC0 == 0x4200:  # TST register
            z = (regs[op & 7] & regs[(op >> 3) & 7]) == 0
        elif op & 0xF800 == 0x0000 and (op >> 6) & 31 == 0:  # MOVS register / LSLS #0
            regs[op & 7] = regs[(op >> 3) & 7]
            z = regs[op & 7] == 0
        elif op & 0xF000 == 0xD000:  # BEQ / BNE
            cond, offset = (op >> 8) & 15, op & 255
            assert cond in (0, 1)
            if (cond == 0 and z) or (cond == 1 and not z):
                next_pc = pc + 4 + ((offset - 256 if offset >= 128 else offset) * 2)
        elif op & 0xF800 == 0xE000:  # B
            offset = op & 0x7FF
            next_pc = pc + 4 + ((offset - 2048 if offset >= 1024 else offset) * 2)
        elif op & 0xFF87 == 0x4700:  # BX
            target = regs[(op >> 3) & 15]
            assert target == 0xDEADBEEF and not stack
            return regs[0]
        else:
            raise AssertionError(f'Unsupported Thumb {op:04X} at {pc:08X}')
        pc = next_pc
    raise AssertionError('Native routine did not return')


changed = [i for i, (a, b) in enumerate(zip(rom, patched)) if a != b]
assert changed == [RECORD_TABLE + 8*i + j for i in range(3) for j in (3, 4)]
for index in range(5):
    pos = RECORD_TABLE + 8 * index
    old, new = rom[pos+3:pos+6], patched[pos+3:pos+6]
    for selector in range(8):
        for sage in (0, 1):
            for matrix in (0, 1):
                result = run_native(patched, new, selector, sage, matrix)
                if index < 3:
                    assert result == 8 + matrix, (index, selector, sage, matrix, result)
                else:
                    assert result == run_native(rom, old, selector, sage, matrix)
try:
    apply_patch(patched)
except ValueError:
    pass
else:
    raise AssertionError('Unrecognized ROM was accepted')
print('Native Thumb: 3 routes always level 8 (9 in Matrix), other records unchanged; six ROM bytes modified')
