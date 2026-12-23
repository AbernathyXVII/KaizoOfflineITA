-- Esegue i metodi dei tipi realmente inclusi nel bridge con dati sintetici, senza mGBA.
local file = assert(io.open('mGBA-KaizoBridge.lua', 'rb'))
local source = file:read('*a'); file:close()
local compile = loadstring or load
local start = assert(source:find('    battle_conditions.live_types = function(mon, address)', 1, true))
local finish = assert(source:find('    battle_conditions.status = function(mon, address)', start, true))
local memory, battle, same = {}, true, true
local LIVE, TABLE = 0x02000452, 0x08651204
local conditions = assert(compile([[
local u8, game_reports_active_battle, read_poly_battle_info, same_live_ability_identity, same_player_pid = ...
local battle_conditions, POLY_SPECIES_COUNT, POLY_SPECIES_INFO_BASE, POLY_SPECIES_INFO_SIZE = {}, 1572, 0x08651204, 0x110
]] .. source:sub(start, finish - 1) .. '\nreturn battle_conditions'))(
    function(address) return memory[address] or 0 end, function() return battle end,
    function() return { level = 36 } end, function() return same end, function() return false end)
local function rom(species, a, b) memory[TABLE + (species - 1) * 0x110 + 6] = a; memory[TABLE + (species - 1) * 0x110 + 7] = b end
local function live(a, b, extra) memory[LIVE + 0x20], memory[LIVE + 0x21], memory[LIVE + 0x22] = a, b, extra or 10 end
local function expect(species, wanted, label)
    local got = conditions.player_types({ species = species, level = 36 }, LIVE)
    assert(got == wanted, label .. ': ' .. tostring(got))
end
rom(254, 13, 13); rom(927, 13, 17); rom(375, 9, 15); live(13, 13)
expect(254, 'Grass', 'Sceptile in battle')
live(13, 17); expect(927, 'Grass|Dragon', 'Mega Sceptile in battle')
live(12, 12); expect(254, 'Water', 'a type changed in battle wins over the species')
live(12, 12, 13); expect(927, 'Grass|Dragon', 'live types not verified: types of the species')
live(12, 12); same = false; expect(254, 'Grass', 'the live record of another Pokemon is ignored')
battle, same = false, true
expect(375, 'Steel|Psychic', 'Metang out of battle')
expect(0, nil, 'species still unknown'); expect(1573, nil, 'species outside the table'); expect(nil, nil, 'no species')
expect(700, nil, 'empty record')
assert(conditions.player_types(nil, LIVE) == nil, 'no Pokemon')
assert(conditions.enemy_types({ species = 254, level = 36 }, LIVE) == nil, 'opponent types are only the live ones')

-- A inizio lotta la copia live del tuo Pokémon è ancora quella della lotta prima: vale quando l'avversario che le sta accanto è
-- nella squadra di adesso, o dopo un secondo. Del lettore vero basta la prima parte, quella che decide se leggere.
local function block(from, to) local at = assert(source:find(from, 1, true)); return source:sub(at, assert(source:find(to, at, true)) - 1) end
local words, frame, fighting = {}, 100, true
local PLAYER, ENEMY, PARTY = 5000, 5136, 1000
local read, now = assert(compile([[
local u32, emu, game_reports_active_battle, same_live_ability_identity, same_player_pid = ...
local battle_conditions, PARTY_SIZE, MON_SIZE, POLY_LOW_BUFFER, POLY_LIVE_BATTLE_PLAYER, POLY_LIVE_BATTLE_ENEMY = {}, 6, 100, 1000, 5000, 5136
local function unsigned32(value) return value end
local function has_bit(value, bit) return math.floor(value / bit) % 2 == 1 end
]] .. block('battle_conditions.live_is_current = function()', '\n    local atk, def, spe = u16(address)') .. '\n return { level = 36 } end\n'
    .. block('    battle_conditions.status = function(mon, address)', '\nend\n') .. '\nreturn read_poly_battle_info, battle_conditions'))(
    function(address) return words[address] or 0 end, { currentFrame = function() return frame end }, function() return fighting end,
    function() return true end, function() return false end)
words[PARTY], words[PARTY + 100], words[ENEMY + 0x4A] = 8, 9, 7
words[PLAYER + 0x52] = 3 -- confuso nella lotta prima
local mine = { level = 36, status1 = 8 }
assert(read(PLAYER) == nil, 'your Pokemon as it was in the battle before')
assert(read(ENEMY), 'the opponent record is checked by the caller')
assert(now.status(mine, PLAYER) == 'poison', 'status from the party until the live record is current: ' .. tostring(now.status(mine, PLAYER)))
now.run_log = { battle_from = 90 }; assert(read(PLAYER) == nil, 'too early')
frame = 150; assert(read(PLAYER), 'after a second the live record counts anyway')
frame, words[ENEMY + 0x4A] = 100, 9
assert(read(PLAYER) and now.status(mine, PLAYER) == 'confusion', 'live record of this battle')
fighting, words[ENEMY + 0x4A] = false, 7; assert(read(PLAYER), 'out of battle the last record is still used for the ability')
print('Player types: live, Mega Evolution, ROM species and unknown data OK; live record of the battle before ignored OK')
