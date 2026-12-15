from pathlib import Path
import ctypes, os, json, tempfile
root=Path.cwd(); code=(root/'work/kaizo-ironmon-launcher/RunHistoryJournal.lua').read_text(encoding='utf-8')
folder=root/'work/history-journal-tests';folder.mkdir(exist_ok=True)
path=folder/'test.jsonl'
if path.exists():path.unlink()
test=r'''
local create=(function() MODULE end)()
local function clock() return 1796633338 end
local function ticks() return 5.25 end
local function utc() return '2026-12-07T10:00:00Z' end
local opts={path=PATH,rom='startab-20261205',clock=clock,ticks=ticks,utc=utc}
local function count(kind)
 local f=io.open(opts.path,'rb');if not f then return 0 end
 local n=0 for line in f:lines() do if line:find('"kind":"'..kind..'"',1,true) then n=n+1 end end
 f:close();return n
end
local h=create(opts)
assert(not h:observe({rom_ok=false,frame=10,seed=12}))
assert(h:observe({rom_ok=true,frame=10,seed=0}));assert(count('run')==0)
assert(h:observe({rom_ok=true,frame=11,seed=1234}));assert(count('run')==1)
local id=h:status().runId
assert(not h:starter({verified=false,name='Slowking',speciesId=199,position=1}))
assert(h:starter({verified=true,name='Slowking',speciesId=199,position=1}));assert(count('starter')==1)
assert(not h:shiny({verified=false,source='enemy',name='Dusknoir',speciesId=477,personality='0123abcd'}))
assert(h:shiny({verified=true,source='enemy',name='Dusknoir',speciesId=477,personality='0123abcd'}))
assert(h:shiny({verified=true,source='enemy',name='Dusknoir',speciesId=477,personality='0123ABCD'}));assert(count('shiny')==1)
local resumed=create(opts);assert(resumed:status().runId==id)
assert(resumed:observe({rom_ok=true,frame=30,seed=1234}));assert(count('run')==1)
assert(resumed:shiny({verified=true,source='enemy',name='Dusknoir',speciesId=477,personality='0123ABCD'}));assert(count('shiny')==1)
assert(resumed:shiny({verified=true,source='player',name='Dusknoir',speciesId=477,personality='0123ABCD'}));assert(count('shiny')==1,'caught shiny counted twice')
assert(resumed:reset('ko'));assert(count('finish')==1)
local other=create(opts);assert(other:observe({rom_ok=true,frame=1,seed=1234}));assert(count('run')==2)
assert(other:status().runId~=id,'run ID collision')
assert(other:observe({rom_ok=true,frame=10,seed=1234}));assert(other:observe({rom_ok=true,frame=2,seed=1234}));assert(count('run')==2 and count('finish')==1,'same-seed savestate rollback must not create run')
assert(other:observe({rom_ok=true,frame=3,seed=5555}));assert(count('run')==3 and count('finish')==2,'seed change')
local f=assert(io.open(opts.path,'ab'));f:write('{bad truncated');f:close()
assert(other:shiny({verified=true,source='player',name='Flabébé',speciesId=669,personality='ABCDEF01'}))
assert(count('shiny')==2,'bad final line prevented append')
assert(not other:observe({rom_ok=false,frame=4,seed=5555}));assert(count('finish')==2,'missing ROM falsely closed run')
assert(other:observe({rom_ok=true,frame=5,seed=5555}));assert(count('run')==3,'same run duplicated after temporary ROM absence')
local broken=create({path=opts.path..'/not-a-file',rom=opts.rom,clock=clock,ticks=ticks,utc=utc})
assert(not broken:observe({rom_ok=true,frame=1,seed=1234}),'failed write accepted')
assert(not broken:status().runId and broken:status().error,'failed write lost error')
print('Run journal: reload/reuse, seed, reset, rollback, shiny dedup, corruption-safe append OK')
'''.replace('MODULE',code).replace('PATH',repr(str(path).replace('\\','/')))
b=test.encode('utf-8')
with os.add_dll_directory(r'C:\Program Files\VideoLAN\VLC'):
 lua=ctypes.CDLL(r'C:\Program Files\VideoLAN\VLC\plugins\lua\liblua_plugin.dll');lua.luaL_newstate.restype=ctypes.c_void_p
 lua.luaL_openlibs.argtypes=[ctypes.c_void_p];lua.luaL_loadbuffer.argtypes=[ctypes.c_void_p,ctypes.c_char_p,ctypes.c_size_t,ctypes.c_char_p];lua.luaL_loadbuffer.restype=ctypes.c_int
 lua.lua_pcall.argtypes=[ctypes.c_void_p,ctypes.c_int,ctypes.c_int,ctypes.c_int];lua.lua_pcall.restype=ctypes.c_int
 lua.lua_tolstring.argtypes=[ctypes.c_void_p,ctypes.c_int,ctypes.c_void_p];lua.lua_tolstring.restype=ctypes.c_char_p;lua.lua_close.argtypes=[ctypes.c_void_p]
 L=lua.luaL_newstate();lua.luaL_openlibs(L)
 try:
  status=lua.luaL_loadbuffer(L,b,len(b),b'history');status=status or lua.lua_pcall(L,0,0,0)
  if status:raise RuntimeError(lua.lua_tolstring(L,-1,None).decode('utf-8','replace'))
 finally: lua.lua_close(L)
records=[]
for row in path.read_text(encoding='utf-8').splitlines():
 try:records.append(json.loads(row))
 except json.JSONDecodeError: assert row=='{bad truncated'
assert sum(r['kind']=='run' for r in records)==3
assert [r['reason'] for r in records if r['kind']=='finish']==['ko','unknown']
assert [r['name'] for r in records if r['kind']=='shiny']==['Dusknoir','Flabébé']
assert len({r['runId'] for r in records if r['kind']=='run'})==3
print('Python JSON decoder: event structure, Unicode and unique IDs OK')
