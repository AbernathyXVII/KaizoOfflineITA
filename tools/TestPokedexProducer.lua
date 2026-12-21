-- Esegue i metodi realmente inclusi nel bridge con dati sintetici, senza mGBA.
local file = assert(io.open('mGBA-KaizoBridge.lua', 'rb'))
local source = file:read('*a'); file:close()
local compile = loadstring or load

local start = assert(source:find('function battle_conditions.new_pokedex_recorder(config)', 1, true))
local finish = assert(source:find('\n    local path = ', start, true))
local prefix = [[
local battle_conditions = {}
local function normalized_species_name(name)
    return (name or ''):upper():gsub('[^A-Z0-9]', '')
end
]]
local create = assert(compile(prefix .. source:sub(start, finish - 1) .. '\nreturn battle_conditions.new_pokedex_recorder'))()
local names = {[6]='CHARIZARD', [25]='PIKACHU', [52]='MEOWTH', [1572]='GLIMMORA'}
local events, fail_once = {}, false
local recorder = create({species_name=function(id) return names[id] end,
    append=function(kind, id, shiny)
        if fail_once then fail_once=false; return false end
        events[#events+1]={kind=kind, id=id, shiny=shiny}; return true
    end})
local function count(kind,id,shiny)
    local n=0
    for _,e in ipairs(events) do if e.kind==kind and e.id==id and e.shiny==shiny then n=n+1 end end
    return n
end
local function mon(id, name, pid, shiny, verified)
    return {species=id,name=name,personality=pid,level=8,hp=20,max_hp=20,shiny=shiny,shiny_verified=verified}
end
local player=mon(25,'PIKACHU',100,0,true)
local enemy=mon(6,'CHARIZARD',200,1,false)
local pet=mon(52,'NICKNAME',300,1,true)
recorder:observe(1,player,enemy,true,{player,pet},'poly_battle')
assert(#events==0,'one frame must not record an encounter or possession')
recorder:observe(16,player,enemy,true,{player,pet},'poly_battle')
assert(count('seen',6,false)==1 and count('seen',6,true)==0,'unknown shiny must not be reported as shiny')
assert(count('caught',25,false)==1 and count('caught',52,true)==1,'party ownership, including nicknames and additional slots')
enemy.shiny_verified=true
recorder:observe(31,player,enemy,true,{player,pet},'poly_battle')
assert(count('seen',6,true)==0,'shiny needs two verified snapshots')
recorder:observe(46,player,enemy,true,{player,pet},'poly_battle')
assert(count('seen',6,true)==1 and count('caught',52,true)==1,'verified shiny and deduplication')
local named=mon(52,'NICKNAME',350,0,false); named.party_verified=true
recorder:observe(47,player,named,true,{player,pet},'poly_battle')
recorder:observe(62,player,named,true,{player,pet},'poly_battle')
assert(count('seen',52,false)==1,'checksum-verified opponent with nickname must be recorded')
recorder:observe(10,player,mon(1572,'GLIMMORA',400,0,true),true,{player},'poly_battle')
recorder:observe(25,player,mon(1572,'GLIMMORA',400,0,true),true,{player},'poly_battle')
assert(count('seen',1572,false)==1,'last valid ROM species must be accepted')
recorder:observe(40,player,mon(1435,'INVALID',500,1,true),true,{player},'poly_battle')
recorder:observe(55,player,mon(1435,'INVALID',500,1,true),true,{player},'poly_battle')
assert(count('seen',1435,false)==0,'invalid species must never be recorded')
local impostor=mon(6,'CHARIZARD',900,0,true)
recorder:observe(70,impostor,nil,false,{player},'outside_battle')
recorder:observe(85,impostor,nil,false,{player},'outside_battle')
assert(count('caught',6,false)==0,'unanchored party must not count as caught')
local other=mon(6,'CHARIZARD',900,0,true)
recorder:observe(100,other,nil,false,{other},'cached_player')
recorder:observe(115,other,nil,false,{other},'cached_player')
assert(count('caught',6,false)==0,'cached player must not count as caught')
fail_once=true
recorder:observe(130,other,nil,false,{other},'outside_battle')
recorder:observe(145,other,nil,false,{other},'outside_battle')
assert(count('caught',6,false)==0,'failed write must not be acknowledged')
recorder:observe(160,other,nil,false,{other},'outside_battle')
assert(count('caught',6,false)==1,'failed write must be retried')

-- Una cattura inviata direttamente al box non appare nella squadra del
-- giocatore: registrala solo con esito certo e identità Party verificata.
local capture_events={}
local capture=create({species_name=function(id) return names[id] end,
    append=function(kind,id,shiny) capture_events[#capture_events+1]={kind=kind,id=id,shiny=shiny}; return true end})
local target=mon(6,'CHARIZARD',777,1,true); target.party_verified=true
capture:battle_start()
capture:observe(200,nil,target,true,{},'poly_enemy_only')
capture:observe(215,nil,target,true,{},'poly_enemy_only')
capture:battle_end(216,true,{target})
local capture_json=''
for _,e in ipairs(capture_events) do capture_json=capture_json..e.kind..':'..e.id..':'..tostring(e.shiny)..' ' end
assert(capture_json:find('caught:6:true',1,true),'verified shiny sent to the box was not recorded')
local before_capture=#capture_events
capture:battle_start(); capture:battle_end(217,true,{target})
assert(#capture_events==before_capture,'stale previous encounter must not be captured again')
local retry_caught, reject_capture=0,true
local retry=create({species_name=function(id) return names[id] end,
    append=function(kind,id,shiny)
        if kind=='caught' and reject_capture then return false end
        if kind=='caught' then retry_caught=retry_caught+1 end
        return true
    end})
retry:battle_start(); retry:observe(220,nil,target,true,{},'poly_enemy_only'); retry:observe(235,nil,target,true,{},'poly_enemy_only')
retry:battle_end(236,true,{target})
assert(retry_caught==0,'failed box capture write must not be acknowledged')
reject_capture=false
retry:observe(250,nil,nil,false,{},'outside_battle')
assert(retry_caught>0,'failed box capture must be retried after battle ends')
local wrong_caught=0
local mismatch=create({species_name=function(id) return names[id] end,
    append=function(kind,id,shiny) if kind=='caught' then wrong_caught=wrong_caught+1 end return true end})
mismatch:battle_start(); mismatch:observe(300,nil,target,true,{},'poly_enemy_only'); mismatch:observe(315,nil,target,true,{},'poly_enemy_only')
local wrong=mon(6,'CHARIZARD',778,1,true);wrong.party_verified=true
mismatch:battle_end(316,true,{wrong})
assert(wrong_caught==0,'mismatched captured identity must not be recorded')

-- O storico registra gli individui, non soltanto la prima specie vista.
local history_events={}
local histories=create({species_name=function(id) return names[id] end,
    append=function() return true end,
    record_shiny=function(source,mon) history_events[source..':'..mon.personality]=true end})
local shiny_one=mon(6,'CHARIZARD',10001,1,true)
local shiny_two=mon(6,'CHARIZARD',10002,1,true)
local unknown=mon(6,'CHARIZARD',10003,1,false)
histories:observe(500,nil,unknown,true,{},'poly_battle'); histories:observe(515,nil,unknown,true,{},'poly_battle')
assert(not next(history_events),'unverified shiny must not reach history')
histories:observe(530,nil,shiny_one,true,{},'poly_battle'); histories:observe(545,nil,shiny_one,true,{},'poly_battle')
histories:observe(560,nil,shiny_two,true,{},'poly_battle'); histories:observe(575,nil,shiny_two,true,{},'poly_battle')
assert(history_events['enemy:10001'] and history_events['enemy:10002'],'each verified shiny individual must reach history even for the same species')

-- Esegue anche l'adattatore del bridge e verifica le righe JSON prodotte.
local adapter_start=assert(source:find('-- Diario Pokédex locale:',1,true))
local adapter_finish=assert(source:find('\nfunction battle_conditions.history_tick()',adapter_start,true))
local adapter_prefix=[[
local battle_conditions={starter_species_name=function(id) return ({[6]='CHARIZARD',[25]='PIKACHU'})[id] end}
local state={runId='current',seed=123,ramseed=123,polyseed=123,shiny={}}
battle_conditions.history={status=function() return state end,shiny=function(self,record) state.shiny[#state.shiny+1]=record; return true end}
battle_conditions.history_safe=function(method,record) return method(battle_conditions.history,record) end
local ROM_MAP={saveblock1_ptr=1}
local function unsigned32(n) return n end
local function u32(a) if a==1 then return 0x02001000 else return state.ramseed end end
local function poly_run_seed() return state.polyseed end
local emu={frame=0}; function emu:currentFrame() return self.frame end
local POLY_HIGH_BUFFER,POLY_LOW_BUFFER,PARTY_SIZE,MON_SIZE=1000,2000,6,100
local slots,lines={},{}
local function read_mon(address) return slots[(address-POLY_HIGH_BUFFER)/MON_SIZE] end
local function normalized_species_name(name) return (name or ''):upper():gsub('[^A-Z0-9]','') end
local os={getenv=function() return 'test' end}
local io={open=function(path,mode)
    return {write=function(self,line) lines[#lines+1]=line; return self end, close=function() return true end}
end}
]]
local adapter, mock_emu, mock_slots, lines, history_state=assert(compile(adapter_prefix .. source:sub(adapter_start,adapter_finish-1)
    .. '\nreturn battle_conditions,emu,slots,lines,state'))()
local shiny_player=mon(25,'PIKACHU',501,1,true)
local shiny_enemy=mon(6,'CHARIZARD',502,1,true)
shiny_enemy.party_verified=true
mock_slots[0]=shiny_player; mock_slots[10]=shiny_enemy
adapter.pokedex_battle_start()
mock_emu.frame=100; adapter.pokedex_tick(shiny_player,shiny_enemy,true,'poly_battle')
assert(#lines==0,'adapter must wait for a stable second snapshot')
mock_emu.frame=115; adapter.pokedex_tick(shiny_player,shiny_enemy,true,'poly_battle')
local combined=table.concat(lines)
assert(combined:find('"kind":"seen","speciesId":6,"shiny":true',1,true),'verified opponent shiny event missing')
assert(combined:find('"kind":"caught","speciesId":25,"shiny":true',1,true),'verified owned shiny event missing')
assert(#history_state.shiny==2 and history_state.shiny[1].personality=='000001F6' and history_state.shiny[2].personality=='000001F5','shiny history must receive verified enemy and player with identities')
history_state.ramseed=124
mock_emu.frame=116; adapter.pokedex_tick(shiny_player,shiny_enemy,true,'poly_battle')
assert(#history_state.shiny==2,'RAM seed mismatch must not write history for previous run')
history_state.ramseed=123; history_state.polyseed=124
mock_emu.frame=117; adapter.pokedex_tick(shiny_player,shiny_enemy,true,'poly_battle')
assert(#history_state.shiny==2,'second seed mismatch must not write history for previous run')
history_state.polyseed=123; adapter.history_wait_boot=true
mock_emu.frame=118; adapter.pokedex_tick(shiny_player,shiny_enemy,true,'poly_battle')
assert(#history_state.shiny==2,'reset wait must not write history for previous run')
adapter.history_wait_boot=false
local before=#lines
mock_emu.frame=130; adapter.pokedex_tick(shiny_player,shiny_enemy,true,'poly_battle')
assert(#lines==before,'adapter must not repeat identical events every snapshot')
mock_emu.frame=131; adapter.pokedex_battle_end(true)
combined=table.concat(lines)
assert(combined:find('"kind":"caught","speciesId":6,"shiny":true',1,true),'confirmed box capture event missing')

local shiny_start = assert(source:find('do\n    local getter = ROM_MAP.shiny', 1, true))
local shiny_finish = assert(source:find('\n\nlocal function party_ability', shiny_start, true))
-- Parole del codice dello shiny come le scrive il launcher (qui quelle del 15/12) e una ROM finta che le contiene.
local helper = [[
local ROM_MAP, rom = ...
local function u32(address) return rom[address] end
local natures = {}
local function xor2(a,b)
    local out,bit=0,1
    for i=1,32 do
        if a%2 ~= b%2 then out=out+bit end
        a=math.floor(a/2); b=math.floor(b/2); bit=bit*2
    end
    return out
end
local function bxor(...)
    local out=0
    for i=1,select('#',...) do out=xor2(out,select(i,...)) end
    return out
end
]]
local shiny_chunk = assert(compile(helper .. source:sub(shiny_start, shiny_finish - 1) .. '\nreturn natures.shiny'))
local getter_words = {{0x0818AC80,0x68036841},{0x0818AC84,0x404A040A},{0x0818AC98,0x065B7FC3},{0x0818AC9C,0x40530FDB}}
local fake_rom = {}
local function set_rom(same)
    for _, word in ipairs(getter_words) do fake_rom[word[1]] = word[2] end
    if not same then fake_rom[0x0818AC9C] = 0x40540FDC end
end
local shiny = shiny_chunk({shiny=getter_words}, fake_rom)
set_rom(true)
local a,verified=shiny(1,0,0); assert(a==1 and verified,'standard shiny')
a,verified=shiny(1,0,0x40); assert(a==0 and verified,'shiny override off')
a,verified=shiny(8,0,0x40); assert(a==1 and verified,'shiny override on')
fake_rom[0x0818AC80] = 0x68036841 - 4294967296; a,verified=shiny(8,0,0x40); assert(a==1 and verified,'signed read32 must still match')
set_rom(false); a,verified=shiny(8,0,0x40); assert(a==0 and not verified,'a different ROM must not verify shiny')
set_rom(true)
for _, map in ipairs({{}, {shiny={}}}) do
    a,verified=shiny_chunk(map, fake_rom)(8,0,0x40); assert(a==0 and not verified,'a map without the getter must not verify shiny')
end
-- Anche il lettore Party usato dal bridge deve propagare il risultato del
-- getter solo dopo un checksum valido. Il resto della memoria è simulato.
local read_start=assert(source:find('local function read_mon(address)',1,true))
local read_finish=assert(source:find('\n-- Helper per analizzare le copie EWRAM',read_start,true))
local read_prefix=[[
return function(shiny_fn)
local state={flags=0x40, checksum=28, personality=8}
local natures={shiny=shiny_fn, party=function() return 0 end}
local function unsigned32(v) return v end
local function bxor() return 0 end
local function u32(a) if a==0 then return state.personality else return 0 end end
local function u8(a) if a==0x1F then return state.flags elseif a==0x54 then return 8 else return 0 end end
local function u16(a) if a==0x1C then return state.checksum elseif a==0x56 then return 20 elseif a==0x58 then return 25 else return 10 end end
-- L'ultimo dei 24 valori non è zero, come in quasi metà dei Pokémon veri: deve contare nel checksum.
local function decrypted_u16(address,offset,key) if offset==0 then return 25 elseif offset==46 then return 3 else return 0 end end
local function decrypted_word() return 0 end
local function substruct_position() return 0 end
local function serialized_move() return 'move' end
local function decoded_name() return 'PIKACHU' end
local function party_ability() return -1 end
]]
local make_reader=assert(compile(read_prefix .. source:sub(read_start,read_finish-1) .. '\nreturn read_mon,state,read_poly_capture_copy end'))()
local read_mon,state,read_capture=make_reader(shiny)
set_rom(true)
local checked=read_mon(0)
assert(checked and checked.party_verified and checked.shiny_verified and checked.shiny==1,'verified Party must carry the actual shiny bit')
state.checksum=25; assert(read_mon(0)==nil,'invalid checksum must not establish ownership or shiny')
-- La copia provvisoria (squadra in scrittura) mostra comunque lo shiny, senza certificarlo per Pokédex e storico.
local transient=read_capture(0)
assert(transient and transient.shiny==1 and not transient.shiny_verified and not transient.party_verified,'transient copy must show the shiny without verifying it')
state.flags=0; assert(read_capture(0).shiny==0,'transient copy of a normal Pokemon'); state.flags=0x40
state.checksum=28; set_rom(false); checked=read_mon(0)
assert(checked and not checked.shiny_verified,'unrecognized ROM must not verify shiny')
-- Il Pokémon letto dai dati di lotta prende lo shiny dalla copia provvisoria, quando è l'unica.
local merge_start=assert(source:find('local function apply_verified_party_metadata(mon, side)',1,true))
local merge_finish=assert(source:find('\nlocal function discover_battle_from_visible_names',merge_start,true))
local apply=assert(compile([[
local function none() return nil end
local find_fixed_party_metadata,find_party_metadata_copy,find_battle_metadata_copy,same_metadata_identity,last_player,last_enemy=none,none,none,none
local function save_missing_enemy_nature_probe() end
local function find_poly_buffer_metadata_copy() return {nature=3,item=7,shiny=1} end
]] .. source:sub(merge_start,merge_finish-1) .. '\nreturn apply_verified_party_metadata'))()
for _, side in ipairs({'player','enemy'}) do
    assert(apply({shiny=0,ability=5},side).shiny==1,'battle data must keep the shiny of the '..side)
end
print('Pokédex producer, ownership, shiny, persistence guards and ROM getter OK')
