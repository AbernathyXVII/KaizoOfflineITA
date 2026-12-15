"""Exercise the bridge's map and battle weather readers in Lua 5.1."""
import ctypes
import os
from pathlib import Path

root = Path(__file__).resolve().parent.parent
source = (root / "mGBA-KaizoBridge.lua").read_text(encoding="utf-8")
marker = "-- Caricare il bridge dopo aver riaperto mGBA"
assert source.count(marker) == 1
prelude = "console = {createBuffer = function() return {print = function() end} end}; emu = {}\n"
cases = r'''
local current, next_weather, battle, flags, frame = 0, 0, false, 0, 0
emu.currentFrame = function() return frame end
game_reports_active_battle = function() return battle end
u32 = function(addr)
    if addr == 0x02000F64 then return current end
    if addr == 0x02000F68 then return next_weather end
    error('unexpected 32-bit read')
end
u16 = function(addr)
    assert(addr == 0x020003C0)
    return flags
end
assert(battle_conditions.weather() == '')
current, next_weather = 3, 3
assert(battle_conditions.weather() == 'rain')
current, next_weather = 4, 4
assert(battle_conditions.weather() == 'snow')
current, next_weather = 12, 12
assert(battle_conditions.weather() == 'sun') -- intense sun / drought
current, next_weather = 12, 3
assert(battle_conditions.weather() == nil) -- weather transition is not settled
current, next_weather = 3, 4
assert(battle_conditions.weather() == nil)
current, next_weather = 2, 2
assert(battle_conditions.weather() == nil)
current, next_weather = 3, 3
battle, flags = true, 0
assert(battle_conditions.weather() == 'rain:pending')
current, next_weather = 12, 12
assert(battle_conditions.weather() == '') -- changing map invalidates pending rain
flags = 8
assert(battle_conditions.weather() == 'sun') -- independently active battle sun
flags = 64
assert(battle_conditions.weather() == 'hail')
-- Real trace: sun is cleared for 501 frames after a visible battle entry.
battle, current, next_weather, flags, frame = false, 12, 12, 0, 1000
assert(battle_conditions.weather() == 'sun')
battle, flags, frame = true, 8, 1001
assert(battle_conditions.weather() == 'sun')
flags, frame = 0, 1022
assert(battle_conditions.weather() == 'sun:pending')
frame = 1522
assert(battle_conditions.weather() == 'sun:pending')
flags, frame = 8, 1523
assert(battle_conditions.weather() == 'sun')
-- Never carry pending weather indefinitely or across resets/new battles.
flags, frame = 0, 1601
assert(battle_conditions.weather() == '')
battle_conditions.reset_weather()
frame = 10
assert(battle_conditions.weather() == '') -- loaded/reset mid-battle
battle, frame = false, 20
assert(battle_conditions.weather() == 'sun')
battle, flags, frame = true, 1, 21
assert(battle_conditions.weather() == 'rain') -- battle weather overrides map
flags, frame = 0, 22
assert(battle_conditions.weather() == '') -- no stale sun after different weather
battle, frame = false, 23
assert(battle_conditions.weather() == 'sun')
battle, frame = true, 24
assert(battle_conditions.weather() == 'sun:pending')
frame = 1 -- emulator frame counter rolled back
assert(battle_conditions.weather() == '')
print('Map and battle weather: recorded transition, expiry, reset and isolation OK')
'''
payload = (prelude + source.split(marker)[0] + cases).encode("utf-8")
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
    state = lua.luaL_newstate()
    try:
        lua.luaL_openlibs(state)
        code = lua.luaL_loadbuffer(state, payload, len(payload), b"field-weather")
        if code == 0:
            code = lua.lua_pcall(state, 0, 0, 0)
        if code:
            raise RuntimeError(lua.lua_tolstring(state, -1, None).decode("utf-8", "replace"))
    finally:
        lua.lua_close(state)
