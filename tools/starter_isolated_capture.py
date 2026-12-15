"""Run an isolated ROM copy in mGBA and look for live starter telemetry.

This never attaches to an existing emulator or uses the user's save files.
It observes only the process it creates. A passing result means the ROM
executed far enough to emit its starter packet, not that saving was tested.
"""
from __future__ import annotations

import argparse
import ctypes
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import time

ROOT = Path(__file__).resolve().parents[3]
WORK = (ROOT / 'work').resolve()
EMULATOR = WORK / 'rom-debug-isolated/mgba-sdl.exe'
OAK = re.compile(rb'OAK;1\|[0-3]\|[0-2]\|255\$')


class MEMORY_BASIC_INFORMATION(ctypes.Structure):
    _fields_ = [('base', ctypes.c_void_p), ('allocation_base', ctypes.c_void_p),
                ('allocation_protection', ctypes.c_uint32), ('padding1', ctypes.c_uint32),
                ('size', ctypes.c_size_t), ('state', ctypes.c_uint32),
                ('protection', ctypes.c_uint32), ('kind', ctypes.c_uint32),
                ('padding2', ctypes.c_uint32)]


def has_starter_packet(process: subprocess.Popen) -> bool:
    kernel = ctypes.WinDLL('kernel32', use_last_error=True)
    kernel.VirtualQueryEx.argtypes = [ctypes.c_void_p, ctypes.c_void_p,
                                    ctypes.POINTER(MEMORY_BASIC_INFORMATION), ctypes.c_size_t]
    kernel.VirtualQueryEx.restype = ctypes.c_size_t
    kernel.ReadProcessMemory.argtypes = [ctypes.c_void_p, ctypes.c_void_p, ctypes.c_void_p,
                                         ctypes.c_size_t, ctypes.POINTER(ctypes.c_size_t)]
    kernel.ReadProcessMemory.restype = ctypes.c_int
    address = 0
    while address < 0x7FFF00000000:
        info = MEMORY_BASIC_INFORMATION()
        if not kernel.VirtualQueryEx(int(process._handle), address, ctypes.byref(info), ctypes.sizeof(info)):
            break
        base = info.base or 0
        size = info.size
        # Committed readable private memory only, limited to 64 MiB/region.
        if info.state == 0x1000 and not info.protection & 0x101 and info.kind == 0x20000 and 0 < size <= 64 * 1024 * 1024:
            buffer = ctypes.create_string_buffer(size)
            read = ctypes.c_size_t()
            if kernel.ReadProcessMemory(int(process._handle), base, buffer, size, ctypes.byref(read)):
                match = OAK.search(buffer.raw[:read.value])
                if match:
                    position = match.start()
                    print('OAK found at allocation offset',hex(position),'size',hex(read.value))
                    print('nearby=',repr(buffer.raw[max(0,position-200):position+800]))
                    Path(r'work/isolated-oak-region.bin').write_bytes(buffer.raw[:read.value])
                    return True
        if not size:
            break
        address = base + size
    return False


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('rom', type=Path)
    args = parser.parse_args()
    source = args.rom.resolve(strict=True)
    if source.suffix.lower() != '.gba' or not source.is_file():
        raise ValueError('ROM GBA non valida')
    if not EMULATOR.is_file():
        raise FileNotFoundError('mGBA SDL isolato non disponibile')
    directory = Path(tempfile.mkdtemp(prefix='mgba-smoke-', dir=WORK)).resolve()
    if directory.parent != WORK or not directory.name.startswith('mgba-smoke-'):
        raise RuntimeError('Directory del test fuori dal workspace')
    proc = None
    try:
        exe = directory / 'mgba-sdl.exe'
        rom = directory / 'isolated.gba'
        shutil.copy2(EMULATOR, exe)
        shutil.copy2(source, rom)
        (directory / 'portable.ini').write_bytes(b'')
        env = os.environ.copy()
        env['SDL_VIDEODRIVER'] = 'dummy'
        env['SDL_AUDIODRIVER'] = 'dummy'
        startup = subprocess.STARTUPINFO()
        startup.dwFlags |= subprocess.STARTF_USESHOWWINDOW
        startup.wShowWindow = 0
        proc = subprocess.Popen([str(exe), str(rom)], cwd=directory, env=env,
                                stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                                startupinfo=startup, creationflags=subprocess.CREATE_NO_WINDOW)
        time.sleep(8)
        if proc.poll() is not None:
            raise RuntimeError(f'mGBA terminato prematuramente: {proc.returncode}')
        if not has_starter_packet(proc):
            raise RuntimeError('Telemetria iniziale non osservata; avvio non verificato')
        print('mGBA isolato: inizializzazione della scelta starter osservata.')
        print('La prova non verifica il salvataggio o il bug raro.')
    finally:
        if proc is not None:
            if proc.poll() is None:
                proc.terminate()
            proc.communicate(timeout=10)
        # Resolve/check again before recursively removing only our new folder.
        checked = directory.resolve(strict=True)
        if checked.parent == WORK and checked.name.startswith('mgba-smoke-'):
            shutil.rmtree(checked)


if __name__ == '__main__':
    main()
