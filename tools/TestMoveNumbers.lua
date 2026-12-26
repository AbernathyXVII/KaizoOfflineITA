-- Esegue la funzione del bridge che scrive i dati della ROM (potenza, precisione, tipo e classe) in coda a ogni mossa, su record sintetici.
local file = assert(io.open('mGBA-KaizoBridge.lua', 'rb'))
local source = file:read('*a'); file:close()
local function part(first, last)
    local start = assert(source:find(first, 1, true))
    return source:sub(start, assert(source:find(last, start, true)) - 1)
end
local memory, TABLE = {}, 0x0862B8CC
local serialize = assert((loadstring or load)('local u16, POLY_MOVE_DATA_BASE, POLY_MOVE_DATA_SIZE = ...\nlocal battle_conditions = {}\n'
    .. part('    battle_conditions.type_text = function(a, b)', '    -- Il tuo Pokémon ha i tipi anche fuori dalla lotta')
    .. part('local function serialize(mon)', '-- Stato separato dal diario') .. '\nreturn serialize'))(function(address) return memory[address] or 0 end, TABLE, 0x48)
-- Come nella ROM: +0x0A tipo (5 bit), classe (2) e potenza (9); +0x0C precisione (7) e bersaglio (9).
local function rom(id, kind, class, power, accuracy, target)
    memory[TABLE + id * 0x48 + 0x0A] = kind + class * 32 + power * 128
    memory[TABLE + id * 0x48 + 0x0C] = accuracy + target * 128
end
rom(53, 11, 1, 95, 100, 1); rom(237, 1, 1, 1, 100, 1); rom(396, 2, 1, 90, 0, 1); rom(45, 1, 2, 0, 100, 8); rom(594, 12, 0, 15, 100, 1); rom(900, 31, 3, 511, 127, 511)
local function expect(moves, wanted)
    local got = serialize({ name = 'MEW', species = 151, level = 5, hp = 1, max_hp = 2, atk = 3, def = 4, spa = 5, spd = 6, spe = 7,
        nature = 8, shiny = 0, item = 9, moves = moves })
    assert(got == 'MEW,151,5,1,2,3,4,5,6,7,8,0,9,-1,' .. wanted, got)
end
expect("53:9:15:FLAMETHROWER:0;237:15:15:HIDDEN POWER:1;396:20:20:AURA SPHERE:2;45:0:40:GROWL:3",
    "53:9:15:FLAMETHROWER:0:95:100:Fire:Special;237:15:15:HIDDEN POWER:1::100:Normal:Special;396:20:20:AURA SPHERE:2:90::Fighting:Special;45:0:40:GROWL:3::100:Normal:Status")
expect('594:20:20:WATER SHURIKEN:0', '594:20:20:WATER SHURIKEN:0:15:100:Water:Physical')
expect("900:1:1:KING'S SHIELD:0", "900:1:1:KING'S SHIELD:0:511:127::")
expect('0:5:::2', '0:5:::2::::Physical'); expect('', ''); expect(nil, '')
assert(serialize(nil) == '', 'no Pokemon')

-- I PP massimi in lotta: i PP extra vengono dopo le 12 lettere del soprannome, che a +0x3B ha le ultime sue o i resti di uno più lungo.
local LIVE, bytes = 0x02000452, {}
local function u16(address) return (bytes[address] or 0) + 256 * (bytes[address + 1] or 0) end
local function put(address, value, size) for i = 0, size - 1 do bytes[address + i] = math.floor(value / 256 ^ i) % 256 end end
local read = assert((loadstring or load)('local u8, u16, u32, unsigned32, natures, decoded_move_name, POLY_MOVE_DATA_BASE, POLY_MOVE_DATA_SIZE, POLY_LIVE_BATTLE_PLAYER = ...\n'
    .. part('local function decoded_move_base_pp(move)', '-- Il nome mostrato nel BattleMon') .. part('local function serialized_move(move, pp, pp_bonuses, slot)', '\nlocal function ')
    .. '\n' .. part('local function decode_battle_name(read_byte, start)', '\nlocal function ') .. '\n' .. part('local function read_poly_battle_info(address, live_pp)', '-- Fallback per hack')
    .. '\nreturn read_poly_battle_info'))(function(address) return bytes[address] or 0 end, u16, function() return 7 end, function(value) return value end,
    { battle = function() return 0 end }, function(id) return 'M' .. id end, TABLE, 0x48, 0)
for i, move in ipairs({ { 610, 40, 39 }, { 567, 20, 20 }, { 591, 5, 5 }, { 819, 10, 10 } }) do
    put(LIVE + 8 + 2 * i, move[1], 2); put(LIVE + 0x22 + i, move[3], 1); put(TABLE + move[1] * 0x48 + 0x0E, move[2], 1)
end
for offset = 0, 8, 2 do put(LIVE + offset, 30, 2) end
put(LIVE + 0x28, 36, 2); put(LIVE + 0x2A, 10, 1); put(LIVE + 0x2C, 36, 2)
local function full_pp(name, after, bonuses, wanted)
    for i = 0, 12 do bytes[LIVE + 0x30 + i] = i < #name and name:byte(i + 1) - 65 + 0xBB or i == #name and 0xFF or after end
    bytes[LIVE + 0x3D] = bonuses
    local mon, found = read(LIVE, true), {}
    assert(mon and mon.name == name, name .. ': ' .. tostring(mon and mon.name))
    for pp, max in mon.moves:gmatch(':(%d+):(%d+):M') do found[#found + 1] = pp .. '/' .. max end
    assert(table.concat(found, ' ') == wanted, name .. ': ' .. table.concat(found, ' '))
end
full_pp('BARRASKEWDA', 0, 0, '39/40 20/20 5/5 10/10'); full_pp('CRABOMINABLE', 0, 0, '39/40 20/20 5/5 10/10')
full_pp('DODUO', 0x6A, 0, '39/40 20/20 5/5 10/10'); full_pp('DODUO', 0x6A, 0xE4, '39/40 20/24 5/7 10/16')
print('Move data: ROM power, accuracy, type and class, dashes, bit limits, hidden slots, empty rows and full PP in battle OK')
