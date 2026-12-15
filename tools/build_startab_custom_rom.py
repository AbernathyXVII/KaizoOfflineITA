"""Create the requested scouting-level and sage-free ROM as a new file.

This applies only to the independently verified 2026-12-05 StartAB ROM.
The game's optional Matrix rule that turns level 8 into 9 is unchanged.
"""
from __future__ import annotations

import argparse
import hashlib
import struct
from pathlib import Path

ROM_BASE = 0x08000000
SOURCE_HASH = '21ade3ddc630c6af931423bbb8185a1c33c323e67da64052a276281491425815'
TABLE = 0x00BE6754
MAP_GROUPS = 0x00DAF664
RECORDS = (
    (3, 0x13, 0x002A, 3, (3, 5, 8), 8),
    (3, 0x29, 0x003F, 3, (3, 5, 8), 8),
    (3, 0x14, 0x002B, 3, (3, 5, 8), 8),
    (1, 0x79, 0x0105, 3, (5, 8, 11), 11),
    (1, 0x25, 0x004D, 2, (38, 40, 42), 42),
)
# id, coordinates, script pointer and event header; array order is preserved.
SAGES = (
    (0x00D255B0, 3, (9, 27), 0x0825A40F, 0x00D25684, 5, 0x00D25580),
    (0x00D23C2C, 10, (23, 19), 0x0825A485, 0x00D23DB8, 10, 0x00D23B54),
)


def build(original: bytes) -> bytes:
    if hashlib.sha256(original).hexdigest() != SOURCE_HASH:
        raise ValueError('ROM sorgente diversa dalla versione StartAB verificata')
    read32 = lambda offset: struct.unpack_from('<I', original, offset)[0]
    result = bytearray(original)
    expected_changes = set()
    for index, (group_id, map_id, layout, count, levels, target) in enumerate(RECORDS):
        group = read32(MAP_GROUPS + group_id * 4) - ROM_BASE
        if not 0 <= group <= len(original) - 4 * (map_id + 1):
            raise ValueError('Gruppo mappe non valido')
        header = read32(group + map_id * 4) - ROM_BASE
        if not 0 <= header <= len(original) - 0x14:
            raise ValueError('Mappa non valida')
        if struct.unpack_from('<H', original, header + 0x12)[0] != layout:
            raise ValueError('Layout mappa non corrispondente')
        offset = TABLE + 8 * index
        expected = struct.pack('<HBBBBBB', layout, count, *levels, 0, 0)
        if original[offset:offset + 8] != expected:
            raise ValueError('Tabella livelli diversa da quella verificata')
        result[offset + 3:offset + 6] = bytes([target] * 3)
        expected_changes.update(offset + j for j in (3, 4))
    for offset, ident, xy, script, header, count, objects in SAGES:
        if (original[offset:offset + 3] != bytes((ident, 0xC0, 0))
            or struct.unpack_from('<hh', original, offset + 4) != xy
            or read32(offset + 16) != script
            or original[header] != count
            or read32(header + 4) != ROM_BASE + objects
            or offset != objects + (ident - 1) * 24):
            raise ValueError('Evento del saggio diverso da quello verificato')
        struct.pack_into('<hh', result, offset + 4, -1024, -1024)
        expected_changes.update(range(offset + 4, offset + 8))
    if {i for i, (a, b) in enumerate(zip(original, result)) if a != b} != expected_changes:
        raise ValueError('Differenze inattese: nessuna ROM scritta')
    return bytes(result)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source', type=Path)
    parser.add_argument('output', type=Path, help='Nuovo file da creare; non può già esistere')
    args = parser.parse_args()
    if args.source.resolve() == args.output.resolve():
        raise SystemExit('Sorgente e destinazione devono essere distinte')
    original = args.source.read_bytes()
    result = build(original)
    with args.output.open('xb') as output:
        output.write(result)
    if args.output.read_bytes() != result or args.source.read_bytes() != original:
        raise OSError('Verifica dei file fallita')
    print('ROM creata:', args.output)
    print('SHA-256:', hashlib.sha256(result).hexdigest())
    print('Scouting: 8/8/8, 11/11/11, 42/42/42; saggi nascosti.')
    print('La regola Matrix 8→9 rimane attiva quando prevista dal gioco.')


if __name__ == '__main__':
    main()
