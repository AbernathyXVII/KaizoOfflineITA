from pathlib import Path
import ctypes, os
root=Path(__file__).resolve().parents[3]
source=(root/'outputs/mGBA-Rival-Early-Trace.lua').read_text(encoding='utf-8-sig')
rom=root/'outputs/FR and patched ROM/patched_rom-startab-2026-12-05-livelli-senza-saggi.gba'
rompath=str(rom).replace('\\','/')
pre=r'''
local file=assert(io.open(ROM_PATH,'rb'));local rom=file:read('*a');file:close()
RAM={};WRITE=0;RESET=0;FRAME=0;FILES={};CALLBACKS={};ROMOK=true
io.open=function(path,mode) local f={};function f:write(...) for _,s in ipairs({...}) do FILES[path]=(FILES[path] or '')..s end end;function f:close() end;function f:flush() end;return f end
console={createBuffer=function() return {print=function() end} end}
callbacks={add=function(_,name,cb) CALLBACKS[name]=cb end}
emu={}
function emu:currentFrame() return FRAME end
function emu:read8(a)
 if a>=0x08000000 then if not ROMOK and a==0x080000AC then return 0 end return rom:byte(1+a-0x08000000) or 0 end
 return RAM[a] or 0
end
function emu:read16(a) return self:read8(a)+256*self:read8(a+1) end
function emu:read32(a) return self:read16(a)+65536*self:read16(a+2) end
function emu:readRange(a,n) if a==0x0203FD00 then return TELEMETRY..string.rep('\0',n-#TELEMETRY) end return string.rep('\0',n) end
TELEMETRY=''
function emu:write8() WRITE=WRITE+1 end
function emu:write16() WRITE=WRITE+1 end
function emu:write32() WRITE=WRITE+1 end
function emu:reset() RESET=RESET+1 end
function set16(a,v) RAM[a]=v%256;RAM[a+1]=math.floor(v/256)%256 end
function set32(a,v) set16(a,v%65536);set16(a+2,math.floor(v/65536)) end
'''.replace('ROM_PATH',repr(rompath))
post=r'''
local ptr=0x02006DE0;set32(0x030055EC,ptr);set32(ptr+0x3B68,1234);set32(0x03001D4C,1234);set16(ptr+0x3200,255)
TELEMETRY='OAK;1|1|0|255$SEED;1234$MAP;4|1$';FRAME=1;CALLBACKS.frame()
set16(ptr+0x3200,0);TELEMETRY='RIVAL;411$';FRAME=2;CALLBACKS.frame()
local before,after=false,false
for path,data in pairs(FILES) do
 if path:match('before%.bin$') then before=true;assert(#data==8+0x40000+0x8000) end
 if path:match('rival%-411%.bin$') then after=true;assert(#data==8+0x40000+0x8000) end
end
assert(before and after,'paired before and after snapshots missing')
ROMOK=false;FRAME=3;CALLBACKS.frame();assert(WRITE==0 and RESET==0,'probe modified emulated game')
print('Rival early probe: matched OAK/RIVAL snapshots, unsupported ROM and no emulator writes OK')
''' 
payload=(pre+'\ndo\n'+source+'\nend\n'+post).encode()
with os.add_dll_directory(r'C:\Program Files\VideoLAN\VLC'):
 lua=ctypes.CDLL(r'C:\Program Files\VideoLAN\VLC\plugins\lua\liblua_plugin.dll');lua.luaL_newstate.restype=ctypes.c_void_p
 lua.luaL_openlibs.argtypes=[ctypes.c_void_p];lua.luaL_loadbuffer.argtypes=[ctypes.c_void_p,ctypes.c_char_p,ctypes.c_size_t,ctypes.c_char_p];lua.luaL_loadbuffer.restype=ctypes.c_int
 lua.lua_pcall.argtypes=[ctypes.c_void_p,ctypes.c_int,ctypes.c_int,ctypes.c_int];lua.lua_pcall.restype=ctypes.c_int
 lua.lua_tolstring.argtypes=[ctypes.c_void_p,ctypes.c_int,ctypes.c_void_p];lua.lua_tolstring.restype=ctypes.c_char_p;lua.lua_close.argtypes=[ctypes.c_void_p]
 L=lua.luaL_newstate();lua.luaL_openlibs(L)
 try:
  status=lua.luaL_loadbuffer(L,payload,len(payload),b'ko-trace')
  if status==0: status=lua.lua_pcall(L,0,0,0)
  if status: raise RuntimeError(lua.lua_tolstring(L,-1,None).decode('utf8','replace'))
 finally: lua.lua_close(L)
