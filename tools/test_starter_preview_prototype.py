"""Exercise the actual prototype reader in Lua 5.1 with synthetic memory."""
import ctypes
import os
from pathlib import Path

root = Path(__file__).resolve().parents[1]
source = (root / 'mGBA-KaizoBridge-R83.lua').read_text(encoding='utf-8')
marker = '-- Caricare il bridge dopo aver riaperto mGBA'
assert source.count(marker) == 1
prelude = 'console = {createBuffer=function() return {print=function() end} end}; emu={}\n'
cases = r'''
local function test_preview()
    local mem, ptr, frame, packet = {}, 0x02006DAC, 1630, ''
    local rom_ok, battle = true, false
    u32 = function(addr)
        if addr == 0x080000AC then return rom_ok and 0x45525042 or 0 end
        if addr == 0x030055F0 then return ptr end
        return mem[addr] or 0
    end
    u16 = function(addr) return mem[addr] or 0 end
    local names = {[1]='BULBASAUR', [847]='BARRASKEWDA', [1361]='HOUNDSTONE', [713]='AVALUGG',
        [849]='TOXTRICITY', [836]='BOLTUND', [880]='DRACOZOLT', [29]='NIDORAN'..string.char(0xB6),
        [669]='FLAB'..string.char(0x06)..'B'..string.char(0x06)}
    u8 = function(addr)
        local relative = addr - POLY_SPECIES_INFO_BASE - 0x38
        local id = math.floor(relative / POLY_SPECIES_INFO_SIZE) + 1
        local index = relative % POLY_SPECIES_INFO_SIZE
        local name = names[id] or ''
        local c = name:byte(index + 1)
        if not c then return 0xFF end
        if c >= 65 and c <= 90 then return c - 65 + 0xBB end
        return c
    end
    game_reports_active_battle = function() return battle end
    emu.currentFrame = function() return frame end
    emu.readRange = function() return packet .. string.rep('\0', POLY_TRACKER_LEAD_SIZE - #packet) end
    local function fill(seed, a, b, c, selected, rival, confirmed)
        mem[ptr + 0x3B68], mem[0x03001D50] = seed, seed
        mem[ptr + 0x31F4], mem[ptr + 0x31F6], mem[ptr + 0x31F8] = a, b, c
        mem[ptr + 0x31FC], mem[ptr + 0x31FE], mem[ptr + 0x3200] = selected, rival, confirmed
        packet = '$SEED;'..seed..'$OAK;1|'..rival..'|'..selected..'|'..confirmed..'$MAP;4|1$'
    end
    fill(2247924181,1361,847,713,1,2,255)
    assert(starter_preview(nil,nil)=='1:BARRASKEWDA')
    packet='' -- Poly reuses the telemetry buffer, identity remains verified
    assert(starter_preview(nil,nil)=='1:BARRASKEWDA')
    assert(starter_preview({name='PLAYER'},nil)=='')
    assert(starter_preview(nil,nil)=='') -- cache was invalidated
    fill(2247924181,1361,847,713,1,2,255)
    assert(starter_preview(nil,nil)=='1:BARRASKEWDA')
    mem[ptr+0x3200]=1; assert(starter_preview(nil,nil)=='') -- choice completed
    fill(2693274444,836,849,880,2,0,255)
    assert(starter_preview(nil,nil)=='2:DRACOZOLT')
    fill(3853212955,1361,899,882,0,2,255)
    packet='SEED;3853212955$OAK;1|2|0|255$MAP;4|1$' -- SEED may start packet
    assert(starter_preview(nil,nil)=='0:HOUNDSTONE')
    fill(42,669,29,713,0,2,255)
    assert(starter_preview(nil,nil)=='0:FLABÉBÉ')
    fill(43,669,29,713,1,2,255)
    assert(starter_preview(nil,nil)=='1:NIDORAN♀')
    fill(44,1500,29,713,0,2,255)
    assert(starter_preview(nil,nil)=='') -- unknown/empty ROM name
    ptr=0x02006D88 -- SaveBlock moved
    fill(2693274444,836,849,880,2,0,255)
    assert(starter_preview(nil,nil)=='2:DRACOZOLT')
    mem[0x03001D50]=1; assert(starter_preview(nil,nil)=='') -- mismatched seed
    fill(2693274444,836,849,880,2,0,255); packet=''
    assert(starter_preview(nil,nil)=='') -- stale packet cannot restore confidence
    fill(2693274444,836,849,880,2,0,255); rom_ok=false
    assert(starter_preview(nil,nil)==''); rom_ok=true
    mem[ptr+0x31F4]=0; assert(starter_preview(nil,nil)=='')
    fill(2693274444,836,849,880,2,0,255); battle=true
    assert(starter_preview(nil,nil)==''); battle=false
    packet='$SEED;2693274444$OAK;1|2|2|255$MAP;1|1$'
    assert(starter_preview(nil,nil)=='')
    fill(2693274444,836,849,880,2,0,255)
    assert(starter_preview(nil,nil)=='2:DRACOZOLT')
    frame=1; packet=''; assert(starter_preview(nil,nil)=='') -- reset
    print('Starter reader: verified data, reuse, reset, invalids and dynamic pointer OK')
end
test_preview()
'''
real_data = Path('C:/Users/Utente/AppData/Local/KaizoIronmonRunDesk')
real_rom = root.parent.parent / 'outputs/FR and patched ROM/patched_rom.gba'
camera_cases = [
    ('starter-probe-camera-1796454165-1064-1.bin', 1064, '2:TOXTRICITY'),
    ('starter-probe-camera-1796454367-1969-1.bin', 1969, '0:HOUNDSTONE'),
]
if real_rom.exists() and all((real_data / item[0]).exists() for item in camera_cases):
    def lua_path(path):
        return str(path).replace('\\', '/')
    cases += '\nlocal function test_real_dumps()\n'
    cases += "local f=assert(io.open('" + lua_path(real_rom) + "','rb')); local rom=f:read('*a'); f:close()\n"
    for filename, frame, expected in camera_cases:
        cases += "do local f=assert(io.open('" + lua_path(real_data / filename) + "','rb')); local dump=f:read('*a'); f:close()\n"
        cases += r'''
        u8 = function(addr)
            if addr >= 0x02000000 and addr < 0x02040000 then return dump:byte(17 + addr - 0x02000000) end
            if addr >= 0x03000000 and addr < 0x03008000 then return dump:byte(17 + 0x40000 + addr - 0x03000000) end
            if addr >= 0x08000000 and addr < 0x08000000 + #rom then return rom:byte(1 + addr - 0x08000000) end
            return 0
        end
        u16 = function(addr) return u8(addr) + 256*u8(addr+1) end
        u32 = function(addr) return u16(addr) + 65536*u16(addr+2) end
        game_reports_active_battle = function() return false end
        emu.readRange = function(_, addr, size)
            assert(addr == POLY_TRACKER_LEAD_BASE and size == POLY_TRACKER_LEAD_SIZE)
            return dump:sub(17 + addr - 0x02000000, 16 + addr - 0x02000000 + size)
        end
'''
        cases += f"emu.currentFrame=function() return {frame} end; assert(starter_preview(nil,nil)=='{expected}'); end\n"
    cases += "print('Two actual camera RAM captures: Toxtricity/right and Houndstone/left OK')\nend\ntest_real_dumps()\n"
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
        code = lua.luaL_loadbuffer(state, payload, len(payload), b'starter-preview')
        if code == 0:
            code = lua.lua_pcall(state, 0, 0, 0)
        if code:
            raise RuntimeError(lua.lua_tolstring(state, -1, None).decode('utf-8', 'replace'))
        # Compile the complete Lua main chunk as well, including its callbacks,
        # to catch mGBA/Lua's 200-local limit before handoff.
        full = source.encode('utf-8')
        code = lua.luaL_loadbuffer(state, full, len(full), b'full-bridge')
        if code:
            raise RuntimeError(lua.lua_tolstring(state, -1, None).decode('utf-8', 'replace'))
    finally:
        lua.lua_close(state)
