-- Aumenti e cali della lotta scritti dal bridge: le cinque statistiche, poi precisione ed evasione. Funzione vera, memoria sintetica.
local file = assert(io.open('mGBA-KaizoBridge.lua', 'rb'))
local source = file:read('*a'); file:close()
local from = assert(source:find('local battle_stage_payload', 1, true))
local to = assert(source:find('local function serialize(mon)', from, true))
local memory, battle, same, pid = {}, true, true, false
local payload, conditions = assert((loadstring or load)([[
local u8, game_reports_active_battle, read_poly_battle_info, same_live_ability_identity, same_player_pid = ...
local battle_conditions, POLY_LIVE_BATTLE_ENEMY = {}, 0x02000452
]] .. source:sub(from, to - 1) .. '\nreturn battle_stage_payload, battle_conditions'))(
    function(address) return memory[address] end, function() return battle end,
    function() return { level = 16 } end, function() return same end, function() return pid end)
local LIVE, mon = 0x02000452, { level = 16 }
-- Nella ROM l'ordine è PS, ATT, DIF, VEL, ATT SP, DIF SP, precisione, evasione, e 6 vuol dire «come all'inizio».
local function expect(wanted, label, ...)
    for index, value in ipairs({ ... }) do memory[LIVE + 0x15 + index] = value end
    local got = payload(mon, LIVE)
    assert(got == wanted, label .. ': ' .. tostring(got))
end
expect('0:0:0:0:0:0:0', 'start of a battle', 6, 6, 6, 6, 6, 6, 6, 6)
expect('1:2:4:5:3:-1:-2', 'order', 6, 7, 8, 9, 10, 11, 5, 4)
expect('-6:6:0:0:0:-6:6', 'limits', 6, 0, 12, 6, 6, 6, 0, 12)
expect('', 'accuracy outside the limits', 6, 6, 6, 6, 6, 6, 13, 6)
same = false; expect('', 'the live record of another Pokemon', 6, 6, 6, 6, 6, 6, 5, 6)
-- Appena sale di livello, per un secondo e mezzo la copia della lotta ha ancora il livello di prima: il Pokémon è lo stesso.
mon.level, pid = 17, true; expect('0:0:0:0:0:-1:0', 'your Pokemon has just grown a level', 6, 6, 6, 6, 6, 6, 5, 6)
local at = assert(source:find('local function merge_player_battle', 1, true))
local merge = assert((loadstring or load)('local same_player_pid, merge_live_moves, merge_live_hp = ...\n'
    .. source:sub(at, assert(source:find('\nend\n', at, true)) + 4) .. 'return merge_player_battle'))(
    function() return pid end, function(moves) return moves end, function(party) return party end)
local grown = merge({ level = 17, hp = 65, ability = -1 }, { level = 16, hp = 49, ability = 261 })
assert(grown.ability == 261 and grown.level == 17 and grown.hp == 65, 'ability known, new level and HP kept')
pid = false; assert(merge({ level = 17, ability = -1 }, { level = 16, ability = 261 }).ability == -1, 'the ability of another Pokemon')

-- L'avversario scambiato per un fotogramma non cancella quello che si vede; un cambio vero si vede subito.
local swapped, enemy = conditions.enemy_swapped, { level = 16, personality = 7 }
assert(not swapped(enemy), 'nothing to keep yet')
same = true; assert(not swapped(enemy), 'complete')
same = false; assert(swapped(enemy), 'another Pokemon in its place'); assert(not swapped(enemy), 'only once')
same = true; swapped(enemy); same = false; assert(not swapped({ level = 16, personality = 8 }), 'a real switch')
same = true; swapped(enemy); assert(not swapped(nil) and not swapped(nil), 'no opponent')
same = false; assert(not swapped(enemy), 'forgotten with the end of the battle')
same, battle = true, false; expect('', 'out of battle')
print('Battle stages: order, limits, invalid values, another Pokemon, level-up, swapped opponent and out of battle OK')
