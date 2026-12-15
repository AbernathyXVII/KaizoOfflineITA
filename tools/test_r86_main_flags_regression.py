"""Check relocated gMain battle byte against actual ROMs and the Lua reader."""
from pathlib import Path
import ctypes
import os
import re
root = Path(__file__).resolve().parents[3]
folder = root / 'outputs/FR and patched ROM'
old = (folder / 'patched_rom-livello8-11-42-senza-saggio.gba').read_bytes()
new = (folder / 'patched_rom-startab-2026-12-05-livelli-senza-saggi.gba').read_bytes()
# Both builds keep the same code and gMain field offset (+0x439).
assert old[0x592ec:0x592f4] == bytes.fromhex('f0 6a 00 03 39 04 00 00')
assert new[0x592ec:0x592f4] == bytes.fromhex('ec 6a 00 03 39 04 00 00')
source=(root/'work/kaizo-ironmon-launcher/mGBA-KaizoBridge-R86-tutorial-candidate.lua').read_text(encoding='utf-8-sig')
constant=re.search(r'^local POLY_MAIN_FLAGS = 0x[0-9A-Fa-f]+$',source,re.M)
func=re.search(r'local function game_reports_active_battle\(\).*?\nend',source,re.S)
assert constant and func
payload=(r'''
local mem={}; local read_last=nil
local function u8(a) read_last=a; return mem[a] or 0 end
''' + constant.group(0) + '\n' + func.group(0) + r'''
mem[0x03006F25]=2; mem[0x03006F29]=0
assert(game_reports_active_battle(), 'battle not detected when only new byte is set')
assert(read_last==0x03006F25, 'reader still uses the old address')
mem[0x03006F25]=0; mem[0x03006F29]=2
assert(not game_reports_active_battle(), 'old unrelated byte falsely marks battle')
print('R86 relocated gMain: actual ROM code and contradictory bytes OK')
''').encode('utf-8')
with os.add_dll_directory(r'C:\Program Files\VideoLAN\VLC'):
    lua=ctypes.CDLL(r'C:\Program Files\VideoLAN\VLC\plugins\lua\liblua_plugin.dll')
    lua.luaL_newstate.restype=ctypes.c_void_p
    lua.luaL_openlibs.argtypes=[ctypes.c_void_p]
    lua.luaL_loadbuffer.argtypes=[ctypes.c_void_p,ctypes.c_char_p,ctypes.c_size_t,ctypes.c_char_p]; lua.luaL_loadbuffer.restype=ctypes.c_int
    lua.lua_pcall.argtypes=[ctypes.c_void_p,ctypes.c_int,ctypes.c_int,ctypes.c_int]; lua.lua_pcall.restype=ctypes.c_int
    lua.lua_tolstring.argtypes=[ctypes.c_void_p,ctypes.c_int,ctypes.c_void_p]; lua.lua_tolstring.restype=ctypes.c_char_p
    lua.lua_close.argtypes=[ctypes.c_void_p]
    state=lua.luaL_newstate()
    try:
        lua.luaL_openlibs(state)
        code=lua.luaL_loadbuffer(state,payload,len(payload),b'flags-relocation')
        if code==0: code=lua.lua_pcall(state,0,0,0)
        if code: raise RuntimeError(lua.lua_tolstring(state,-1,None).decode('utf-8','replace'))
    finally: lua.lua_close(state)
