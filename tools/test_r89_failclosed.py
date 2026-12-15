"""Compile and execute candidate against real RAM, with no emulator writes."""
from pathlib import Path
import ctypes, os
root=Path(__file__).resolve().parents[3]
candidate=root/'work/kaizo-ironmon-launcher/mGBA-KaizoBridge-R89-early-rival-candidate.lua'
rom=root/'outputs/FR and patched ROM/patched_rom-startab-2026-12-05-livelli-senza-saggi.gba'
dump=Path(r'C:/Users/Utente/AppData/Local/KaizoIronmonRunDesk/starter-probe-camera-1796559111-36815-1.bin')
def path(p): return str(p).replace('\\','/')
pre = r"""
local function bytes(path) local f=assert(io.open(path,'rb'));local s=f:read('*a');f:close();return s end
ROM=bytes(ROM_PATH); DUMP=bytes(DUMP_PATH):sub(17); W=0; RESETS=0; LIVE=''; CB={}
console={createBuffer=function() return {print=function() end,clear=function() end} end}
callbacks={add=function(_,name,cb) CB[name]=CB[name] or {}; table.insert(CB[name],cb) end}
emu={}
function emu:currentFrame() return 36815 end
function emu:read8(addr)
 if addr>=0x02000000 and addr<0x02040000 then return DUMP:byte(1+addr-0x02000000) end
 if addr>=0x03000000 and addr<0x03008000 then return DUMP:byte(1+0x40000+addr-0x03000000) end
 if addr>=0x08000000 and addr<0x08000000+#ROM then return ROM:byte(1+addr-0x08000000) end
 return 0
end
function emu:read16(addr) return self:read8(addr)+256*self:read8(addr+1) end
function emu:read32(addr) return self:read16(addr)+65536*self:read16(addr+2) end
function emu:readRange(addr,len)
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
assert(LIVE:match('starterpreview=2:VESPIQUEN'),'live output did not contain confirmed starter: '..LIVE)
assert(LIVE:match('status=active_no_player'),'starter was hidden by invalid player: '..LIVE)
assert(W==0 and RESETS==0,'startup wrote RAM or reset emulator')
for i=1,30 do for _,cb in ipairs(CB.frame) do cb() end end
assert(W==0 and RESETS==0,'frame wrote RAM or reset emulator')
assert(LIVE:match('starterpreview=2:VESPIQUEN'),'starter missing after frames: '..LIVE)
do
 local old_open, old_remove, old_read32 = io.open, os.remove, emu.read32
 local request = false
 io.open=function(path,mode)
  if mode=='r' and request and path:match('reset%-request%.txt$') then
   return {close=function() end}
  end
  return old_open(path,mode)
 end
 os.remove=function(path) request=false; return true end
 request=true; for _,cb in ipairs(CB.frame) do cb() end; assert(RESETS==1,'valid ROM reset request failed')
 emu.read32=function(self,addr) if addr==0x0862B8CC then return 0 end return old_read32(self,addr) end
 request=true; for _,cb in ipairs(CB.frame) do cb() end; assert(RESETS==1,'wrong ROM permitted reset')
 assert(W==0,'RAM modified after reset request')
 assert(LIVE:match('status=read_error') and LIVE:match('ROM non riconosciuta'), 'wrong ROM not clearly reported: '..LIVE)
 assert(LIVE:match('player=\n') and LIVE:match('enemy=\n') and LIVE:match('starterpreview=\n'), 'wrong ROM leaked previous data: '..LIVE)
 assert(not LIVE:match('VESPIQUEN'), 'old preview leaked after ROM swap')
 local old_read8=emu.read8
 local bad_reads=0
 emu.read8=function(self,addr) if addr<0x08000000 then bad_reads=bad_reads+1 end; return old_read8(self,addr) end
 for i=1,30 do for _,cb in ipairs(CB.frame) do cb() end end
 assert(bad_reads==0,'incompatible ROM caused unverified RAM reads: '..bad_reads)
 emu.read8=old_read8; emu.read32=old_read32
 for i=1,30 do for _,cb in ipairs(CB.frame) do cb() end end
 assert(LIVE:match('starterpreview=2:VESPIQUEN'), 'supported ROM did not recover: '..LIVE)
 io.open,os.remove,emu.read32=old_open,old_remove,old_read32
end
print('R86 fail-closed: startup and live preview, incompatible ROM blanks data and avoids RAM, guarded reset, recovery OK')
"""
payload=('do\n'+pre+'\nend\ndo\n'+candidate.read_text(encoding='utf8')+'\nend\n'+post).encode('utf8')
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
