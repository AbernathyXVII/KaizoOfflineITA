-- Aumenti e cali della lotta scritti dal bridge: le cinque statistiche, poi precisione ed evasione. Funzione vera, memoria sintetica.
local file = assert(io.open('mGBA-KaizoBridge.lua', 'rb'))
local source = file:read('*a'); file:close()
local from = assert(source:find('local battle_stage_payload', 1, true))
local to = assert(source:find('local function serialize(mon)', from, true))
local LIVE, memory, battle, same, pid = 0x02000452, {}, true, true, false
local copies = {}
local payload, conditions = assert((loadstring or load)([[
local u8, game_reports_active_battle, read_poly_battle_info, same_live_ability_identity, same_player_pid = ...
local battle_conditions, POLY_LIVE_BATTLE_ENEMY, POLY_BATTLE_ENEMY_INFO = {}, 'live', 'entered'
]] .. source:sub(from, to - 1) .. '\nreturn battle_stage_payload, battle_conditions'))(
    function(address) return memory[address] end, function() return battle end,
    function(address) return address == LIVE and { level = 16 } or copies[address] end, function() return same end,
    function(first, second) return pid or first == second end)
local mon = { level = 16 }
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

-- Nella copia live passano per un attimo gli altri della squadra: non si vedono. L'altra copia cambia solo quando qualcuno entra davvero.
local function shown(entered, live, wanted, label)
    copies.entered, copies.live = entered, live
    assert(conditions.enemy_swapped() == not wanted, label)
end
shown(nil, 'A', true, 'without the other copy')
shown('A', nil, true, 'before the battle record is ready')
shown('A', 'A', true, 'the opponent on the field')
for _ = 1, 4 do shown('A', 'B', false, 'another Pokemon in its place'); shown('A', 'C', false, 'and another one') end
shown('A', 'C', true, 'at most two seconds'); shown('A', 'C', true, 'and then always')
shown('A', 'A', true, 'back in its place'); shown('A', 'B', false, 'the next time')
shown('B', 'A', false, 'one frame before a real switch'); shown('B', 'B', true, 'a real switch is shown at once')
battle = false; shown('A', 'B', true, 'after the battle'); battle = true
same, battle = true, false; expect('', 'out of battle')
print('Battle stages: order, limits, invalid values, another Pokemon, level-up, swapped opponents and out of battle OK')
