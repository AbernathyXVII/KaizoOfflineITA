-- Uovo Wonka nel bridge vero: esce e si schiude solo se la mappa della ROM dice che il gioco lo conosce (dal 15/12).
local file = assert(io.open('mGBA-KaizoBridge.lua', 'rb'))
local source = file:read('*a'):gsub('\r\n', '\n'); file:close()
local first = assert(source:find('-- Uova come sul sito', 1, true))
local _, last = assert(source:find('\nend)()', first, true))
local block = source:sub(first, last):gsub('\n;%(function', '\n(function', 1)

local MAILBOX, bag, request, memory, dropped, draw = 0x0200F000
os.getenv = function() return 'C:' end
os.remove = function(path) if path:find('request') then request = nil end end
os.rename = function() end
io.open = function(path, mode)
    local text = path:find('request') and request or path:find('egg%-bag%.txt$') and bag
    if mode == 'w' then return { write = function(_, value) bag = value end, close = function() end } end
    return text and { read = function() return text end, lines = function() return text:gmatch('[^\n]+') end, close = function() end }
end
u8 = function(a) return memory[a] or 0 end; w8 = function(a, v) memory[a] = v end
u16, u32, w32 = u8, u8, w8
unsigned32 = function(v) return v end
POLY_HIGH_BUFFER = 0x02029254
game_reports_active_battle = function() return false end
tracker_language = { english = function() return false end }
emu = { currentFrame = function() return 77 end, readRange = function() return 'centro' end }
math.random = function(n) return table.remove(draw, 1) or n end

local function week(knows_it)
    bag, request, memory, dropped = '43=1\n', nil, {}, {}
    ROM_MAP = { egg_mailbox = MAILBOX, map_header = 1, saveblock1_ptr = 2, wonka_egg = knows_it }
    battle_conditions = { run_log = { append = function(_, _, detail) dropped[detail[2]] = true end } }
    assert((loadstring or load)(block))()
    return battle_conditions.eggs
end
local function sent()
    local text = ''
    for a = MAILBOX + 8, MAILBOX + 40 do if (memory[a] or 0) == 0 then break end; text = text .. string.char(memory[a]) end
    return text
end
for _, case in ipairs({ { true, 32, 'CMD_HATCH_EGG;43$', 'Schiusa dell\'Uovo Wonka in corso' }, { nil, 31, '', 'dal 15/12 in poi: l\'Uovo Wonka è ancora nella borsa.' } }) do
    -- Tutti i sorteggi possibili di un uovo che non è extra.
    local eggs, total = week(case[1]), 0
    for pick = 1, 60 do draw = { 1, 100, pick }; if pcall(eggs.on_win) then total = pick else break end end
    assert(total == case[2] and (dropped['43'] or false) == (case[1] or false), 'eggs found: ' .. total)
    eggs = week(case[1]); eggs.on_open('egg'); request = 'hatch=43\nopen=77\n'; eggs.service()
    assert(sent() == case[3] and eggs.note:find(case[4], 1, true) and eggs.bag['43'] == 1, sent() .. ' | ' .. eggs.note)
end
print('Wonka Egg: found and hatched only in the weeks that know it OK')
