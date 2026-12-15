from pathlib import Path
import ctypes, os, random, struct, sys
root=Path.cwd();sys.path.insert(0,str(root/'work/kaizo-ironmon-launcher/tools'))
from test_rival_hash_from_rom import original_hash
rom=(root/'outputs/FR and patched ROM/patched_rom-startab-2026-12-05-livelli-senza-saggi.gba').read_bytes()
predictor=(root/'work/kaizo-ironmon-launcher/RivalPredictorNewROM.lua').read_text(encoding='utf-8')
rng=random.Random(44); entries=[]
for i in range(500):
 seed=rng.getrandbits(32) or 1;selected=i%3
 words=[rng.getrandbits(32) for _ in range(4)] if i%2 else [0]*4
 h=original_hash(seed,selected,words); index=(selected+1+(h%2))%3
 entries.append('{%d,%d,{%s},%d}'%(seed,selected,','.join(str(x) for x in words),index))
sigs=[0x081D7528,0x081D7540,0x081D7544,0x081D7558,0x081D75E4,0x081B6678,0x081B5D30,0x081B5DA4,0x081B4E14,0x081B4F68]
romtable=','.join('[%d]=%d'%(a,struct.unpack_from('<I',rom,a-0x08000000)[0]) for a in sigs)
test=r'''local bits=function(a,b) local v,p=0,1 for i=1,32 do local x=a%2;local y=b%2;if x~=y then v=v+p end;a=math.floor(a/2);b=math.floor(b/2);p=p*2 end return v end
local bxor=function(...) local x=0 for i=1,select('#',...) do x=bits(x,select(i,...)) end return x end
local rom={ROMTABLE};local ram={};local bad=false
local function read32(a) if rom[a] then if bad then return 0 end return rom[a] end return ram[a] or 0 end
local factory=(function() PREDICTOR end)();local pred=factory(read32,bxor)
local ptr=0x02006D9C
for _,v in ipairs({VECTORS}) do
 ram[ptr+0x3B68]=v[1];for i=1,4 do ram[ptr+0x3B7C+4*i]=v[3][i] end
 assert(pred(ptr,v[2])==v[4],'prediction disagrees with ROM Thumb instructions')
end
bad=true;assert(pred(ptr,0)==nil,'unrecognized patch accepted');bad=false
assert(pred(ptr,3)==nil and pred(0,0)==nil,'invalid input accepted')
print('Lua rival predictor: 500 ROM Thumb vectors, all indexes and fingerprint guard OK')
'''.replace('ROMTABLE',romtable).replace('PREDICTOR',predictor).replace('VECTORS',','.join(entries))
b=test.encode('utf-8')
with os.add_dll_directory(r'C:\Program Files\VideoLAN\VLC'):
 lua=ctypes.CDLL(r'C:\Program Files\VideoLAN\VLC\plugins\lua\liblua_plugin.dll');lua.luaL_newstate.restype=ctypes.c_void_p
 lua.luaL_openlibs.argtypes=[ctypes.c_void_p];lua.luaL_loadbuffer.argtypes=[ctypes.c_void_p,ctypes.c_char_p,ctypes.c_size_t,ctypes.c_char_p];lua.luaL_loadbuffer.restype=ctypes.c_int
 lua.lua_pcall.argtypes=[ctypes.c_void_p,ctypes.c_int,ctypes.c_int,ctypes.c_int];lua.lua_pcall.restype=ctypes.c_int
 lua.lua_tolstring.argtypes=[ctypes.c_void_p,ctypes.c_int,ctypes.c_void_p];lua.lua_tolstring.restype=ctypes.c_char_p;lua.lua_close.argtypes=[ctypes.c_void_p]
 L=lua.luaL_newstate();lua.luaL_openlibs(L)
 try:
  status=lua.luaL_loadbuffer(L,b,len(b),b'rival-lua');status=status or lua.lua_pcall(L,0,0,0)
  if status:raise RuntimeError(lua.lua_tolstring(L,-1,None).decode('utf-8','replace'))
 finally: lua.lua_close(L)
