"""Confronta fotografie RAM di tre sonde starter. Non modifica alcun file."""
from __future__ import annotations

import argparse
import json
from pathlib import Path
import re
import struct

EWRAM_BASE, EWRAM_SIZE = 0x02000000, 0x40000
IWRAM_BASE, IWRAM_SIZE = 0x03000000, 0x8000
SAVE_PTR = 0x030055F0
STARTER_OFFSET = 0x31F4
HEADER_LEN = 16
SCENES = ('camera', 'laboratorio', 'scelta')
FILENAME = re.compile(r'^starter-probe-(camera|laboratorio|scelta)-(\d+)-(\d+)-(\d+)\.bin$', re.I)


def parse_snapshot(path: Path, scene: str) -> dict:
    raw = path.read_bytes()
    if len(raw) != HEADER_LEN + EWRAM_SIZE + IWRAM_SIZE or raw[:8] != b'STPROBE1':
        raise ValueError(f'{path}: fotografia RAM incompleta o formato non riconosciuto')
    match = FILENAME.match(path.name)
    if match and match.group(1).lower() != scene:
        raise ValueError(f'{path}: la scena nel nome non corrisponde a {scene}')
    ewram = raw[HEADER_LEN:HEADER_LEN + EWRAM_SIZE]
    iwram = raw[HEADER_LEN + EWRAM_SIZE:]
    pointer = struct.unpack_from('<I', iwram, SAVE_PTR - IWRAM_BASE)[0]
    start = pointer - EWRAM_BASE + STARTER_OFFSET
    entry = None
    warning = None
    if pointer % 4 or pointer < EWRAM_BASE or not 0 <= start <= len(ewram) - 14:
        warning = 'Puntatore SaveBlock1 non valido o dati fuori EWRAM; impossibile leggere la tripletta'
    else:
        block = ewram[start:start + 14]
        entry = {
            'ids_u16_offset_0_2_4': list(struct.unpack_from('<3H', block, 0)),
            'indici_candidati_u16_offset_8_10_12': list(struct.unpack_from('<3H', block, 8)),
            'byte_grezzi_hex': block.hex(' '),
        }
    telemetry = ewram[0x3FD00:].decode('ascii', 'replace')
    def fields(name: str) -> list[str]:
        return list(dict.fromkeys(re.findall(re.escape(name) + r';([^$\x00]*)', telemetry)))
    seed_values, oak_values = fields('SEED'), fields('OAK')
    seed = seed_values[0] if len(seed_values) == 1 else None
    if seed is not None and (not seed.isdigit() or int(seed) > 0xFFFFFFFF):
        seed = None
    oak = oak_values[0] if len(oak_values) == 1 else None
    return {
        'scena': scene, 'file': str(path), 'firma_rom_parziale': raw[8:10].hex(),
        'timestamp_nome': int(match.group(2)) if match else None,
        'frame_nome': int(match.group(3)) if match else None,
        'saveblock1': f'0x{pointer:08X}', 'dati_starter': entry,
        'seed_telemetria': seed, 'seed_varianti': seed_values,
        'oak_grezzo': oak, 'oak_varianti': oak_values, 'avviso': warning,
    }


def compare(snapshots: list[dict]) -> dict:
    if len(snapshots) < 2:
        return {'stato': 'non verificabile', 'motivi': ['Serve almeno un secondo campione.']}
    reasons = []
    mismatch = False
    signatures = {s['firma_rom_parziale'] for s in snapshots}
    if len(signatures) > 1:
        mismatch = True
        reasons.append('Le firme ROM parziali differiscono.')
    seeds = [s['seed_telemetria'] for s in snapshots]
    present_seeds = {seed for seed in seeds if seed is not None}
    if len(present_seeds) > 1:
        mismatch = True
        reasons.append('I seed della telemetria differiscono.')
    if any(seed is None for seed in seeds):
        reasons.append('Almeno un seed e assente o non valido: la correlazione non e verificabile tramite seed.')
    frames = [s['frame_nome'] for s in snapshots]
    timestamps = [s['timestamp_nome'] for s in snapshots]
    if None not in frames and any(a > b for a, b in zip(frames, frames[1:])):
        mismatch = True
        reasons.append('I frame diminuiscono nell ordine camera, laboratorio, scelta: possibile reset.')
    if None not in timestamps and any(a > b for a, b in zip(timestamps, timestamps[1:])):
        mismatch = True
        reasons.append('I timestamp diminuiscono nell ordine delle scene.')
    triples = [s['dati_starter']['ids_u16_offset_0_2_4'] for s in snapshots if s['dati_starter'] is not None]
    if len(triples) != len(snapshots):
        reasons.append('Almeno una tripletta non e leggibile.')
    elif any(triple != triples[0] for triple in triples[1:]):
        reasons.append('Le triplette cambiano tra le scene; non e ancora noto se cio sia normale.')
    else:
        reasons.append('Le triplette coincidono; questo da solo non prova che sia la stessa run.')
    if mismatch:
        state = 'incompatibile o possibile reset'
    elif (len(snapshots) < 3 or any(seed is None for seed in seeds)
          or len(triples) != len(snapshots) or any(t != triples[0] for t in triples[1:])):
        state = 'non verificabile con i dati disponibili'
    else:
        state = 'compatibile, non dimostrato'
    reasons.append('La firma ROM e parziale e il seed puo ripetersi: la stessa run non e dimostrabile solo da questi dati.')
    return {'stato': state, 'motivi': reasons}


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    for scene in SCENES:
        parser.add_argument('--' + scene, type=Path)
    args = parser.parse_args()
    snapshots = [parse_snapshot(getattr(args, scene), scene) for scene in SCENES if getattr(args, scene)]
    if not snapshots:
        parser.error('indica almeno un file con --camera, --laboratorio o --scelta')
    print(json.dumps({'campioni': snapshots, 'confronto': compare(snapshots),
                      'nota': 'ID e indici sono valori grezzi; non indicano ancora specie o posizione confermate.'},
                     ensure_ascii=False, indent=2))


if __name__ == '__main__':
    main()
