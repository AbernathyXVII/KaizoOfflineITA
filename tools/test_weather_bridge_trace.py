"""Exercise the real Lua 5.1 trace without touching emulator or user files."""
import ctypes
import os
from pathlib import Path

source = (Path(__file__).resolve().parent.parent / 'mGBA-Weather-Bridge-Trace.lua').read_text(encoding='utf-8')
prelude = r'''
local frame, flags, battle_weather, current, next_weather = 100, 0, 0, 12, 12
local callbacks_by_name, writes = {}, ''
local bridge = 'version=1\nframe=99\nstatus=active\nplayer=PRIVATE DATA\nweather=sun\n'
os.getenv = function() return 'X:' end
os.time = function() return 111 end
console = {createBuffer=function() return {print=function() end} end}
callbacks = {add=function(_, name, fn) callbacks_by_name[name]=fn end}
emu = {currentFrame=function() return frame end,
    read8=function(_, a) assert(a==0x03006F29); return flags end,
    read16=function(_, a) assert(a==0x020003C0); return battle_weather end,
    read32=function(_, a) if a==0x02000F64 then return current elseif a==0x02000F68 then return next_weather elseif a==0x03006AF4 then return 0x08168415 end error('unexpected read') end}
io.open = function(path, mode)
    if mode=='rb' and path:find('weather%-bridge%-trace') then
        if path:find('%-1%.txt$') then return {close=function() end} end
        return nil
    end
    if mode=='rb' and path:find('vbam%-live%.txt$') then return {read=function() return bridge end, close=function() end} end
    assert(mode=='w' and path:find('%-2%.txt$'))
    return {write=function(_, s) writes=writes..s end, flush=function() end}
end
'''
cases = r'''
assert(writes:find('status=active player=yes weather=sun',1,true))
assert(not writes:find('PRIVATE DATA',1,true))
flags, battle_weather, frame = 2, 0, 105
bridge = 'version=1\nframe=104\nstatus=active\nplayer=PRIVATE DATA\nweather=sun:pending\n'
callbacks_by_name.frame()
assert(writes:find('battle=1 battle_weather=0000',1,true))
assert(writes:find('weather=sun:pending',1,true))
frame, bridge = 120, 'version=1\nframe=119\nstatus=active_no_player\nplayer=\n'
callbacks_by_name.frame()
assert(writes:find('status=active_no_player player=no weather=missing',1,true))
frame = 0; callbacks_by_name.reset()
assert(writes:find('event=reset',1,true))
print('Weather bridge trace: safe read, unique file, transition, partial snapshot and reset OK')
'''
payload = (prelude + source + '\n' + cases).encode('utf-8')
with os.add_dll_directory(r'C:\Program Files\VideoLAN\VLC'):
    lua = ctypes.CDLL(r'C:\Program Files\VideoLAN\VLC\plugins\lua\liblua_plugin.dll')
    lua.luaL_newstate.restype = ctypes.c_void_p
    lua.luaL_openlibs.argtypes = [ctypes.c_void_p]
    lua.luaL_loadbuffer.argtypes = [ctypes.c_void_p, ctypes.c_char_p, ctypes.c_size_t, ctypes.c_char_p]
    lua.luaL_loadbuffer.restype = ctypes.c_int
    lua.lua_pcall.argtypes = [ctypes.c_void_p, ctypes.c_int, ctypes.c_int, ctypes.c_int]
    lua.lua_pcall.restype = ctypes.c_int
    lua.lua_tolstring.argtypes = [ctypes.c_void_p, ctypes.c_int, ctypes.c_void_p]
    lua.lua_tolstring.restype = ctypes.c_char_p
    lua.lua_close.argtypes = [ctypes.c_void_p]
    state = lua.luaL_newstate()
    try:
        lua.luaL_openlibs(state)
        code = lua.luaL_loadbuffer(state, payload, len(payload), b'weather-bridge-trace')
        if code == 0:
            code = lua.lua_pcall(state, 0, 0, 0)
        if code:
            raise RuntimeError(lua.lua_tolstring(state, -1, None).decode('utf-8', 'replace'))
    finally:
        lua.lua_close(state)
