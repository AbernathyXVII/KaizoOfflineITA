"""Exercise the isolated Lua guard with actual ROM bytes; no ROM is modified."""
from pathlib import Path
import ctypes
import os
root = Path(__file__).resolve().parents[3]
guard = root / 'work/kaizo-ironmon-launcher/RomGuard-20261205.lua'
folder = root / 'outputs/FR and patched ROM'
roms = [folder / x for x in ('Pokemon Fire Red.gba', 'patched_rom-livello8-11-42-senza-saggio.gba',
        'patched_rom-startab-2026-12-05.gba', 'patched_rom-startab-2026-12-05-livelli-senza-saggi.gba')]
def lua_path(p): return str(p).replace('\\', '/')
payload = r'''
local build = assert(loadfile(PATH_GUARD))()
local function check(path, expect)
    local f=assert(io.open(path,'rb')); local data=assert(f:read('*a')); f:close()
    local broken, writes = false, 0
    local function read32(a)
        if broken then error('unreadable ROM') end
        local i=a-0x08000000+1
        local x,y,z,w=data:byte(i,i+3)
        if not w then error('out of ROM') end
        return x+y*256+z*65536+w*16777216
    end
    local g=build(read32)
    assert(g:verified()==expect, 'wrong ROM classification: '..path)
    local ok = g:run(function() writes=writes+1 end)
    assert(ok==expect and writes==(expect and 1 or 0), 'wrong write permission: '..path)
    broken=true
    assert(g:verified()==false)
    ok=g:run(function() writes=writes+1 end)
    assert(not ok and writes==(expect and 1 or 0), 'write after read failure')
    broken=false
    if expect then
        -- Simulate swapping cartridge after the prior successful authorization.
        local newread=function(a) if a==0x0862B8CC then return 0 end return read32(a) end
        local swapped=build(newread)
        ok=swapped:run(function() writes=writes+1 end)
        assert(not ok and writes==1, 'write after signature changed')
    end
end
check(ROM1,false); check(ROM2,false); check(ROM3,true); check(ROM4,true)
print('ROM guard: wrong, old, updated, customized, read errors and changed signatures OK')
'''
prelude = "PATH_GUARD=[[%s]]\n" % lua_path(guard)
for i,p in enumerate(roms,1): prelude += "ROM%d=[[%s]]\n" % (i, lua_path(p))
payload=(prelude+payload).encode('utf-8')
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
        code=lua.luaL_loadbuffer(state,payload,len(payload),b'guard-regression')
        if code==0: code=lua.lua_pcall(state,0,0,0)
        if code: raise RuntimeError(lua.lua_tolstring(state,-1,None).decode('utf-8','replace'))
    finally: lua.lua_close(state)
