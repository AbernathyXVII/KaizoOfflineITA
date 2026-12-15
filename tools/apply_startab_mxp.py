"""Apply an MXP1 ROM patch to a new file without changing the source ROM.

The official StartAB emulator's MXP reader checks the base size and CRC32,
copies the base into the output, fills any additional space with 0xFF, then
copies the data in each offset/length hunk into that output.
"""
from __future__ import annotations

import argparse
import hashlib
import struct
import zlib
from pathlib import Path

HEADER = struct.Struct('<4s7I')
HUNK = struct.Struct('<2I')
MAX_OUTPUT = 32 * 1024 * 1024


def apply_mxp(base: bytes, patch: bytes) -> bytes:
    if len(patch) < HEADER.size:
        raise ValueError('Intestazione MXP incompleta')
    magic, version, expected_crc, source_size, target_size, count, _, _ = HEADER.unpack_from(patch)
    if magic != b'MXP1' or version != 1:
        raise ValueError('Formato o versione MXP non supportati')
    if len(base) != source_size or zlib.crc32(base) != expected_crc:
        raise ValueError('Dimensione o CRC della ROM originale non corrispondenti')
    if not 0 < target_size <= MAX_OUTPUT:
        raise ValueError('Dimensione della ROM risultante non valida')
    if count > (len(patch) - HEADER.size) // HUNK.size:
        raise ValueError('Numero di blocchi MXP non valido')
    # Match the official reader for an output longer than the source.
    result = bytearray(base[:target_size])
    if len(result) < target_size:
        result.extend(b'\xff' * (target_size - len(result)))
    cursor = HEADER.size
    for _ in range(count):
        if cursor + HUNK.size > len(patch):
            raise ValueError('Intestazione del blocco MXP incompleta')
        offset, size = HUNK.unpack_from(patch, cursor)
        cursor += HUNK.size
        if size > len(patch) - cursor or offset > target_size or size > target_size - offset:
            raise ValueError('Dati del blocco MXP troncati o fuori dalla ROM')
        result[offset:offset + size] = patch[cursor:cursor + size]
        cursor += size
    if cursor != len(patch):
        raise ValueError('Dati inattesi dopo i blocchi MXP')
    return bytes(result)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('base', type=Path)
    parser.add_argument('patch', type=Path)
    parser.add_argument('output', type=Path, help='Nuovo file da creare; non può già esistere')
    args = parser.parse_args()
    if args.output.resolve() in (args.base.resolve(), args.patch.resolve()):
        raise SystemExit('Il file di destinazione deve essere diverso da ROM e patch')
    output = apply_mxp(args.base.read_bytes(), args.patch.read_bytes())
    with args.output.open('xb') as f:
        f.write(output)
    if args.output.read_bytes() != output:
        raise OSError('Verifica del file risultante fallita')
    print(f'ROM creata: {args.output}')
    print(f'Dimensione: {len(output)} byte')
    print(f'SHA-256: {hashlib.sha256(output).hexdigest()}')


if __name__ == '__main__':
    main()
