"""Create a ROM copy with levels 8/8/8 on Routes 1, 22 and 2.

The optional Matrix mode is deliberately unchanged: the game's own code can
still increase level 8 to 9 when that mode is active. This tool does not touch
the original ROM, SRAM, save states, emulator configuration or the sages.
"""
from __future__ import annotations

import argparse
import hashlib
import struct
from pathlib import Path

ROM_BASE = 0x08000000
EXPECTED_SHA256 = '4e031b196cf4610e12a86f0c2eec793aaaaf176b08e3c0fc4cf10c179cfd2065'
RECORD_TABLE = 0x08BE7E04 - ROM_BASE
MAP_GROUPS = 0x08DB0D1C - ROM_BASE
ROUTES = (('Route 1', 0x13, 0x002A), ('Route 22', 0x29, 0x003F), ('Route 2', 0x14, 0x002B))


def apply_patch(original: bytes) -> bytes:
    if hashlib.sha256(original).hexdigest() != EXPECTED_SHA256:
        raise ValueError('ROM diversa dalla versione verificata: nessuna modifica applicata')
    read32 = lambda offset: struct.unpack_from('<I', original, offset)[0]
    group = read32(MAP_GROUPS + 3 * 4) - ROM_BASE
    if not 0 <= group < len(original) - 0x100:
        raise ValueError('Tabella dei percorsi non valida')
    result = bytearray(original)
    for index, (name, map_id, layout_id) in enumerate(ROUTES):
        header = read32(group + map_id * 4) - ROM_BASE
        if not 0 <= header < len(original) - 28:
            raise ValueError(f'Header {name} non valido')
        if struct.unpack_from('<H', original, header + 0x12)[0] != layout_id:
            raise ValueError(f'Layout {name} non corrispondente')
        offset = RECORD_TABLE + index * 8
        expected = struct.pack('<HBBBBBB', layout_id, 3, 3, 5, 8, 0, 0)
        if original[offset:offset + 8] != expected:
            raise ValueError(f'Impostazioni {name} diverse dai dati verificati')
        result[offset + 3:offset + 6] = b'\x08\x08\x08'
    return bytes(result)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('original', type=Path)
    parser.add_argument('output', type=Path, help='Nuovo file: non può già esistere')
    args = parser.parse_args()
    if args.original.resolve() == args.output.resolve():
        raise SystemExit('Input e output devono essere distinti')
    result = apply_patch(args.original.read_bytes())
    args.output.parent.mkdir(parents=True, exist_ok=True)
    with args.output.open('xb') as output:
        output.write(result)
    print(f'Copia creata: {args.output}; SHA-256 {hashlib.sha256(result).hexdigest()}')


if __name__ == '__main__':
    main()
