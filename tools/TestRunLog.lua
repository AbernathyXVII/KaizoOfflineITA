-- Diario della run realmente incorporato nel bridge: quando una lotta comincia, per un po' la RAM ha ancora l'avversario e i
-- PP di quella prima, e il comando che dice se è un allenatore arriva dopo. Nel diario deve finire solo la lotta nuova.
local file = assert(io.open('mGBA-KaizoBridge.lua', 'rb'))
local source = file:read('*a'); file:close()
-- Il bridge intero si deve poter caricare: è al limite delle 200 variabili locali di Lua, e con una in più mGBA lo rifiuta.
assert((loadstring or load)(source))
local first = assert(source:find('-- Diario della run per il pannello FINE RUN', 1, true))
local last = assert(source:find('\n-- Uova come sul sito', first, true))

-- Quello che il blocco prende dal resto del bridge; delle righe scritte si tiene solo la frase.
local rows, frame = {}, 100000
io.open = function(_, mode)
    if mode ~= 'ab' then return nil end
    return { write = function(_, line) rows[#rows + 1] = line:match('"text":"([^"]*)"') end, close = function() return true end }
end
os.getenv = function() return 'C:' end
battle_conditions = { opponent_kind_guard = { reset = function() end }, history = { status = function() return { runId = 'run' } end } }
ROM_MAP = { gmain = 0 }
emu = { currentFrame = function() return frame end, loadStateBuffer = function() end }
assert((loadstring or load)(source:sub(first, last)))()
local log = battle_conditions.run_log

local function mon(name, level, hp, pp, personality)
    return { name = name, level = level, hp = hp, max_hp = 30, personality = personality, ability = -1, moves = '542:' .. pp .. ':10:HURRICANE:' }
end
local function ticks(count, player, enemy, battle)
    for _ = 1, count do frame = frame + 15; log.tick(player, enemy, battle) end
end
local function expect(label, ...)
    assert(table.concat(rows, '\n') == table.concat({ ... }, '\n'), label .. ':\n' .. table.concat(rows, '\n'))
    rows = {}
end
local rested, tired = mon('PIDGEOT', 11, 20, 10, 1), mon('PIDGEOT', 11, 20, 9, 1)
local grovyle, beaten = mon('GROVYLE', 11, 30, 10, 2), mon('GROVYLE', 11, 0, 10, 2)
local cottonee, bronzong = mon('COTTONEE', 12, 30, 10, 3), mon('BRONZONG', 10, 30, 10, 4)

log.wild = true
ticks(2, rested, nil, false); ticks(6, rested, grovyle, true); ticks(1, tired, grovyle, true); ticks(1, tired, beaten, true)
expect('wild battle', 'Pokémon selvatico GROVYLE Lv 11', 'PIDGEOT usa HURRICANE contro GROVYLE (PP 9/10)',
    'Sconfitto GROVYLE Lv 11. PIDGEOT: PS 20/30, PP HURRICANE 9/10')

-- Le mosse già usate dall'avversario, per l'overlay che nasconde le altre: niente all'inizio, poi quelle con cui ha speso dei PP.
-- Chi rientra in campo ha ancora le sue, e se il bridge si riapre a lotta iniziata restano quelle con dei PP già spesi.
local function foe(name, personality, surf, bite)
    return { name = name, level = 20, hp = 30, max_hp = 30, personality = personality, moves = '57:' .. surf .. ':15:SURF:0;44:' .. bite .. ':25:BITE:1' }
end
local function used(label, enemy, expected)
    ticks(1, rested, enemy, true)
    assert(log.used_moves(enemy) == expected, label .. ': ' .. log.used_moves(enemy))
end
ticks(1, rested, nil, false); ticks(4, rested, foe('GYARADOS', 7, 15, 25), true)
used('nothing used yet', foe('GYARADOS', 7, 15, 25), '')
used('one move', foe('GYARADOS', 7, 14, 25), '57'); used('used again', foe('GYARADOS', 7, 13, 25), '57')
used('sent in later', foe('GYARADOS', 8, 15, 25), ''); used('its own move', foe('GYARADOS', 8, 15, 24), '44')
used('the first one is back', foe('GYARADOS', 7, 13, 25), '57'); used('both moves', foe('GYARADOS', 7, 13, 24), '44,57')
used('PP restored', foe('GYARADOS', 7, 15, 24), '44,57')
assert(log.used_moves(nil) == '', 'no opponent')
log.clear_run(); assert(log.used_moves(foe('GYARADOS', 7, 13, 24)) == '', 'new run')
ticks(5, rested, foe('GYARADOS', 9, 15, 23), true); used('bridge opened during the battle', foe('GYARADOS', 9, 15, 23), '44')
log.clear_run(); rows = {}

-- Fra le due lotte i PP sono tornati pieni.
local function trainer_battle()
    ticks(1, tired, beaten, true); log.wild = false; ticks(2, tired, beaten, true); ticks(4, rested, cottonee, true)
end
ticks(4, rested, nil, false); expect('nothing between two battles')
local start = frame
trainer_battle(); expect('no trace of the battle before', 'Lotta con un allenatore: COTTONEE Lv 12')
ticks(1, tired, cottonee, true); ticks(1, tired, bronzong, true)
expect('rest of the battle', 'PIDGEOT usa HURRICANE contro COTTONEE (PP 9/10)', "L'avversario manda in campo BRONZONG Lv 10")

log.battle_state, frame = 'state', start
assert(log.retry()); trainer_battle()
expect('battle restarted', "Lotta ripresa dall'inizio", 'Lotta con un allenatore: COTTONEE Lv 12')

-- Stato di mGBA di molto prima, caricato a metà lotta: il diario riprende dopo un secondo, non dopo tutti quei fotogrammi.
frame = 500; ticks(5, rested, cottonee, true); ticks(1, tired, cottonee, true)
expect('older state loaded', 'PIDGEOT usa HURRICANE contro COTTONEE (PP 9/10)')

-- Chi è in campo: la scelta vera del bridge con una RAM finta. La copia "live" ha i PS correnti, l'altra quelli d'ingresso.
local function block(from, to) local at = assert(source:find(from, 1, true)); return source:sub(at, assert(source:find(to, at, true))) end
local party, ram = {}, {}
local function same(value) return value end
local function clone(value) local copy = {}; for k, v in pairs(value) do copy[k] = v end; return copy end
PARTY_SIZE, MON_SIZE, POLY_HIGH_BUFFER, POLY_LOW_BUFFER, next_transition_probe_frame, battle_was_active = 6, 100, 0, 1000, math.huge, true
POLY_BATTLE_PLAYER_INFO, POLY_LIVE_BATTLE_PLAYER, POLY_BATTLE_ENEMY_INFO, POLY_LIVE_BATTLE_ENEMY = 'player', 'player', 'copy', 5000
first_valid_party = function(bases) return clone(bases[1] == POLY_LOW_BUFFER and party[1] or ram.player) end
read_poly_battle_info = function(address) local record = ram[address == POLY_LIVE_BATTLE_ENEMY and 'live' or address]; return record and clone(record) end
u32 = function(address) local mon = address == POLY_LIVE_BATTLE_ENEMY + 0x4A and ram.live or party[(address - POLY_LOW_BUFFER) / MON_SIZE + 1]; return mon and mon.personality or 0 end
unsigned32, merge_player_battle, merge_live_ability, apply_cached_live_ability, apply_verified_party_metadata = same, same, same, same, same
game_reports_active_battle, remember_live_ability, serialized_move_count = function() return true end, same, function() return 4 end
normalized_species_name, live_ability_cache = string.upper, { player = {}, enemy = {}, entered = {} }
merge_live_hp = function(low, live) if low.name == live.name then low.hp = live.hp end return low end
local resolve = assert((loadstring or load)(block('battle_conditions.live_is_current = function()', '\nlocal function read_poly_battle_info')
    .. block('local function same_mon_identity', '\nlocal function ability_signature')
    .. block('local function resolve_live_parties()', '\n-- Gli stadi sono separati') .. 'return resolve_live_parties'))()
local function field(on_field, hp)
    ram.copy, ram.live = clone(on_field), clone(on_field); ram.live.hp = hp
    for _, member in ipairs(party) do if member.name == on_field.name then member.hp = hp end end
    for _ = 1, 4 do frame = frame + 15; local player, enemy = resolve(); log.tick(player, enemy, true) end
end
local down = '. PIDGEOT: PS 20/30, PP HURRICANE 10/10'
for label, order in pairs({ ['lead first in the party'] = { cottonee, bronzong }, ['lead second in the party'] = { bronzong, cottonee } }) do
    ticks(1, rested, nil, false); rows = {}
    party, ram = { clone(order[1]), clone(order[2]) }, { player = rested, copy = grovyle, live = beaten }
    assert(select(2, resolve()).name == order[1].name, 'opponent of the battle before')
    field(cottonee, 30); field(cottonee, 30); field(cottonee, 0); field(bronzong, 30); field(bronzong, 0)
    expect(label, 'Lotta con un allenatore: COTTONEE Lv 12', 'Sconfitto COTTONEE Lv 12' .. down,
        "L'avversario manda in campo BRONZONG Lv 10", 'Sconfitto BRONZONG Lv 10' .. down)
end
-- Dopo una fuga si ritrova lo stesso Pokémon allo stesso livello: la copia live è ancora quella di prima, l'altra è già vuota.
local fled, met = mon('HOUNDOOM', 11, 12, 10, 5), mon('HOUNDOOM', 11, 30, 10, 6)
ticks(1, rested, nil, false)
party, ram = { clone(met) }, { player = rested, live = fled }
assert(select(2, resolve()).hp == 30, 'HP of the Pokémon the player ran away from')
ram.live = clone(met); ram.live.hp = 17
assert(select(2, resolve()).hp == 17, 'live HP during the battle')

-- L'abilità: in lotta può cambiare (Traccia, o una Mega che cambia anche le statistiche). Finita la lotta torna quella d'ingresso.
-- Nella squadra non è scritta (-1), quindi si vede solo quella che il bridge ricorda.
local fighting = true
game_reports_active_battle, POLY_LIVE_BATTLE_PLAYER = function() return fighting end, 'mine'
looks_like_captured_residue, move_probe = function() return false end, {}
resolve = assert((loadstring or load)(block('battle_conditions.live_is_current = function()', '\nlocal function read_poly_battle_info')
    .. block('local function same_mon_identity', '\n-- Fuori battaglia il PartyPokemon')
    .. block('local function merge_live_ability', '\nlocal function read_battle_mon_from_buffer')
    .. block('local function resolve_live_parties()', '\n-- Gli stadi sono separati') .. 'return resolve_live_parties'))()
local function shown(ability, attack)
    fighting, ram.mine = ability ~= nil, ability and clone(ram.player) or ram.mine
    if ability then ram.mine.ability, ram.mine.atk = ability, attack end
    return resolve().ability
end
ram.player = rested
assert(shown(36) == 36 and shown(22) == 22, 'ability in battle')
assert(shown() == 36, 'own ability after Trace'); assert(shown() == 36, 'and it stays')
assert(shown(36) == 36); shown(55, 140); assert(shown() == 36, 'own ability after a Mega Evolution')
ram.mine, fighting = nil, true; assert(resolve().ability == 36, 'first moments of the next battle')
assert(shown(50) == 50 and shown() == 50, 'ability changed between two battles')
ram.player = tired; assert(shown() == 50, 'same Pokemon'); ram.player = cottonee; assert(shown() == -1, 'another Pokemon')

-- L'oggetto tenuto, per l'overlay: 0x30 byte per oggetto nella tabella della ROM, puntatore al nome a +0x18.
local letters = { 0xBD, 0xD5, 0xE1, 0xD9, 0xE6, 0xE9, 0xE4, 0xE8, 0xDD, 0xE8, 0xD9 }
ROM_MAP.item_table = 0x08600000
u32 = function(address) return address == 0x08600000 + 323 * 0x30 + 0x18 and 0x08700000 or 0 end
u8 = function(address) return letters[address - 0x08700000 + 1] or 0xFF end
local held = battle_conditions.held_item
assert(held({ item = 323 }) == 'Cameruptite', 'name of the held item')
assert(held({ item = 0 }) == '' and held(nil) == '' and held({ item = 5 }) == '', 'no item, no Pokemon, unreadable name')
print('Run log: stale opponent, stale PP, late trainer command, restart, older state, opponent on the field, same Pokemon met again, own ability after a battle, held item and moves the opponent used OK')
