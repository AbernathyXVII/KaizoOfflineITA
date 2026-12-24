-- Auto-save realmente incorporato nel bridge, con mGBA, orologio e disco finti: quando salva, quando no e dove.
local file = assert(io.open('mGBA-KaizoBridge.lua', 'rb'))
local source = file:read('*a'); file:close()
local first = assert(source:find('-- Diario della run per il pannello FINE RUN', 1, true))
local last = assert(source:find('\n-- Uova come sul sito', first, true))

-- Disco finto: come su Windows, rename non sostituisce un file che c'è già.
local disk, disk_full, now, made = {}, false, 1000, 0
local real_open = io.open
io.open = function(path, mode)
    if mode == 'r' then
        if not disk[path] then return nil end
        return { read = function() return disk[path] end, close = function() return true end }
    end
    if mode ~= 'wb' then return nil end
    disk[path] = ''
    return { write = function(self, text) if disk_full then return nil, 'disk full' end; disk[path] = text; return self end,
        close = function() return true end }
end
os.remove = function(path) local found = disk[path]; disk[path] = nil; return found ~= nil end
os.rename = function(from, to) if not disk[from] or disk[to] then return nil end; disk[to], disk[from] = disk[from], nil; return true end
os.time = function() return now end
os.getenv = function() return 'C:' end

-- Quello che il blocco prende dal resto del bridge.
local hung = false
battle_conditions = { opponent_kind_guard = { reset = function() end } }
ROM_MAP = { rom_label = 'startab-20261215', gmain = 0x100 }
emu = { currentFrame = function() return 1 end, loadStateBuffer = function() end,
    saveStateBuffer = function() made = made + 1; return 'state ' .. made end }
function u8(address) return address == 0x11C and hung and 1 or 0 end
last_player = nil
assert((loadstring or load)(source:sub(first, last)))()
local log = battle_conditions.run_log
local PATH = 'C:\\KaizoIronmonRunDesk\\KaizoOfflineITA-2026-12-15-autosave.ss0'
local SWITCH = 'C:\\KaizoIronmonRunDesk\\auto-save.txt'
local function field(seconds) now = now + seconds; log.battle_watch(false) end
local function expect(state, label) assert(disk[PATH] == state, label .. ': ' .. tostring(disk[PATH])) end

field(0); expect(nil, 'no Pokémon yet, nothing to save')
last_player = { name = 'METANG', level = 34 }
field(5); expect(nil, 'less than 10 seconds after the last check')
field(5); expect('state 1', 'first save as soon as there is a Pokémon')
for _ = 1, 5 do field(1) end; expect('state 1', 'no save before 10 seconds')
field(5); expect('state 2', 'one save every 10 seconds')

-- Gioco bloccato: resta l'ultimo stato buono.
hung = true; field(30); expect('state 2', 'a frozen game must not replace the last good state')
hung = false; field(0); expect('state 3', 'saves again when the game moves')

-- Lotta: lo stesso stato di «Riprova la lotta», poi niente fino alla fine.
now = now + 3; log.battle_watch(true); expect('state 4', 'start of the battle')
assert(log.battle_state == 'state 4' and made == 4, 'one single state for both')
for _ = 1, 20 do now = now + 10; log.battle_watch(true) end; expect('state 4', 'nothing during the battle')
field(1); expect('state 5', 'right after the battle')

-- KO: la run è finita e non va proposta; «Riprova la lotta» la rimette in corso.
log.battle_watch(true); expect('state 6', 'second battle')
log.player_ko(last_player, nil); expect(nil, 'a faint ends the run')
field(60); expect(nil, 'nothing while the run is over')
assert(log.retry()); expect('state 6', 'retrying the battle resumes the run')

-- KO e run nuova; poi reset a mano: lo stato resta finché la run nuova non ha un Pokémon.
log.player_ko(last_player, nil); log.clear_run(); last_player = nil
field(60); expect(nil, 'new run without a Pokémon')
last_player = { name = 'SEVIPER', level = 8 }; field(10); expect('state 7', 'new run')
log.clear_run(); last_player = nil; field(60); expect('state 7', 'a reset by mistake can still be undone')

-- Casella del tracker, riletta a ogni salvataggio.
last_player = { name = 'SAWK', level = 5 }; disk[SWITCH] = 'off'
field(60); log.battle_watch(true); expect('state 7', 'switched off')
disk[SWITCH] = 'on'; field(60); expect('state 9', 'switched on again')

-- Disco pieno a metà scrittura: resta lo stato di prima.
disk_full = true; field(60); expect('state 9', 'a failed write must not lose the old state')

-- mGBA 0.11 («storage» c'è solo lì): i suoi stati vanno in un file a parte e quello della 0.10 resta, finché la run non finisce.
storage, disk, disk_full = {}, { [PATH] = 'state of 0.10' }, false
assert((loadstring or load)(source:sub(first, last)))()
log = battle_conditions.run_log
local NEW = 'C:\\KaizoIronmonRunDesk\\KaizoOfflineITA-2026-12-15-autosave-0.11.ss0'
field(0); assert(disk[NEW], '0.11 saves in its own file'); expect('state of 0.10', 'the state that 0.10 can open stays')
log.player_ko(last_player, nil); assert(not disk[NEW], 'a faint ends the run in 0.11'); expect(nil, 'and in 0.10')
io.open = real_open
print('Auto-save: timing, battles, faint, retry, reset, frozen game, switch, failed write and both versions of mGBA OK')
