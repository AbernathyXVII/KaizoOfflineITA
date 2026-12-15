"""Check a non-destructive ROM-copy experiment hiding Poly's sage objects.

This experiment relocates only the sages' coordinates, preserving object array
indices and IDs. It does not modify the input ROM or any save. It is a static
audit, not proof of runtime behavior or compatibility with old save states.
"""
from pathlib import Path
import hashlib
import struct

source = Path(__file__).resolve().parents[3] / "outputs/FR and patched ROM/patched_rom.gba"
rom = source.read_bytes()
assert hashlib.sha256(rom).hexdigest().upper() == "4E031B196CF4610E12A86F0C2EEC793AAAAF176B08E3C0FC4CF10C179CFD2065"
patched = bytearray(rom)
sages = (
    (0x0D26C68, 3, (9, 27), 0x0825B107, 0x0D26D3C, 5),
    (0x0D252E4, 10, (23, 19), 0x0825B17D, 0x0D25470, 10),
)
changed = set()
for offset, ident, original_xy, script, header, count in sages:
    assert patched[offset:offset + 3] == bytes((ident, 0xC0, 0))
    assert struct.unpack_from('<hh', patched, offset + 4) == original_xy
    assert struct.unpack_from('<I', patched, offset + 16)[0] == script
    assert patched[header] == count
    struct.pack_into('<hh', patched, offset + 4, -1024, -1024)
    changed.update(range(offset + 4, offset + 8))
assert all(a == c or i in changed for i, (a, c) in enumerate(zip(rom, patched)))
for offset, ident, original_xy, script, header, count in sages:
    assert struct.unpack_from('<hh', patched, offset + 4) == (-1024, -1024)
    assert patched[header] == count and patched[offset] == ident
    assert patched[offset + 8:offset + 24] == rom[offset + 8:offset + 24]
prototype_dir = Path(__file__).resolve().parents[2] / 'sage-prototype'
prototype_dir.mkdir(exist_ok=True)
prototype = prototype_dir / 'sage-relocated-prototype.gba'
if prototype.exists():
    assert prototype.read_bytes() == patched, 'Prototype already exists with different content'
else:
    with prototype.open('xb') as output:
        output.write(patched)
assert source.read_bytes() == rom
print('Isolated prototype:', prototype)
print('Static check: only sage coordinates changed; event counts, IDs and scripts preserved')
