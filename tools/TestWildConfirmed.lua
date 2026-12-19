-- Esegue la guardia realmente inclusa nel bridge, senza mGBA o scritture RAM.
local path = (arg and arg[1]) or 'mGBA-KaizoBridge.lua'
local file = assert(io.open(path, 'rb'))
local source = file:read('*a'); file:close()
local start = assert(source:find('function battle_conditions.new_opponent_kind_guard()', 1, true))
local finish = assert(source:find('\nbattle_conditions.opponent_kind_guard = ', start, true))
local code = 'local battle_conditions = {}\n' .. source:sub(start, finish - 1) .. '\nreturn battle_conditions.new_opponent_kind_guard'
local compile = loadstring or load
local create = assert(compile(code))()
local g = create()
local function tick(frame, active) return g:tick(frame, active) end
local function event(command, wild, live) g:command(command, wild, live) end
local function expect(wild, label) assert(g:is_wild(g.frame) == wild, label) end

-- Uno start osservato prima del flag appartiene alla lotta successiva.
tick(100, false)
event('CMD_BATTLE_START', true, tick(101, false))
expect(false, 'pending wild must not count as a battle')
tick(102, true); expect(true, 'pending wild should be confirmed')
assert(not g:is_wild(103), 'a stale frame cannot confirm wild')
tick(103, false); expect(false, 'leaving battle clears wild')
event('CMD_BATTLE_END', false, tick(104, false))
event('CMD_BATTLE_START', false, tick(105, false))
tick(106, true); expect(false, 'trainer after wild must never be wild')
tick(107, false)
event('CMD_BATTLE_END', false, tick(108, false))
event('CMD_BATTLE_START', true, tick(109, false))
tick(110, true); expect(true, 'wild after trainer should be confirmed')
event('CMD_BATTLE_END', false, tick(111, true)); expect(false, 'end clears signal')

-- Salti di frame, reset e START storici non devono riutilizzare dati vecchi.
g:reset(); event('CMD_BATTLE_START', true, tick(1, false))
tick(2, true); expect(false, 'first snapshot cannot establish a fresh start')
event('CMD_BATTLE_START', true, tick(3, true)); expect(true, 'live in-battle start')
tick(500, true); expect(false, 'load state clears confirmation')
event('CMD_BATTLE_START', true, false); expect(false, 'historical queue is ignored')
g:reset(); tick(10, false); event('CMD_BATTLE_START', true, tick(11, false))
for frame = 12, 132 do tick(frame, false) end
tick(133, true); expect(false, 'expired pending start must not be used')
g:reset(); tick(200, true)
assert(not g:queue(200, true), 'first queue sample is historical')
local a = tick(201, true); local b = g:queue(201, true)
event('CMD_BATTLE_START', true, a and b); expect(true, 'fresh queue can confirm')
tick(202, true); g:queue(202, false); expect(false, 'missing queue clears confirmation')
a = tick(203, true); b = g:queue(203, true)
event('CMD_BATTLE_START', true, a and b); expect(false, 'resumed queue cannot replay old start')
print('Confirmed wild battle guard: transitions, trainer, reset, rollback and timeout OK')
