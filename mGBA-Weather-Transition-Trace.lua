-- Traccia diagnostica di sola lettura del meteo tra mappa e battaglia.
-- Caricare insieme al bridge, poi continuare normalmente: la traccia registra
-- i cambiamenti fino a quando lo script o mGBA vengono chiusi.
local root = (os.getenv('LOCALAPPDATA') or '.') .. '\\KaizoIronmonRunDesk\\'
local stamp = tostring(os.time()) .. '-' .. tostring(emu:currentFrame())
local suffix, path = 0, nil
repeat
    suffix = suffix + 1
    path = root .. 'weather-transition-' .. stamp .. '-' .. suffix .. '.txt'
    local existing = io.open(path, 'rb')
    if existing then existing:close() end
until existing == nil

local output = assert(io.open(path, 'w'))
local buffer = console:createBuffer('Weather transition trace')
local last_signature, last_frame = nil, nil
local function unsigned(value, modulus)
    if value < 0 then return value + modulus end
    return value
end
local function sample(event)
    local frame = emu:currentFrame()
    local flags = unsigned(emu:read8(0x03006F29), 256)
    local battle = math.floor(flags / 2) % 2
    local battle_weather = unsigned(emu:read16(0x020003C0), 65536)
    local current = unsigned(emu:read32(0x02000F64), 4294967296)
    local next_weather = unsigned(emu:read32(0x02000F68), 4294967296)
    local cb1 = unsigned(emu:read32(0x03006AF0), 4294967296)
    local cb2 = unsigned(emu:read32(0x03006AF4), 4294967296)
    local signature = string.format('flags=%02X battle=%d battle_weather=%04X map=%d next=%d cb1=%08X cb2=%08X',
        flags, battle, battle_weather, current, next_weather, cb1, cb2)
    if event ~= 'frame' or signature ~= last_signature or last_frame == nil
        or frame < last_frame or frame - last_frame >= 600 then
        output:write(string.format('time=%d frame=%d event=%s %s\n', os.time(), frame, event, signature))
        output:flush()
        last_signature, last_frame = signature, frame
    end
end
local function safe_sample(event)
    local ok, message = pcall(sample, event)
    if not ok then buffer:print('Errore traccia: ' .. tostring(message) .. '\n') end
end
output:write('Weather transition trace: lettura RAM, nessuna modifica al gioco.\n')
output:flush()
buffer:print('Traccia attiva. Continua normalmente e avvisami dopo la prossima transizione.\nFile: ' .. path .. '\n')
safe_sample('load')
callbacks:add('frame', function() safe_sample('frame') end)
callbacks:add('reset', function() last_signature = nil; safe_sample('reset') end)
