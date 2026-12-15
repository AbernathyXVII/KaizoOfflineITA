"""Compile and execute candidate against real RAM, with no emulator writes."""
from pathlib import Path
import ctypes, os
root=Path(__file__).resolve().parents[3]
candidate=root/'work/kaizo-ironmon-launcher/mGBA-KaizoBridge-R91-history-candidate.lua'
rom=root/'outputs/FR and patched ROM/ROM patchata nuova.gba'
dump=Path(r'C:/Users/Utente/AppData/Local/KaizoIronmonRunDesk/rival-early-1796633338-2503-1-before.bin')
after=Path(r'C:/Users/Utente/AppData/Local/KaizoIronmonRunDesk/rival-early-1796633338-2503-2-rival-477.bin')
history=root/'work/kaizo-ironmon-launcher/history-journal-integration-test.jsonl'
if history.exists(): history.unlink()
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
RAWOPEN=io.open; READBYTES=function(path) local f=assert(RAWOPEN(path,'rb'));local s=f:read('*a');f:close();return s end
local real_open=io.open
io.open=function(path,mode)
 if path:match('run%-history%.jsonl$') then return real_open(HISTORY_PATH,mode) end
 if mode=='w' then
  local f={};function f:write(s) LIVE=LIVE..s end; function f:close() end
  LIVE='';return f
 end
 return nil
end
"""
pre=pre.replace('ROM_PATH',repr(path(rom))).replace('DUMP_PATH',repr(path(dump))).replace('HISTORY_PATH',repr(path(history)))
post = r"""
local function frame() FRAME=FRAME+1;for _,cb in ipairs(CB.frame) do cb() end end
for i=1,16 do frame() end
local function read_history()
 local f=assert(RAWOPEN(HISTORY_PATH,'rb'));local value=f:read('*a');f:close();return value
end
local h=read_history()
assert(h:find('"kind":"run"',1,true),'run not recorded: '..h)
assert(not h:find('"kind":"starter"',1,true),'starter recorded before chosen: '..h)
DUMP=READBYTES(AFTER_PATH):sub(9)
TELEMETRY='RIVAL;477$'
for i=1,35 do frame() end
h=read_history()
assert(h:find('"kind":"starter"',1,true) and h:find('"name":"EELEKTROSS"',1,true),'confirmed starter missing: '..h)
assert(W==0 and RESETS==0,'game modified during journaling')
for _,cb in ipairs(CB.reset) do cb() end
h=read_history()
assert(h:find('"kind":"finish"',1,true) and h:find('"reason":"reset"',1,true),'reset not recorded: '..h)
print('R91 history: real before/after Eelektross RAM, no premature starter, reset, no writes OK')
""".replace('AFTER_PATH',repr(path(after))).replace('HISTORY_PATH',repr(path(history)))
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
