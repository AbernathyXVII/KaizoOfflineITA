-- Test del journal realmente incorporato nel bridge (file temporaneo isolato).
local f=assert(io.open('mGBA-KaizoBridge.lua','rb'));local source=f:read('*a');f:close()
local marker=assert(source:find('-- RunHistoryJournal.lua:',1,true))
local first=assert(source:find('return function(config)',marker,true))
local last=assert(source:find('\n    end)()',first,true))
local create=assert((loadstring or load)(source:sub(first,last-1)))()
local path=os.tmpname();os.remove(path)
local function instance() return create({path=path,rom='test',clock=function() return 100 end,ticks=function() return 12 end}) end
local h=instance();assert(h:observe({rom_ok=true,frame=50,seed=123}))
local first_run=h:status().runId
local one={verified=true,source='enemy',name='PIKACHU',speciesId=25,personality='ABCDEF01',level=8}
assert(h:shiny(one));assert(h:shiny(one))
-- Lo stesso Pokémon dopo la Mega Evoluzione o un'evoluzione: cambia la specie, non la personalità.
local changed={verified=true,source='player',name='RAICHU',speciesId=26,personality='ABCDEF01',level=9}
assert(h:shiny(changed))
assert(h:shiny({verified=true,source='enemy',name='PIKACHU',speciesId=25,personality='ABCDEF02',level=8}))
h=instance();assert(h:observe({rom_ok=true,frame=60,seed=123}));assert(h:status().runId==first_run)
assert(h:shiny(one)); assert(h:shiny(changed)); assert(h:reset('reset'))
assert(h:observe({rom_ok=true,frame=2,seed=123}));assert(h:status().runId~=first_run);assert(h:shiny(one))
local data=assert(io.open(path,'rb'));local txt=data:read('*a');data:close();os.remove(path)
local _,n=txt:gsub('"kind":"shiny"','');assert(n==3,'expected two distinct shiny in first run and one in new run, got '..n)
print('Shiny history restart, per-run identity and deduplication OK')
