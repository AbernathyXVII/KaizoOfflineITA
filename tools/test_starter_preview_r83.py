"""Exercise R83's reader with Glastrier and inconsistent OAK telemetry."""
from pathlib import Path
import ctypes
import os

root = Path(__file__).resolve().parents[1]
source = (root / 'mGBA-KaizoBridge-R83.lua').read_text(encoding='utf-8')
marker = '-- Caricare il bridge dopo aver riaperto mGBA'
assert source.count(marker) == 1
prelude = 'console={createBuffer=function() return {print=function() end} end}; emu={}\n'
cases = r'''
do
    local mem, ptr, frame, packet = {}, 0x02006DF0, 100, ''
    local names = {[1]='BULBASAUR', [847]='BARRASKEWDA', [898]='CALYREX',
        [897]='SPECTRIER', [896]='GLASTRIER'}
    u8 = function(addr)
        local relative=addr-POLY_SPECIES_INFO_BASE-0x38
        local id=math.floor(relative/POLY_SPECIES_INFO_SIZE)+1
        local index=relative%POLY_SPECIES_INFO_SIZE
        local c=(names[id] or ''):byte(index+1)
        if not c then return 0xFF end
        return c-65+0xBB
    end
    u16 = function(addr) return mem[addr] or 0 end
    u32 = function(addr)
        if addr==0x080000AC then return 0x45525042 end
        if addr==0x030055F0 then return ptr end
        return mem[addr] or 0
    end
    game_reports_active_battle=function() return false end
    emu.currentFrame=function() return frame end
    emu.readRange=function() return packet..string.rep('\0',POLY_TRACKER_LEAD_SIZE-#packet) end
    local function fill(rival, telemetry_rival)
        local seed=12345678
        mem[ptr+0x3B68]=seed; mem[0x03001D50]=seed
        mem[ptr+0x31F4]=898; mem[ptr+0x31F6]=897; mem[ptr+0x31F8]=896
        mem[ptr+0x31FC]=2; mem[ptr+0x31FE]=rival; mem[ptr+0x3200]=255
        packet='$SEED;'..seed..'$OAK;1|'..telemetry_rival..'|2|255$MAP;4|1$'
    end
    fill(3,3)
    assert(starter_preview(nil,nil)=='2:GLASTRIER', 'valid legendary selection')
    starter_preview({},nil) -- reset previous valid cache
    fill(3,2)
    assert(starter_preview(nil,nil)=='', 'conflicting OAK field must be rejected')
    fill(4,4)
    assert(starter_preview(nil,nil)=='', 'unknown value 4 must be rejected')
    fill(2,2)
    assert(starter_preview(nil,nil)=='2:GLASTRIER', 'ordinary prior selection')
    print('Synthetic: legendary, OAK mismatch, invalid value and prior case OK')
end
'''

real_dump = Path('C:/Users/Utente/AppData/Local/KaizoIronmonRunDesk/starter-probe-scelta-1796454894-24291-1.bin')
real_rom = root.parent.parent / 'outputs/FR and patched ROM/patched_rom.gba'
if real_dump.exists() and real_rom.exists():
    def lua_path(path):
        return str(path).replace('\\', '/')
    cases += "\ndo local f=assert(io.open('" + lua_path(real_rom) + "','rb')); local rom=f:read('*a'); f:close()\n"
    cases += "local f=assert(io.open('" + lua_path(real_dump) + "','rb')); local dump=f:read('*a'); f:close()\n"
    cases += r'''
    u8=function(addr)
        if addr>=0x02000000 and addr<0x02040000 then return dump:byte(17+addr-0x02000000) end
        if addr>=0x03000000 and addr<0x03008000 then return dump:byte(17+0x40000+addr-0x03000000) end
        if addr>=0x08000000 and addr<0x08000000+#rom then return rom:byte(1+addr-0x08000000) end
        return 0
    end
    u16=function(addr) return u8(addr)+256*u8(addr+1) end
    u32=function(addr) return u16(addr)+65536*u16(addr+2) end
    game_reports_active_battle=function() return false end
    emu.currentFrame=function() return 24291 end
    emu.readRange=function(_,addr,size)
        return dump:sub(17+addr-0x02000000,16+addr-0x02000000+size)
    end
    assert(starter_preview(nil,nil)=='2:GLASTRIER', 'actual Glastrier RAM dump')
    print('Real Glastrier RAM capture: RIGHT / GLASTRIER OK')
end
'''
else:
    print('Real Glastrier dump unavailable; synthetic test only')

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
        code = lua.luaL_loadbuffer(state, payload, len(payload), b'glastrier-regression')
        if code == 0:
            code = lua.lua_pcall(state, 0, 0, 0)
        if code:
            raise RuntimeError(lua.lua_tolstring(state, -1, None).decode('utf-8', 'replace'))
        full = source.encode('utf-8')
        code = lua.luaL_loadbuffer(state, full, len(full), b'full-bridge-r83')
        if code:
            raise RuntimeError(lua.lua_tolstring(state, -1, None).decode('utf-8', 'replace'))
    finally:
        lua.lua_close(state)
