"""Regression check of the actual Lua enemy resolver, with fake RAM records.

Requires the Lua 5.1 DLL supplied with VLC. No game state is read or written.
"""
import ctypes
import os
from pathlib import Path

root = Path(__file__).resolve().parent.parent
source = (root / "mGBA-KaizoBridge.lua").read_text(encoding="utf-8")
marker = '-- Caricare il bridge dopo aver riaperto mGBA'
assert source.count(marker) == 1

# Run the real bridge functions with stubbed memory sources; loading this
# prefix does not register callbacks, reset the emulator, or write any files.
prelude = r'''
console = {createBuffer = function() return {print = function() end} end}
emu = {currentFrame = function() return 100 end}
'''
cases = r'''
local function mon(name, level, pid)
    return { name=name, level=level, personality=pid, species=0,
        hp=30, max_hp=30, atk=20, def=15, spe=18, spa=13, spd=17,
        nature=0, ability=1, shiny=0, item=0,
        moves='1:10:10:A:0;2:10:10:B:1;3:10:10:C:2;4:10:10:D:3' }
end
local player = mon('CALYREX', 16, 101)
local party_enemy = mon('ROWLET', 10, 202)
local live_enemy = mon('BRUXISH', 11, 303)
local compat_enemy = mon('BRUXISH', 11, 303)
local live_player = mon('CALYREX', 16, 101)
first_valid_party = function(bases)
    if bases[1] == POLY_HIGH_BUFFER then return player end
    return party_enemy
end
game_reports_active_battle = function() return true end
read_poly_battle_info = function(address)
    if address == POLY_LIVE_BATTLE_PLAYER then return live_player end
    if address == POLY_LIVE_BATTLE_ENEMY then return live_enemy end
    if address == POLY_BATTLE_PLAYER_INFO then return live_player end
    if address == POLY_BATTLE_ENEMY_INFO then return compat_enemy end
end
remember_live_ability = function() end
apply_cached_live_ability = function(m) return m end
apply_verified_party_metadata = function(m) return m end
local function run(expected)
    last_player, last_enemy = nil, nil
    battle_was_active, captured_enemy_guard = true, nil
    local _, enemy = resolve_live_parties()
    assert(enemy and enemy.name == expected, expected .. ' versus ' .. (enemy and enemy.name or 'nil'))
end
run('BRUXISH')
compat_enemy.personality = 999
run('ROWLET')
compat_enemy.personality = 303
live_player.personality = 999
live_player.atk = 99
run('ROWLET')
live_player.personality = 101
live_player.atk = 20
live_enemy.hp = 0
run('ROWLET')
print('Actual Lua enemy resolver: 4 regression cases passed')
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
        code = lua.luaL_loadbuffer(state, payload, len(payload), b"enemy-regression")
        if code == 0:
            code = lua.lua_pcall(state, 0, 0, 0)
        if code:
            raise RuntimeError(lua.lua_tolstring(state, -1, None).decode("utf-8", "replace"))
    finally:
        lua.lua_close(state)
