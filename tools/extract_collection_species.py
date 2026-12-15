"""Extract names from the verified StartAB ROM; no ROM or save is modified."""
from __future__ import annotations

import hashlib
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
ROM = ROOT / 'outputs/FR and patched ROM/patched_rom-startab-2026-12-05-livelli-senza-saggi.gba'
OUT = ROOT / 'work/kaizo-ironmon-launcher/TrackerCollectionsSpecies.json'
EXPECTED = '7458c3e79bc4c1a123ab434d2f3e2919f1c5ab6807b589beaa8979e925d7c57e'
TABLE, STRIDE, OFFSET = 0x64E8A4, 0x110, 0x38
EXTRA = {0: ' ', 6: 'É', 0x1B: 'é', 0xAC: '?', 0xAD: '.', 0xAE: '-',
         0xB3: "'", 0xB4: "'", 0xB5: '♂', 0xB6: '♀', 0xF0: ':'}


def decode(raw: bytes) -> str | None:
    if b'\xff' not in raw:
        return None
    chars = []
    for c in raw.split(b'\xff', 1)[0]:
        if 0xBB <= c <= 0xD4:
            chars.append(chr(ord('A') + c - 0xBB))
        elif 0xD5 <= c <= 0xEE:
            chars.append(chr(ord('a') + c - 0xD5))
        elif 0xA1 <= c <= 0xAA:
            chars.append(chr(ord('0') + c - 0xA1))
        elif c in EXTRA:
            chars.append(EXTRA[c])
        else:
            return None
    name = ''.join(chars).strip()
    return name if name and any(c.isalpha() for c in name) else None


def main() -> None:
    rom = ROM.read_bytes()
    if hashlib.sha256(rom).hexdigest() != EXPECTED:
        raise SystemExit('ROM diversa dalla versione verificata: catalogo non estratto')
    species = []
    for number in range(1, 1573):
        address = TABLE + (number - 1) * STRIDE + OFFSET
        name = decode(rom[address:address + 13])
        if name:
            species.append({'id': number, 'name': name})
    if (len(species) != 1571 or species[0] != {'id': 1, 'name': 'BULBASAUR'}
        or not any(s == {'id': 896, 'name': 'Glastrier'} for s in species)):
        raise SystemExit('Tabella specie inattesa: catalogo non estratto')
    data = {'source': 'ROM StartAB verificata', 'species': species}
    OUT.write_text(json.dumps(data, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    print(f'Estratte {len(species)} specie e forme: {OUT}')


if __name__ == '__main__':
    main()
