"""Compile and execute candidate against real RAM, with no emulator writes."""
from pathlib import Path
import ctypes, os
root=Path(__file__).resolve().parents[3]
candidate=root/'work/kaizo-ironmon-launcher/mGBA-KaizoBridge-species-candidate.lua'
rom=root/'outputs/FR and patched ROM/patched_rom-startab-2026-12-05-livelli-senza-saggi.gba'
dump=Path(r'C:/Users/Utente/AppData/Local/KaizoIronmonRunDesk/ko-newrom-1796560081-79583-1-battle.bin')
def path(p): return str(p).replace('\\','/')
pre = r"""
local function bytes(path) local f=assert(io.open(path,'rb'));local s=f:read('*a');f:close();return s end
ROM=bytes(ROM_PATH); DUMP=bytes(DUMP_PATH):sub(9); W=0; RESETS=0; LIVE=''; CB={}
console={createBuffer=function() return {print=function() end,clear=function() end} end}
callbacks={add=function(_,name,cb) CB[name]=CB[name] or {}; table.insert(CB[name],cb) end}
emu={}
FRAME=2503; TELEMETRY=nil
function emu:currentFrame() return FRAME end
function emu:read8(addr)
 if addr>=0x02000000 and addr<0x02040000 then return DUMP:byte(1+addr-0x02000000) end
 if addr>=0x03000000 and addr<0x03008000 then return DUMP:byte(1+0x40000+addr-0x03000000) end
 if addr>=0x08000000 and addr<0x08000000+#ROM then return ROM:byte(1+addr-0x08000000) end
 return 0
end
function emu:read16(addr) return self:read8(addr)+256*self:read8(addr+1) end
function emu:read32(addr) return self:read16(addr)+65536*self:read16(addr+2) end
function emu:readRange(addr,len)
 if addr==0x0203FD00 and TELEMETRY then return TELEMETRY..string.rep('\0',len-#TELEMETRY) end
 local t={};for i=0,len-1 do t[#t+1]=string.char(self:read8(addr+i)) end;return table.concat(t)
end
function emu:write8() W=W+1 end
function emu:write16() W=W+1 end
function emu:write32() W=W+1 end
function emu:reset() RESETS=RESETS+1 end
io.open=function(path,mode)
 if mode=='w' then
  local f={};function f:write(s) LIVE=LIVE..s end; function f:close() end
  LIVE='';return f
 end
 return nil
end
"""
pre=pre.replace('ROM_PATH',repr(path(rom))).replace('DUMP_PATH',repr(path(dump)))
post = r"""
;(function()
 local addr=0x0202924C
 -- The real capture-copy checksum is transient: repair only the mock dump
 -- so all three readers can be exercised on the same real encrypted record.
 local personality, ot=u32(addr),u32(addr+4)
 local key=bxor(personality,ot)
 local checksum=0
 for offset=0,44,2 do checksum=(checksum+decrypted_u16(addr,offset,key))%65536 end
 local i=addr-0x02000000+0x1C+1
 DUMP=DUMP:sub(1,i-1)..string.char(checksum%256,math.floor(checksum/256)%256)..DUMP:sub(i+2)
 local m=read_mon(addr)
 local c=read_poly_capture_copy(addr)
 local e=emu:readRange(0x02000000,0x40000)
 local b=read_mon_from_buffer(e,0x2924C)
 for key,v in pairs({party=m,copy=c,buffer=b}) do
  assert(v.name=='TAUROS' and v.species==128,key..' species incorrect: '..v.name..' '..tostring(v.species))
  print(key,v.name,v.species,serialize_level_up_schedule(v))
 end
 assert(m and c and b,'Some party readers failed')
 print('Real Tauros party decrypted to species 128 across three readers')
end)()
"""
payload=('do\n'+pre+'\nend\ndo\n'+candidate.read_text(encoding='utf8')+'\n'+post+'\nend').encode('utf8')
with os.add_dll_directory(r'C:\Program Files\VideoLAN\VLC'):
 lua=ctypes.CDLL(r'C:\Program Files\VideoLAN\VLC\plugins\lua\liblua_plugin.dll');lua.luaL_newstate.restype=ctypes.c_void_p
 lua.luaL_openlibs.argtypes=[ctypes.c_void_p];lua.luaL_loadbuffer.argtypes=[ctypes.c_void_p,ctypes.c_char_p,ctypes.c_size_t,ctypes.c_char_p];lua.luaL_loadbuffer.restype=ctypes.c_int
 lua.lua_pcall.argtypes=[ctypes.c_void_p,ctypes.c_int,ctypes.c_int,ctypes.c_int];lua.lua_pcall.restype=ctypes.c_int
 lua.lua_tolstring.argtypes=[ctypes.c_void_p,ctypes.c_int,ctypes.c_void_p];lua.lua_tolstring.restype=ctypes.c_char_p;lua.lua_close.argtypes=[ctypes.c_void_p]
 state=lua.luaL_newstate();lua.luaL_openlibs(state)
 try:
  status=lua.luaL_loadbuffer(state,payload,len(payload),b'full-R86')
  if status==0: status=lua.lua_pcall(state,0,0,0)
  if status: raise RuntimeError(lua.lua_tolstring(state,-1,None).decode('utf8','replace'))
 finally: lua.lua_close(state)
