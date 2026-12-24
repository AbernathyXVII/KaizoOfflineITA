-- Tutorial: il modulo realmente incorporato nel bridge, con mGBA, gioco e disco finti. Quando rimette la scelta salvata e quale vale.
local file = assert(io.open('mGBA-KaizoBridge.lua', 'rb'))
local source = file:read('*a'); file:close()
local module = source:sub((assert(source:find('(function(guarded_write16)', 1, true))))

local PATH, SAVEBLOCK, QUEUE = 'C:\\KaizoIronmonRunDesk\\poly-tutorial-preference.txt', 0x02006DCC, 0x02030000
local VAR, disk, memory, frame, hooks = SAVEBLOCK + 0x32DC
local real_open = io.open
io.open = function(path, mode)
    assert(path == PATH, path)
    if mode == 'r' then
        if not disk then return nil end
        return { lines = function() return disk:gmatch('[^\n]+') end, close = function() end }
    end
    disk = ''
    return { write = function(_, text) disk = disk .. text end, close = function() end }
end
os.getenv = function() return 'C:' end
ROM_MAP = { saveblock1_ptr = 0x100, gmain = 0x200, cb_startup = 0x08000001, cb_field = 0x08000003 }
local function read(_, address) return memory[address] or 0 end
emu = { read8 = read, read16 = read, read32 = read, currentFrame = function() return frame end,
    readRange = function(_, address, size) return ((memory[address] or '') .. ('\0'):rep(size)):sub(1, size) end }
console = { createBuffer = function() return { clear = function() end, print = function() end } end }
callbacks = { add = function(_, name, call) hooks[name] = call end }
function w16(address, value) memory[address] = value end
function rom_is_supported() return true end
-- Come nel bridge vero, la coda dei comandi c'è solo quando il gioco l'ha preparata.
function poly_command_vars() return memory.ready and { queue = QUEUE, producer = 1, consumer = 2 } or nil end

local function boot() memory = {} end
local function in_game() memory.ready, memory[0x100], memory[0x200], memory[0x204], memory[VAR] = true, SAVEBLOCK, 0x08000001, 0x08000003, 0 end
local function run(frames) for _ = 1, frames do frame = frame + 1; hooks.frame() end end
local function load_bridge(saved) disk, frame, hooks = saved, 1, {}; assert((loadstring or load)(module))() end
local function choose(value) -- come il menu delle opzioni: variabile e comando nella coda
    local slot = memory[1] or 0; memory[VAR] = value
    memory[QUEUE + slot * 0x40], memory[QUEUE + slot * 0x40 + 0x1C], memory[QUEUE + slot * 0x40 + 0x3C] = 'CMD_TUTORIAL_PREF', value, 1
    memory[1] = (slot + 1) % 8
end
local function expect(value, label) assert(memory[VAR] == value, label .. ': ' .. tostring(memory[VAR])) end

-- mGBA 0.11: il bridge parte insieme alla ROM, prima che il gioco abbia preparato la memoria.
boot(); load_bridge('version=2\ntutorial=1\n'); run(70); in_game(); run(5)
expect(1, 'on, loaded with the ROM')
boot(); load_bridge('version=1\ntutorial=0\n'); run(70); in_game(); memory[VAR] = 1; run(5)
expect(0, 'off, loaded with the ROM')
-- Un «acceso» salvato quando il tutorial partiva acceso non conta, e senza una scelta resta com'è nella ROM.
boot(); load_bridge('version=1\ntutorial=1\n'); run(70); in_game(); run(400); expect(0, 'old «on»')
boot(); load_bridge(nil); run(70); in_game(); run(400); expect(0, 'no choice'); assert(disk == nil, 'nothing to save')

-- La scelta fatta nelle opzioni si salva e torna dopo il reset della run.
choose(1); run(2); assert(disk == 'version=2\ntutorial=1\n', disk)
boot(); hooks.reset(); run(70); in_game(); memory.ready = true; run(5); expect(0, 'the reset came before the game was ready')
hooks.reset(); boot(); memory.ready = true; run(70); in_game(); run(5); expect(1, 'on after a reset')
choose(0); run(2); assert(disk == 'version=2\ntutorial=0\n', disk)

-- mGBA 0.10: il bridge entra a gioco aperto, magari nelle opzioni: aspetta tre secondi.
boot(); in_game(); load_bridge('version=2\ntutorial=1\n'); run(170); expect(0, 'too early')
run(20); expect(1, 'on, loaded while playing')
io.open = real_open
print('Tutorial: loaded with the ROM, while playing, after a reset, old choice and new choice OK')
