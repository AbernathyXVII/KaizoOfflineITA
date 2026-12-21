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
print('Player types: live, Mega Evolution, ROM species and unknown data OK')
