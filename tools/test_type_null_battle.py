"""Regression for the actual bridge resolver and Type: Null's ROM colon.

The fixture mirrors the observed Kingambit/Type: Null records using synthetic
RAM and does not access the user's game or save files. Uses VLC's Lua 5.1.
"""
import ctypes
import os
from pathlib import Path

root = Path(__file__).resolve().parent.parent
source = (root / 'mGBA-KaizoBridge.lua').read_text(encoding='utf-8')
marker = '-- Caricare il bridge dopo aver riaperto mGBA'
assert source.count(marker) == 1
prelude = r'''
console = {createBuffer = function() return {print = function() end} end}
emu = {currentFrame = function() return 100 end}
'''
cases = r'''
function test_type_null_fixture()
local memory = {}
u8 = function(a) return memory[a] or 0 end
u16 = function(a) return u8(a) + 256 * u8(a + 1) end
u32 = function(a) return u16(a) + 65536 * u16(a + 2) end
local function w8(a, v) memory[a] = v end
local function w16(a, v) w8(a, v % 256); w8(a + 1, math.floor(v / 256) % 256) end
local function write_record(a, name, level, hp, maxhp, pid)
    for i=0,0x5f do memory[a+i] = 0 end
    for i=0,4 do w16(a + 2*i, 20 + i) end
    for i=0,3 do w16(a + 0x0A + 2*i, i + 1) end
    w16(a + 0x1E, 1); w16(a + 0x28, hp)
    w8(a + 0x2A, level); w16(a + 0x2C, maxhp)
    for i=1,#name do w8(a + 0x2F + i, name:byte(i)) end
    w8(a + 0x30 + #name, 255)
    for i=0,3 do w8(a + 0x4A + i, math.floor(pid / 256^i) % 256) end
end
local function gba(s)
    local result = {}
    for i=1,#s do
        local ch=s:sub(i,i)
        result[#result+1] = string.char(ch == ':' and 0xF0 or ch == ' ' and 0 or ch:byte() - 65 + 0xBB)
    end
    return table.concat(result)
end
local p_name, e_name = gba('KINGAMBIT'), gba('TYPE: NULL')
write_record(POLY_BATTLE_PLAYER_INFO, p_name, 18, 25, 43, 123)
write_record(POLY_LIVE_BATTLE_PLAYER, p_name, 19, 25, 44, 123)
write_record(POLY_BATTLE_ENEMY_INFO, e_name, 14, 60, 60, 456)
write_record(POLY_LIVE_BATTLE_ENEMY, e_name, 14, 60, 60, 456)
decoded_move_base_pp = function() return 10 end
serialized_move = function(move, pp, bonus, slot) return move .. ':' .. pp .. ':10:MOVE:' .. slot end
game_reports_active_battle = function() return true end
first_valid_party = function(bases)
    if bases[1] == POLY_HIGH_BUFFER then return nil end
    return {name='TYPE NULL', level=14, personality=456, hp=60,max_hp=60,
        atk=20,def=21,spe=22,spa=23,spd=24,nature=6,shiny=0,item=0,ability=-1,moves=''}
end
remember_live_ability = function() end
apply_cached_live_ability = function(m) return m end
apply_verified_party_metadata = function(m) return m end
last_player, last_enemy, battle_was_active = nil, nil, true
assert(read_poly_battle_info(POLY_LIVE_BATTLE_ENEMY, true).name == 'TYPE NULL')
for i=1,#e_name do w8(0x50000+i-1, e_name:byte(i)) end
w8(0x50000+#e_name, 255)
assert(decoded_name(0x50000, #e_name+1) == 'TYPE NULL')
assert(buffer_name(string.rep('\0',8) .. e_name .. string.char(255), 0) == 'TYPE NULL')
local player, enemy = resolve_live_parties()
assert(player and player.name == 'KINGAMBIT' and player.level == 19 and player.hp == 25 and player.max_hp == 44)
assert(enemy and enemy.name == 'TYPE NULL' and enemy.level == 14)
assert(not enemy.name:find('[:,;]'))
print('Type: Null battle: both Pokemon recovered, real live decoder and resolver OK')
end
test_type_null_fixture()
'''
payload = (prelude + source.split(marker)[0] + cases).encode('utf-8')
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
        code = lua.luaL_loadbuffer(state, payload, len(payload), b'type-null-battle')
        if code == 0:
            code = lua.lua_pcall(state, 0, 0, 0)
        if code:
            raise RuntimeError(lua.lua_tolstring(state, -1, None).decode('utf-8', 'replace'))
    finally:
        lua.lua_close(state)
