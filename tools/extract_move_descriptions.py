"""Extract the supplied Poly ROM's in-game move descriptions.

Usage: python tools/extract_move_descriptions.py ROM.gba MoveDescriptionData.ps1
The output is a new, UTF-8-with-BOM PowerShell array indexed by move ID.
Only descriptions from the validated move table are emitted; this does not
attempt to invent more detailed mechanics than the in-game text supplies.
"""

from __future__ import annotations

import argparse
import hashlib
import struct
from pathlib import Path

ROM_BASE = 0x08000000
MOVE_DATA_BASE = 0x0862C7AC - ROM_BASE
MOVE_DATA_SIZE = 0x48
LAST_MOVE_ID = 934
# Hash of every move record and its pointed-to name/description.  This stays
# the same for ROM copies that only change unrelated encounter/map data.
EXPECTED_MOVE_FINGERPRINT = '448b40b026dd27b94f80af0263c649828402762676deabbced7aedf036371218'


def read_gba_string(rom: bytes, pointer: int) -> bytes:
    offset = pointer - ROM_BASE
    if not 0 <= offset < len(rom):
        raise ValueError(f'Puntatore testo fuori ROM: 0x{pointer:08X}')
    end = rom.find(b'\xff', offset, min(len(rom), offset + 256))
    if end < 0:
        raise ValueError(f'Testo senza terminatore valido: 0x{pointer:08X}')
    return rom[offset:end]


def decode_description(raw: bytes) -> str:
    chars = []
    special = {
        0x00: ' ', 0x1B: 'é', 0x53: 'PK', 0x54: 'MN',
        0x5C: '(', 0x5D: ')', 0xAD: '.', 0xAE: '-',
        0xB4: '’', 0xB8: ',', 0xBA: '/', 0xFE: ' ',
    }
    for code in raw:
        if 0xA1 <= code <= 0xAA:
            chars.append(chr(ord('0') + code - 0xA1))
        elif 0xBB <= code <= 0xD4:
            chars.append(chr(ord('A') + code - 0xBB))
        elif 0xD5 <= code <= 0xEE:
            chars.append(chr(ord('a') + code - 0xD5))
        elif code in special:
            # 0x53 and 0x54 are the PK / MN glyphs, not an instruction to
            # expand the text into a longer description.
            chars.append(special[code])
        else:
            raise ValueError(f'Carattere descrizione non previsto: 0x{code:02X}')
    return ' '.join(''.join(chars).split())


def extract(rom: bytes) -> list[str]:
    digest = hashlib.sha256()
    descriptions = []
    for move_id in range(LAST_MOVE_ID + 1):
        start = MOVE_DATA_BASE + move_id * MOVE_DATA_SIZE
        record = rom[start:start + MOVE_DATA_SIZE]
        if len(record) != MOVE_DATA_SIZE:
            raise ValueError(f'Record mossa {move_id} fuori ROM')
        name_ptr, description_ptr = struct.unpack_from('<II', record)
        name = read_gba_string(rom, name_ptr)
        description = read_gba_string(rom, description_ptr)
        digest.update(record)
        digest.update(name + b'\xff')
        digest.update(description + b'\xff')
        descriptions.append(decode_description(description))
    if digest.hexdigest() != EXPECTED_MOVE_FINGERPRINT:
        raise ValueError('Tabella mosse diversa da quella della ROM Poly verificata')
    return descriptions


def render_powershell(descriptions: list[str]) -> bytes:
    if len(descriptions) != LAST_MOVE_ID + 1:
        raise ValueError('Numero descrizioni non valido')
    lines = [
        '# Descrizioni delle mosse lette dalla ROM Poly; indice = ID mossa.',
        '# Testo in-game, non una spiegazione aggiuntiva delle meccaniche.',
        '$moveDescriptions = @(',
    ]
    for index, text in enumerate(descriptions):
        # Windows PowerShell also treats typographic apostrophes as quoting
        # delimiters inside single-quoted strings. Use double quotes so the
        # ROM's U+2019 glyph remains literal, and escape interpolation syntax.
        escaped = (text.replace('`', '``').replace('$', '`$').replace('"', '`"')
                   .replace('“', '`“').replace('”', '`”'))
        separator = ',' if index < len(descriptions) - 1 else ''
        lines.append('    "' + escaped + '"' + separator)
    lines.append(')')
    return ('\r\n'.join(lines) + '\r\n').encode('utf-8-sig')


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('rom', type=Path)
    parser.add_argument('output', type=Path)
    args = parser.parse_args()
    if args.rom.resolve() == args.output.resolve():
        raise SystemExit('Il file di output deve essere diverso dalla ROM')
    data = render_powershell(extract(args.rom.read_bytes()))
    with args.output.open('xb') as output:
        output.write(data)
    print(f'Estratte {LAST_MOVE_ID + 1} descrizioni in {args.output}')


if __name__ == '__main__':
    main()
