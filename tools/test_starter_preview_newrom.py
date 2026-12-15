"""Read-only verification of the new-ROM starter reader using captured RAM."""
from pathlib import Path
import ctypes, os

root = Path(__file__).resolve().parents[3]
snippet = (root / 'work/kaizo-ironmon-launcher/StarterPreviewNewRom.lua').read_text(encoding='utf8')
rom = root / 'outputs/FR and patched ROM/patched_rom-startab-2026-12-05-livelli-senza-saggi.gba'
user = Path('C:/Users/Utente/AppData/Local/KaizoIronmonRunDesk/starter-probe-camera-1796559111-36815-1.bin')
isolated = root / 'work/isolated-oak-region.bin'
if not all(p.is_file() for p in (rom, user, isolated)): raise SystemExit('Missing verified capture')

def q(p): return str(p).replace('\\','/').replace("'", "\\'")
pre = "local EWRAM_BASE,EWRAM_SIZE=0x02000000,0x40000\nlocal POLY_TRACKER_LEAD_BASE,POLY_TRACKER_LEAD_SIZE=0x0203FD00,0x300\nfunction unsigned32(x) return x%4294967296 end\nemu={}\n"
cases = r"""
do
 local function readfile(path) local f=assert(io.open(path,'rb')); local s=f:read('*a'); f:close(); return s end
 local rom=readfile(ROM_PATH)
 local dump=readfile(USER_PATH):sub(17)
 local real=dump
 local function read8(addr)
    if addr>=0x02000000 and addr<0x02040000 then return dump:byte(1+addr-0x02000000) end
    if addr>=0x03000000 and addr<0x03008000 then return dump:byte(1+0x40000+addr-0x03000000) end
    if addr>=0x08000000 and addr<0x08000000+#rom then return rom:byte(1+addr-0x08000000) end
    return 0
 end
 u8=read8
 u16=function(a) return u8(a)+256*u8(a+1) end
 u32=function(a) return u16(a)+65536*u16(a+2) end
 game_reports_active_battle=function() return false end
 emu.currentFrame=function() return 36815 end
 emu.readRange=function(_,addr,len) return dump:sub(1+addr-0x02000000,addr-0x02000000+len) end
 assert(starter_preview(nil,nil)=='2:VESPIQUEN','real user RAM')
 assert(starter_preview({},nil)=='','hide with player')
 dump=readfile(ISOLATED_PATH)
 assert(starter_preview(nil,nil)=='2:HERACROSS','real independently simulated run')
 assert(starter_preview(nil,{})=='','hide with enemy')
 dump=real
 local pkt=emu.readRange
 emu.readRange=function(...) return ('X'):rep(POLY_TRACKER_LEAD_SIZE) end
 assert(starter_preview(nil,nil)=='','reject absent OAK')
 emu.readRange=pkt
 assert(starter_preview(nil,nil)=='2:VESPIQUEN','recover after missing packet')
 starter_preview({},nil)
 local raw_u32=u32
 u32=function(a) if a==0x03001D4C then return 1 end return raw_u32(a) end
 assert(starter_preview(nil,nil)=='','reject conflicting seed')
 u32=raw_u32
 local raw_u16=u16
 u16=function(a) if a==0x02006DE0+0x31FC then return 4 end return raw_u16(a) end
 assert(starter_preview(nil,nil)=='','reject impossible selected position')
 u16=raw_u16
 game_reports_active_battle=function() return true end
 assert(starter_preview(nil,nil)=='','hide in battle')
 print('New starter reader: two ROM RAM captures plus stale state, OAK, seed, invalid position and battle checks OK')
end
"""
cases=cases.replace('ROM_PATH',repr(q(rom))).replace('USER_PATH',repr(q(user))).replace('ISOLATED_PATH',repr(q(isolated)))
payload=(pre+snippet+'\n'+cases).encode('utf8')
with os.add_dll_directory(r'C:\Program Files\VideoLAN\VLC'):
 lua=ctypes.CDLL(r'C:\Program Files\VideoLAN\VLC\plugins\lua\liblua_plugin.dll')
 lua.luaL_newstate.restype=ctypes.c_void_p
 lua.luaL_openlibs.argtypes=[ctypes.c_void_p]
 lua.luaL_loadbuffer.argtypes=[ctypes.c_void_p,ctypes.c_char_p,ctypes.c_size_t,ctypes.c_char_p];lua.luaL_loadbuffer.restype=ctypes.c_int
 lua.lua_pcall.argtypes=[ctypes.c_void_p,ctypes.c_int,ctypes.c_int,ctypes.c_int];lua.lua_pcall.restype=ctypes.c_int
 lua.lua_tolstring.argtypes=[ctypes.c_void_p,ctypes.c_int,ctypes.c_void_p];lua.lua_tolstring.restype=ctypes.c_char_p
 lua.lua_close.argtypes=[ctypes.c_void_p]
 state=lua.luaL_newstate();lua.luaL_openlibs(state)
 try:
  status=lua.luaL_loadbuffer(state,payload,len(payload),b'starter-newrom')
  if status==0: status=lua.lua_pcall(state,0,0,0)
  if status: raise RuntimeError(lua.lua_tolstring(state,-1,None).decode('utf8','replace'))
 finally: lua.lua_close(state)
