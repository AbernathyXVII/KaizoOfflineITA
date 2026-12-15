"""Exercise the one-shot probe with Lua 5.1 and isolated fake RAM/files."""
import ctypes
import os
from pathlib import Path

root = Path(__file__).resolve().parent.parent
source = (root / "mGBA-InvalidSpecies-Probe.lua").read_text(encoding="utf-8")
prelude = r'''
local files, message, writes = {}, '', 0
local prefix='X\\KaizoIronmonRunDesk\\invalid-species-probe-456-123-'
files[prefix..'1.bin']='previous diagnostic'
os.getenv=function() return 'X' end
os.time=function() return 456 end
console={createBuffer=function() return {clear=function() end, print=function(_,s) message=s end} end}
emu={currentFrame=function() return 123 end,
 read8=function(_,a) if a==0x0818F216 then return 0x28 elseif a==0x0818F217 then return 0 end error('unexpected ROM read') end,
 readRange=function(_,a,n)
   if TEST_INCOMPLETE and a==0x02000000 then return 'short' end
   assert((a==0x02000000 and n==0x40000) or (a==0x03000000 and n==0x8000))
   return string.rep('X',n)
 end,
 write8=function() error('unexpected emulator write') end,
 write16=function() error('unexpected emulator write') end,
 write32=function() error('unexpected emulator write') end,
 reset=function() error('unexpected reset') end}
io.open=function(path,mode)
 if mode=='rb' then
   if files[path] then return {close=function() end} end
   return nil
 end
 assert(mode=='wb' and files[path]==nil,'attempted overwrite')
 files[path]=''; writes=writes+1
 return {write=function(self,data) files[path]=files[path]..data; return self end, close=function() end}
end
'''
assertions = r'''
if TEST_INCOMPLETE then
    assert(writes==0 and message:find('Errore diagnostica',1,true))
else
    assert(writes==1 and files[prefix..'1.bin']=='previous diagnostic')
    local saved=files[prefix..'2.bin']
    assert(#saved==16+0x40000+0x8000 and saved:sub(1,8)=='ISPROBE1')
    assert(saved:byte(9)==0x28 and saved:byte(10)==0)
    assert(message:find('Diagnostica acquisita',1,true))
end
'''

with os.add_dll_directory(r"C:\Program Files\VideoLAN\VLC"):
    lua = ctypes.CDLL(r"C:\Program Files\VideoLAN\VLC\plugins\lua\liblua_plugin.dll")
    lua.luaL_newstate.restype = ctypes.c_void_p
    lua.luaL_openlibs.argtypes = [ctypes.c_void_p]
    lua.luaL_loadbuffer.argtypes = [ctypes.c_void_p, ctypes.c_char_p, ctypes.c_size_t, ctypes.c_char_p]
    lua.luaL_loadbuffer.restype = ctypes.c_int
    lua.lua_pcall.argtypes = [ctypes.c_void_p, ctypes.c_int, ctypes.c_int, ctypes.c_int]
    lua.lua_pcall.restype = ctypes.c_int
    lua.lua_tolstring.argtypes = [ctypes.c_void_p, ctypes.c_int, ctypes.c_void_p]
    lua.lua_tolstring.restype = ctypes.c_char_p
    lua.lua_close.argtypes = [ctypes.c_void_p]
    for incomplete in (False, True):
        payload = (f"TEST_INCOMPLETE={'true' if incomplete else 'false'}\n" + prelude + source + assertions).encode()
        state = lua.luaL_newstate()
        try:
            lua.luaL_openlibs(state)
            result = lua.luaL_loadbuffer(state, payload, len(payload), b"invalid-species-probe-test")
            if result == 0:
                result = lua.lua_pcall(state, 0, 0, 0)
            if result:
                raise RuntimeError(lua.lua_tolstring(state, -1, None).decode("utf-8", "replace"))
        finally:
            lua.lua_close(state)
print("Lua 5.1 probe: read-only capture, unique filenames and incomplete read OK")
