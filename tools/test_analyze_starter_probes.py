"""Synthetic checks for the non-mutating starter snapshot analyzer."""
import struct
import tempfile
import unittest
from pathlib import Path

from analyze_starter_probes import EWRAM_BASE, EWRAM_SIZE, IWRAM_BASE, IWRAM_SIZE, SAVE_PTR, STARTER_OFFSET, compare, parse_snapshot


def fixture(path, seed='123', pointer=EWRAM_BASE + 0x4000, triple=(11, 22, 33), extra=b''):
    ewram, iwram = bytearray(EWRAM_SIZE), bytearray(IWRAM_SIZE)
    struct.pack_into('<I', iwram, SAVE_PTR - IWRAM_BASE, pointer)
    offset = pointer - EWRAM_BASE + STARTER_OFFSET
    if 0 <= offset <= EWRAM_SIZE - 14:
        struct.pack_into('<3H', ewram, offset, *triple)
        struct.pack_into('<3H', ewram, offset + 8, 2, 1, 255)
    telemetry = b'\x12\xff\x00' + (f'SEED;{seed}$OAK;1|2|1|255$'.encode() if seed is not None else b'OAK;1|2|1|255$') + extra
    ewram[0x3FD00:0x3FD00 + len(telemetry)] = telemetry
    path.write_bytes(b'STPROBE1\x28\x00' + b'\x00' * 6 + ewram + iwram)


class AnalyzerTest(unittest.TestCase):
    def test_seed_after_nul_and_consistent_data(self):
        with tempfile.TemporaryDirectory() as td:
            data = []
            for i, scene in enumerate(('camera', 'laboratorio', 'scelta')):
                path = Path(td) / f'starter-probe-{scene}-{100 + i}-{10 + i}-1.bin'
                fixture(path, extra=b'\x00SEED;123$')
                data.append(parse_snapshot(path, scene))
            self.assertEqual(data[0]['dati_starter']['ids_u16_offset_0_2_4'], [11, 22, 33])
            self.assertEqual(data[0]['dati_starter']['indici_candidati_u16_offset_8_10_12'], [2, 1, 255])
            self.assertEqual(data[0]['seed_telemetria'], '123')
            self.assertEqual(data[0]['oak_grezzo'], '1|2|1|255')
            self.assertEqual(compare(data)['stato'], 'compatibile, non dimostrato')

    def test_distinct_seed_and_frame_reset_not_treated_as_same_run(self):
        with tempfile.TemporaryDirectory() as td:
            p1 = Path(td) / 'starter-probe-camera-100-100-1.bin'
            p2 = Path(td) / 'starter-probe-laboratorio-101-20-1.bin'
            fixture(p1, seed='123'); fixture(p2, seed='999')
            result = compare([parse_snapshot(p1, 'camera'), parse_snapshot(p2, 'laboratorio')])
            self.assertEqual(result['stato'], 'incompatibile o possibile reset')
            self.assertTrue(any('seed' in reason for reason in result['motivi']))
            self.assertTrue(any('frame' in reason for reason in result['motivi']))

    def test_missing_and_conflicting_seed_and_invalid_pointer(self):
        with tempfile.TemporaryDirectory() as td:
            path = Path(td) / 'starter-probe-camera-100-10-1.bin'
            fixture(path, seed='123', pointer=0, extra=b'\x00SEED;456$')
            data = parse_snapshot(path, 'camera')
            self.assertIsNone(data['dati_starter'])
            self.assertIsNone(data['seed_telemetria'])
            self.assertEqual(data['seed_varianti'], ['123', '456'])
            fixture(path, seed=None)
            self.assertIsNone(parse_snapshot(path, 'camera')['seed_telemetria'])

    def test_bad_snapshot_and_scene_are_rejected(self):
        with tempfile.TemporaryDirectory() as td:
            path = Path(td) / 'starter-probe-camera-100-10-1.bin'
            path.write_bytes(b'STPROBE1')
            with self.assertRaises(ValueError):
                parse_snapshot(path, 'camera')
            fixture(path)
            with self.assertRaises(ValueError):
                parse_snapshot(path, 'scelta')


if __name__ == '__main__':
    unittest.main()
