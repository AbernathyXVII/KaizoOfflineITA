"""Run the actual bridge's battle readers in an isolated Lua 5.1 VM.

The stub contains synthetic RAM only: no emulator, save or user file writes.
"""
import ctypes
import os
from pathlib import Path

root = Path(__file__).resolve().parent.parent
source = (root / "mGBA-KaizoBridge.lua").read_text(encoding="utf-8")
marker = "-- Caricare il bridge dopo aver riaperto mGBA"
assert source.count(marker) == 1
prelude = "console = {createBuffer = function() return {print = function() end} end}; emu = {}\n"
cases = r'''
local function run_conditions_tests()
    local in_battle, weather, state1, state2, map_weather = true, 0, 0, 0, 0
    emu.currentFrame = function() return 100 end
    local paddr, eaddr = POLY_LIVE_BATTLE_PLAYER, POLY_LIVE_BATTLE_ENEMY
    local p = {name='PLAYER', level=8, personality=111, hp=41, max_hp=41,
        atk=14, def=14, spa=25, spd=19, spe=23, nature=20, status1=0}
    local e = {name='ENEMY', level=10, personality=222, hp=40, max_hp=40,
        atk=15, def=18, spa=18, spd=38, spe=12, nature=0}
    local values = { [paddr+0x16]=6, [paddr+0x17]=8, [paddr+0x18]=3,
        [paddr+0x19]=6, [paddr+0x1A]=7, [paddr+0x1B]=6 }
    game_reports_active_battle = function() return in_battle end
    read_poly_battle_info = function(addr) if addr == paddr then return p elseif addr == eaddr then return e end end
    u8 = function(addr) return values[addr] or 0 end
    u16 = function(addr) if addr == 0x020003C0 then return weather end return 0 end
    u32 = function(addr)
        if addr == paddr+0x4E or addr == eaddr+0x4E then return state1 end
        if addr == paddr+0x52 or addr == eaddr+0x52 then return state2 end
        if addr == 0x02000F64 or addr == 0x02000F68 then return map_weather end
        return 0
    end
    assert(battle_stage_payload(p, paddr) == '2:-3:1:0:0')
    values[paddr+0x17] = 13
    assert(battle_stage_payload(p, paddr) == '')
    local expected = {[1]='rain', [2]='rain', [8]='sun', [16]='sun',
        [32]='sandstorm', [64]='hail', [128]='snow', [512]='strongwinds', [0]=''}
    for flags, name in pairs(expected) do weather=flags; assert(battle_conditions.weather()==name) end
    weather=4; assert(battle_conditions.weather()==nil)
    weather=0x100; assert(battle_conditions.weather()==nil)
    weather=0x400; assert(battle_conditions.weather()==nil)
    weather=0x208; assert(battle_conditions.weather()==nil) -- conflicting winds and sun
    weather=0x300; assert(battle_conditions.weather()==nil) -- unidentified fog bit
    weather=0x21; assert(battle_conditions.weather()==nil)
    local status_tests = {[0]='', [1]='sleeping', [8]='poison', [128]='poison',
        [16]='burn', [32]='frozen', [64]='paralysis'}
    for bits, name in pairs(status_tests) do state1=bits; state2=0; assert(battle_conditions.status(p,paddr)==name) end
    for bits, name in pairs(status_tests) do
        for turn_count=1,7 do
            state1, state2 = bits, turn_count
            local combined = (name == '' and '' or name .. ':') .. 'confusion'
            assert(battle_conditions.status(p,paddr)==combined)
            assert(battle_conditions.status(e,eaddr)==combined)
        end
    end
    state1, state2 = 8, 0
    assert(battle_conditions.status(p,paddr)=='poison') -- confusion ended
    state1, state2 = 0, 2
    assert(battle_conditions.status(p,paddr)=='confusion') -- primary cured
    state1, state2 = 0, 0
    assert(battle_conditions.status(p,paddr)=='') -- both cleared
    state1, state2 = 0x18, 0
    assert(battle_conditions.status(p,paddr)==nil)
    local other = {name='OTHER', level=8, personality=333, hp=41, max_hp=41,
        atk=14, def=14, spa=25, spd=19, spe=23, nature=20}
    assert(battle_conditions.status(other,paddr)==nil)
    -- I tipi del record Poly sono letti solo per il nemico verificato.
    values[eaddr+0x20], values[eaddr+0x21], values[eaddr+0x22] = 18, 1, 10
    assert(battle_conditions.enemy_types(e,eaddr)=='Dark|Normal')
    values[paddr+0x20], values[paddr+0x21], values[paddr+0x22] = 13, 13, 10
    assert(battle_conditions.live_types(p,paddr)=='Grass')
    assert(battle_conditions.live_types(other,paddr)==nil) -- stale/other player must never supply a move type
    local type_names = {[1]='Normal',[2]='Fighting',[3]='Flying',[4]='Poison',
        [5]='Ground',[6]='Rock',[7]='Bug',[8]='Ghost',[9]='Steel',[11]='Fire',
        [12]='Water',[13]='Grass',[14]='Electric',[15]='Psychic',[16]='Ice',
        [17]='Dragon',[18]='Dark',[19]='Fairy'}
    for id, name in pairs(type_names) do
        values[eaddr+0x20], values[eaddr+0x21] = id, id
        assert(battle_conditions.enemy_types(e,eaddr)==name)
    end
    values[eaddr+0x20], values[eaddr+0x21] = 11, 11
    assert(battle_conditions.enemy_types(e,eaddr)=='Fire')
    values[eaddr+0x20], values[eaddr+0x21] = 7, 6
    assert(battle_conditions.enemy_types(e,eaddr)=='Bug|Rock')
    values[eaddr+0x21] = 10 -- Mystery is not a valid opponent type
    assert(battle_conditions.enemy_types(e,eaddr)==nil)
    values[eaddr+0x21] = 20 -- out of range
    assert(battle_conditions.enemy_types(e,eaddr)==nil)
    values[eaddr+0x21], values[eaddr+0x22] = 6, 13 -- unverified third type
    assert(battle_conditions.enemy_types(e,eaddr)==nil)
    values[eaddr+0x22] = 10
    assert(battle_conditions.enemy_types(other,eaddr)==nil)
    assert(battle_conditions.enemy_types(nil,eaddr)==nil)
    in_battle=false; p.status1=64; state2=1
    assert(battle_conditions.weather()=='')
    assert(battle_conditions.status(p,paddr)=='paralysis')
    assert(battle_conditions.enemy_types(e,eaddr)==nil)
    assert(battle_stage_payload(p,paddr)=='')
    -- Esegui anche la serializzazione reale dello snapshot, usando un file
    -- fittizio in memoria e senza modificare emulatori o filesystem.
    in_battle=true; weather=1; state1=8; state2=1; values[paddr+0x17]=8
    p.species, p.shiny, p.item, p.ability, p.moves = 0, 0, 0, 1, ''
    e.species, e.shiny, e.item, e.ability, e.moves = 0, 0, 0, 1, ''
    resolve_live_parties = function() return p, e, 'test' end
    serialize_next_level_move = function() return '' end
    serialize_level_up_schedule = function() return '' end
    emu.currentFrame = function() return 100 end
    SCRIPT_BUFFER.clear = function() end
    local output = ''
    io.open = function()
        return {write=function(_, line) output=output..line end, close=function() end}
    end
    write_snapshot()
    assert(output:find('playerstages=2:-3:1:0:0\n',1,true))
    assert(output:find('weather=rain\n',1,true))
    assert(output:find('playerstatus=poison:confusion\n',1,true))
    assert(output:find('enemystatus=poison:confusion\n',1,true))
    assert(output:find('enemytypes=Bug|Rock\n',1,true))
    assert(output:find('playertypes=Grass\n',1,true))
    values[paddr+0x20] = 0 -- unavailable player data must not become a guessed type
    output=''; write_snapshot()
    assert(output:find('playertypes=\n',1,true))
    values[paddr+0x20] = 13
    values[eaddr+0x20] = 0 -- partial/transitional record must not leak an old type
    output=''; write_snapshot()
    assert(output:find('enemytypes=\n',1,true))
    values[eaddr+0x20] = 7
    in_battle=false; output=''; write_snapshot()
    assert(output:find('enemytypes=\n',1,true))
    -- Gli overlay precedenti leggono il meteo anche durante l'entrata:
    -- il dato provvisorio e' separato dal nome nel protocollo.
    map_weather=12; in_battle=false; battle_conditions.reset_weather()
    output=''; write_snapshot(); assert(output:find('weather=sun\n',1,true))
    in_battle=true; weather=0; output=''; write_snapshot()
    assert(output:find('weather=sun\n',1,true))
    assert(output:find('weatherpending=1\n',1,true))
    assert(not output:find('weather=sun:pending',1,true))
    weather=8; output=''; write_snapshot()
    assert(output:find('weather=sun\n',1,true))
    assert(not output:find('weatherpending=',1,true))
    battle_conditions.reset_weather(); weather=0; output=''; write_snapshot()
    assert(output:find('weather=\n',1,true))
    assert(not output:find('weatherpending=',1,true))
    print('Actual Lua battle conditions: stages, weather, status, identity and clearing OK')
end
run_conditions_tests()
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
        code = lua.luaL_loadbuffer(state, payload, len(payload), b"battle-conditions")
        if code == 0:
            code = lua.lua_pcall(state, 0, 0, 0)
        if code:
            raise RuntimeError(lua.lua_tolstring(state, -1, None).decode("utf-8", "replace"))
    finally:
        lua.lua_close(state)
