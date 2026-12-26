-- Aumenti e cali della lotta scritti dal bridge: le cinque statistiche, poi precisione ed evasione. Funzione vera, memoria sintetica.
local file = assert(io.open('mGBA-KaizoBridge.lua', 'rb'))
local source = file:read('*a'); file:close()
local from = assert(source:find('local battle_stage_payload', 1, true))
local to = assert(source:find('local function serialize(mon)', from, true))
local memory, battle, same = {}, true, true
local payload = assert((loadstring or load)([[
local u8, game_reports_active_battle, read_poly_battle_info, same_live_ability_identity, same_player_pid = ...
]] .. source:sub(from, to - 1) .. '\nreturn battle_stage_payload'))(
    function(address) return memory[address] end, function() return battle end,
    function() return { level = 16 } end, function() return same end, function() return false end)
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
same, battle = true, false; expect('', 'out of battle')
print('Battle stages: order, limits, invalid values, another Pokemon and out of battle OK')
