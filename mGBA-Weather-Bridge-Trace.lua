-- Diagnostica in sola lettura: RAM e snapshot del bridge durante la lotta.
-- Non modifica RAM, ROM, salvataggi o snapshot; crea solo un log locale.
local root = (os.getenv('LOCALAPPDATA') or '.') .. '\\KaizoIronmonRunDesk\\'
local stamp = tostring(os.time()) .. '-' .. tostring(emu:currentFrame())
local suffix, path = 0, nil
repeat
    suffix = suffix + 1
    path = root .. 'weather-bridge-trace-' .. stamp .. '-' .. suffix .. '.txt'
    local old = io.open(path, 'rb')
    if old then old:close() end
until old == nil
local output = assert(io.open(path, 'w'))
local buffer = console:createBuffer('Weather bridge trace')
local last_signature, last_frame = nil, nil
local function unsigned(value, modulus)
    if value < 0 then return value + modulus end
    return value
end
local function snapshot()
    local file = io.open(root .. 'vbam-live.txt', 'rb')
    if not file then return '-', '-', '-', '-' end
    local text = file:read('*a') or ''
    file:close()
    -- I dati di un Pokémon non vengono riportati nel log, solo la presenza.
    local bridge_frame = text:match('[\r\n]frame=([^\r\n]*)') or '-'
    local status = text:match('[\r\n]status=([^\r\n]*)') or '-'
    local player = text:match('[\r\n]player=([^\r\n]*)')
    local weather = text:match('[\r\n]weather=([^\r\n]*)')
    return bridge_frame, status, player == nil and 'missing' or (player == '' and 'no' or 'yes'),
        weather == nil and 'missing' or (weather == '' and 'none' or weather)
end
local function sample(event)
    local frame = emu:currentFrame()
    local flags = unsigned(emu:read8(0x03006F29), 256)
    local battle_weather = unsigned(emu:read16(0x020003C0), 65536)
    local current = unsigned(emu:read32(0x02000F64), 4294967296)
    local next_weather = unsigned(emu:read32(0x02000F68), 4294967296)
    local cb2 = unsigned(emu:read32(0x03006AF4), 4294967296)
    local bridge_frame, status, player, weather = snapshot()
    local signature = string.format('flags=%02X battle=%d battle_weather=%04X map=%d next=%d cb2=%08X status=%s player=%s weather=%s',
        flags, math.floor(flags / 2) % 2, battle_weather, current, next_weather, cb2, status, player, weather)
    if event ~= 'frame' or signature ~= last_signature or not last_frame or frame < last_frame or frame - last_frame >= 300 then
        output:write(string.format('time=%d frame=%d bridge_frame=%s event=%s %s\n', os.time(), frame, bridge_frame, event, signature))
        output:flush()
        last_signature, last_frame = signature, frame
    end
end
local function safe_sample(event)
    local ok, message = pcall(sample, event)
    if not ok then buffer:print('Errore traccia: ' .. tostring(message) .. '\n') end
end
output:write('Weather bridge trace - lettura RAM e snapshot. Nessuna modifica al gioco.\n')
output:flush()
buffer:print('Traccia attiva: continua normalmente fino alla prossima battaglia, poi avvisa.\nFile: ' .. path .. '\n')
safe_sample('load')
callbacks:add('frame', function()
    if emu:currentFrame() % 15 == 0 then safe_sample('frame') end
end)
callbacks:add('reset', function() last_signature = nil; safe_sample('reset') end)
