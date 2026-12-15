"""Set fixed scouting levels 11 and 42 in the verified, previously patched ROM."""
from __future__ import annotations

import hashlib
from pathlib import Path

from test_patch_early_scouting_level8 import RECORD_TABLE, run_native

ROOT = Path(__file__).resolve().parents[3]
ROM = ROOT / 'outputs/FR and patched ROM/patched_rom-livello8-senza-saggio.gba'
OUTPUT = ROM.with_name('patched_rom-livello8-11-42-senza-saggio.gba')
EXPECTED = '5a370e9ec60551b93540c620966ad07325e077c570e0ba05f8025a4c65a8a807'


def main() -> None:
    original = ROM.read_bytes()
    if hashlib.sha256(original).hexdigest() != EXPECTED:
        raise ValueError('La copia della ROM non corrisponde alla versione verificata')
    records = ((3, bytes.fromhex('05 01 03 05 08 0b 00 00'), 11),
               (4, bytes.fromhex('4d 00 02 26 28 2a 00 00'), 42))
    result = bytearray(original)
    expected_changes = []
    for index, expected, level in records:
        offset = RECORD_TABLE + index * 8
        if original[offset:offset + 8] != expected:
            raise ValueError('Configurazione della zona non corrispondente')
        result[offset + 3:offset + 6] = bytes([level] * 3)
        expected_changes.extend((offset + 3, offset + 4))
        for selector in range(8):
            for sage in (0, 1):
                for matrix in (0, 1):
                    assert run_native(result, bytes([level] * 3), selector, sage, matrix) == level
    assert [i for i, (a, b) in enumerate(zip(original, result)) if a != b] == expected_changes
    with OUTPUT.open('xb') as output:
        output.write(result)
    assert OUTPUT.read_bytes() == result
    print(f'ROM aggiornata: {OUTPUT}')
    print(f'SHA-256: {hashlib.sha256(result).hexdigest()}')
    print('Routine nativa verificata per tutti i selettori e flag: livelli 11 e 42')


if __name__ == '__main__':
    main()
