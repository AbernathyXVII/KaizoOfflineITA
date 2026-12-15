"""Verify ROM extraction, representative descriptions, and PS5 encoding."""

from __future__ import annotations

from pathlib import Path
import subprocess

from extract_move_descriptions import (
    EXPECTED_MOVE_FINGERPRINT,
    LAST_MOVE_ID,
    MOVE_DATA_BASE,
    decode_description,
    extract,
    render_powershell,
)

project = Path(__file__).resolve().parent.parent
rom_path = project.parents[1] / 'outputs' / 'FR and patched ROM' / 'patched_rom.gba'
rom = rom_path.read_bytes()
texts = extract(rom)
assert len(texts) == 935 and LAST_MOVE_ID == 934
assert texts[0] == ''
assert texts[1] == 'Pounds the foe with forelegs or tail.'
assert texts[85] == 'A strong electrical attack that may paralyze the foe.'
assert texts[89] == 'A powerful quake that hits all other POKéMON.'
assert texts[435] == 'Zaps all other PKMN with electricity. May paralyze.'
assert texts[672] == 'An attack that changes with Memories.'
assert texts[708] == 'Launches a fiery ball at the target. It may cause a burn.'
assert texts[801] == 'Tackle that breaks barriers. User’s form determines type.'
assert texts[934] == 'G-max Urshifu attack. Ignores Max Guard.'
assert decode_description(bytes((0x53, 0x54))) == 'PKMN'
try:
    decode_description(b'\x99')
except ValueError:
    pass
else:
    raise AssertionError('Unknown game character was silently changed')

# The intended encounter-only ROM edit must not invalidate move extraction.
unrelated = bytearray(rom)
unrelated[0xBE7E07] ^= 0x01
assert extract(bytes(unrelated)) == texts
# In contrast, a modified move record must be detected instead of mislabelled.
wrong_move_table = bytearray(rom)
wrong_move_table[MOVE_DATA_BASE + 0x48 + 8] ^= 0x01
try:
    extract(bytes(wrong_move_table))
except ValueError as exc:
    assert 'Tabella mosse diversa' in str(exc)
else:
    raise AssertionError('Changed move data was accepted')

generated = render_powershell(texts)
assert generated.startswith(b'\xef\xbb\xbf')
data_file = project / 'MoveDescriptionData.ps1'
assert data_file.read_bytes() == generated
assert EXPECTED_MOVE_FINGERPRINT
escaped = str(data_file).replace("'", "''")
command = (
    f". '{escaped}'; "
    "if ($moveDescriptions.Count -ne 935) { throw 'Incorrect count' }; "
    "if ($moveDescriptions[1] -ne 'Pounds the foe with forelegs or tail.') { throw 'Incorrect first move' }; "
    "if ($moveDescriptions[89].IndexOf([char]0x00E9) -lt 0) { throw 'Broken accented character' }; "
    "if ($moveDescriptions[435] -notlike '*PKMN*') { throw 'Broken PKMN glyph' }; "
    "if ($moveDescriptions[801].IndexOf([char]0x2019) -lt 0) { throw 'Broken apostrophe' }; "
    "Write-Output 'PowerShell 5 move descriptions OK'"
)
result = subprocess.run(
    ['powershell.exe', '-NoProfile', '-ExecutionPolicy', 'Bypass', '-Command', command],
    text=True, capture_output=True, check=True,
)
assert 'PowerShell 5 move descriptions OK' in result.stdout
print('ROM descriptions: 935 IDs, fixtures, strict encoding, mismatch and PS5 OK')
