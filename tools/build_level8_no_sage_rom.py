"""Create the verified ROM variant without touching the original or saves.

Routes 1, 22 and 2 use the level-eight scouting configuration. The two
sage objects are placed outside their maps while preserving event indices.
Matrix's optional level-8-to-9 rule remains the original game's behavior.
"""
from __future__ import annotations

import argparse
import hashlib
import struct
from pathlib import Path
from patch_early_scouting_level8 import apply_patch, RECORD_TABLE, EXPECTED_SHA256

SAGES = (
    (0x0D26C68, 3, (9, 27), 0x0825B107, 0x0D26D3C, 5),
    (0x0D252E4, 10, (23, 19), 0x0825B17D, 0x0D25470, 10),
)

def build(original: bytes) -> bytes:
    result = bytearray(apply_patch(original))
    for offset, ident, xy, script, header, count in SAGES:
        if (result[offset:offset + 3] != bytes((ident, 0xC0, 0))
            or struct.unpack_from('<hh', result, offset + 4) != xy
            or struct.unpack_from('<I', result, offset + 16)[0] != script
            or result[header] != count):
            raise ValueError('Evento del saggio diverso dalla ROM verificata')
        struct.pack_into('<hh', result, offset + 4, -1024, -1024)
    expected = {RECORD_TABLE + 8*i + j for i in range(3) for j in (3, 4)}
    expected.update(offset + 4 + j for offset, *_ in SAGES for j in range(4))
    changed = {i for i, (a, b) in enumerate(zip(original, result)) if a != b}
    if len(original) != len(result) or changed != expected:
        raise ValueError('Modifiche inattese: nessuna ROM scritta')
    return bytes(result)

def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('original', type=Path)
    parser.add_argument('output', type=Path, help='Nuovo file: non può già esistere')
    args = parser.parse_args()
    if args.original.resolve() == args.output.resolve():
        raise SystemExit('Input e output devono essere distinti')
    original = args.original.read_bytes()
    result = build(original)
    if hashlib.sha256(original).hexdigest() != EXPECTED_SHA256:
        raise SystemExit('La ROM originale non corrisponde')
    with args.output.open('xb') as output:
        output.write(result)
    print('Copia creata:', args.output)
    print('SHA-256:', hashlib.sha256(result).hexdigest())
    if hashlib.sha256(args.original.read_bytes()).hexdigest() != EXPECTED_SHA256:
        raise SystemExit('Attenzione: la ROM sorgente è cambiata durante la verifica')

if __name__ == '__main__':
    main()
