"""Audit the customized StartAB ROM without changing either ROM or saves.

Executes the actual level-selection Thumb routine against synthetic RAM, and
checks byte-for-byte that only requested level fields and sage coordinates
have changed. Sage offsets must be passed explicitly after identifying them.
"""
from __future__ import annotations

import argparse
import ast
import hashlib
import itertools
import struct
from pathlib import Path

HERE = Path(__file__).resolve().parent
TABLE = 0x00BE6754
STARTAB_SHA256 = '21ade3ddc630c6af931423bbb8185a1c33c323e67da64052a276281491425815'
RECORDS = (
    (0x002A, 3, (3, 5, 8), 8),
    (0x003F, 3, (3, 5, 8), 8),
    (0x002B, 3, (3, 5, 8), 8),
    (0x0105, 3, (5, 8, 11), 11),
    (0x004D, 2, (38, 40, 42), 42),
)
SAGES = {
    0x00D255B0: (3, (9, 27), 0x0825A40F),
    0x00D23C2C: (10, (23, 19), 0x0825A485),
}


def load_thumb_interpreter():
    """Reuse the previously audited Thumb interpreter, relocated for this ROM."""
    source = (HERE / 'test_patch_early_scouting_level8.py').read_text(encoding='utf-8')
    module = ast.parse(source)
    node = next(n for n in module.body if isinstance(n, ast.FunctionDef) and n.name == 'run_native')
    text = ast.get_source_segment(source, node)
    assert text and text.count('0x081B55A0') == 1 and text.count('0x02029822') == 1
    text = text.replace('0x081B55A0', '0x081B5444').replace('0x02029822', '0x0202981E')
    scope = {}
    exec(compile(text, str(HERE / 'test_patch_early_scouting_level8.py'), 'exec'), scope)
    return scope['run_native']


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('source', type=Path, help='ROM originale della patch StartAB')
    parser.add_argument('custom', type=Path, help='Nuova copia personalizzata')
    parser.add_argument('--sage-offset', action='append', type=lambda x: int(x, 0), default=[],
                        help='Offset dell’oggetto saggio rilocato, ripetibile')
    args = parser.parse_args()
    source, custom = args.source.read_bytes(), args.custom.read_bytes()
    if hashlib.sha256(source).hexdigest() != STARTAB_SHA256:
        raise ValueError('ROM StartAB sorgente diversa da quella verificata')
    assert len(source) == len(custom) == 0x2000000
    assert source[0x1B5444:0x1B5454] == bytes.fromhex('10 b5 13 4b 1b 78 01 2b 12 d0 03 23 1a 00 02 40')
    allowed = set()
    run_native = load_thumb_interpreter()
    for index, (layout, count, original, fixed) in enumerate(RECORDS):
        offset = TABLE + 8 * index
        assert source[offset:offset+8] == struct.pack('<HB3B2x', layout, count, *original)
        assert custom[offset:offset+8] == struct.pack('<HB3B2x', layout, count, fixed, fixed, fixed)
        allowed.update(offset + j for j in (3, 4))
        actual = custom[offset+3:offset+6]
        for selector, sage, matrix in itertools.product(range(8), (0, 1), (0, 1)):
            # The game's Matrix mode raises level 8 to 9; the patch does not change it.
            expected = 9 if fixed == 8 and matrix else fixed
            observed = run_native(custom, actual, selector, sage, matrix)
            assert observed == expected, (index, selector, sage, matrix, observed, expected)
    for offset in set(args.sage_offset):
        if offset not in SAGES:
            raise ValueError(f'Saggio non riconosciuto: {offset:#x}')
        ident, coords, script = SAGES[offset]
        assert source[offset:offset+3] == bytes((ident, 0xC0, 0))
        assert struct.unpack_from('<hh', source, offset+4) == coords
        assert struct.unpack_from('<I', source, offset+16)[0] == script
        assert struct.unpack_from('<hh', custom, offset+4) == (-1024, -1024)
        assert source[offset:offset+4] == custom[offset:offset+4]
        assert source[offset+8:offset+24] == custom[offset+8:offset+24]
        allowed.update(range(offset+4, offset+8))
    changed = {i for i, (a, b) in enumerate(zip(source, custom)) if a != b}
    assert changed == allowed, f'Differenze inattese: {sorted(changed ^ allowed)}'
    print(f'Verificate 5 configurazioni, {len(args.sage_offset)} saggi e {len(changed)} byte modificati.')
    print('Routine Thumb: 8/11/42 per tutti i selettori; con Matrix il livello 8 diventa 9.')
    print('SHA-256 personalizzata:', hashlib.sha256(custom).hexdigest())
    print('Nessuna prova della mappa visibile o di funzionamento in partita.')


if __name__ == '__main__':
    main()
