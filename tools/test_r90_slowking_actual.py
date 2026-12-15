"""Compile and execute candidate against real RAM, with no emulator writes."""
from pathlib import Path
import ctypes, os
root=Path(__file__).resolve().parents[3]
candidate=root/'work/kaizo-ironmon-launcher/mGBA-KaizoBridge-R90-schedule-candidate.lua'
rom=root/'outputs/FR and patched ROM/patched_rom-startab-2026-12-05-livelli-senza-saggi.gba'
dump=Path(r'C:/Users/Utente/AppData/Local/KaizoIronmonRunDesk/starter-probe-scelta-1796634152-37668-1.bin')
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
assert(LIVE:match('player=SLOWKING,199,'),'Slowking ID incorrect: '..LIVE)
assert(LIVE:match('learnlevels=5:9:14:19:23:28:32:36:41:45:49:54:58\n'),'Slowking schedule incorrect: '..LIVE)
assert(W==0 and RESETS==0,'game modified during read')
for i=1,16 do for _,cb in ipairs(CB.frame) do cb() end end
assert(LIVE:match('learnlevels=5:9:14:19:23:28:32:36:41:45:49:54:58\n'),'schedule did not persist: '..LIVE)
assert(W==0 and RESETS==0,'game modified during frame')
print('R90 actual Slowking RAM: species 199 and ROM learn levels confirmed, no writes OK')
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
