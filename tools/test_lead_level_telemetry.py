from pathlib import Path
import ctypes,os
root=Path.cwd()
source=(root/'work/kaizo-ironmon-launcher/LeadLevelTelemetry.lua').read_text(encoding='utf-8')
dump=Path(r'C:/Users/Utente/AppData/Local/KaizoIronmonRunDesk/starter-probe-scelta-1796634152-37668-1.bin')
pre=r'''
local file=assert(io.open(DUMP_PATH,'rb'));local raw=file:read('*a');file:close()
local bytes=raw:sub(17+0x3FD00,16+0x40000)
local packet=bytes
local factory=(function() MODULE end)()
local state=factory(function() return packet end,function(name) return (name or ''):upper():gsub('[^A-Z0-9]','') end)
local mon={name='SLOWKING',personality=0xC502225A,level=8,hp=26,max_hp=26,atk=14,def=17,spa=26,spd=19,spe=23,nature=18}
'''.replace('DUMP_PATH',repr(str(dump).replace('\\','/'))).replace('MODULE',source)
post=r'''
local want='5:9:14:19:23:28:32:36:41:45:49:54:58'
state.capture(mon);assert(state.get(mon)==want,'real Slowking telemetry was not read')
local function clone(m) local copy={} for k,v in pairs(m) do copy[k]=v end return copy end
local other=clone(mon);other.personality=other.personality+1
assert(state.get(other)==nil,'different Pokemon reused schedule')
local evolved=clone(mon);evolved.name='SLOWBRO';assert(state.get(evolved)==nil,'changed species reused schedule')
local levelup=clone(mon);levelup.level=9;assert(state.get(levelup)==nil,'different level reused stale identity')
local injured=clone(mon);injured.hp=1;assert(state.get(injured)==want,'damage should not discard schedule')
local missing=clone(mon);missing.personality=0;assert(state.get(missing)==nil,'unverified identity accepted')
local original=packet
packet=original:gsub('LEAD_STATS;26|14|17|26|19|23','LEAD_STATS;26|15|17|26|19|23')
local fresh=factory(function() return packet end,function(name) return name end)
fresh.capture(mon);assert(fresh.get(mon)==nil,'other mon stats accepted')
packet=original:gsub('LEAD_LEVEL;8%$','LEAD_LEVEL;9$')
fresh.capture(mon);assert(fresh.get(mon)==nil,'wrong level accepted')
packet=original:gsub('LEAD_MOVE_LVLS;5|9|14|19|23|28|32|36|41|45|49|54|58','LEAD_MOVE_LVLS;5|9|14|19|23|28|32|36|41|45|49|54|200',1)
fresh.capture(mon);assert(fresh.get(mon)==nil,'conflicting or invalid duplicated schedule accepted')
packet=original:gsub('LEAD_MOVE_LVLS;5|9|14|19|23|28|32|36|41|45|49|54|58','LEAD_MOVE_LVLS;5||9',1)
fresh.capture(mon);assert(fresh.get(mon)==nil,'malformed levels accepted')
packet=original;fresh.capture(mon);assert(fresh.get(mon)==want,'fresh accepted real packet')
state.clear();assert(state.get(mon)==nil,'reset did not clear cache')
print('Lead levels: real Slowking, duplicate fields, identities, damage, malformed packet and reset OK')
'''
b=(pre+post).encode()
with os.add_dll_directory(r'C:\Program Files\VideoLAN\VLC'):
 lua=ctypes.CDLL(r'C:\Program Files\VideoLAN\VLC\plugins\lua\liblua_plugin.dll');lua.luaL_newstate.restype=ctypes.c_void_p
 lua.luaL_openlibs.argtypes=[ctypes.c_void_p];lua.luaL_loadbuffer.argtypes=[ctypes.c_void_p,ctypes.c_char_p,ctypes.c_size_t,ctypes.c_char_p];lua.luaL_loadbuffer.restype=ctypes.c_int
 lua.lua_pcall.argtypes=[ctypes.c_void_p,ctypes.c_int,ctypes.c_int,ctypes.c_int];lua.lua_pcall.restype=ctypes.c_int
 lua.lua_tolstring.argtypes=[ctypes.c_void_p,ctypes.c_int,ctypes.c_void_p];lua.lua_tolstring.restype=ctypes.c_char_p;lua.lua_close.argtypes=[ctypes.c_void_p]
 L=lua.luaL_newstate();lua.luaL_openlibs(L)
 try:
  status=lua.luaL_loadbuffer(L,b,len(b),b'lead-levels');status=status or lua.lua_pcall(L,0,0,0)
  if status:raise RuntimeError(lua.lua_tolstring(L,-1,None).decode('utf-8','replace'))
 finally: lua.lua_close(L)
