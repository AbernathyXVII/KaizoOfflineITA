-- One-shot diagnostic: reads only emulator memory and the ROM signature.
-- Does not change RAM, ROM, game save, input, or emulator state.
-- This generated copy is for the Laboratorio scene.

local scene = "Laboratorio"
local output_dir = (os.getenv("LOCALAPPDATA") or ".") .. "\\KaizoIronmonRunDesk\\"
local buffer = console:createBuffer("Starter probe " .. scene)

local function report(message)
    buffer:clear()
    buffer:print(message .. "\n")
end

local ok, failure = pcall(function()
    local frame = emu:currentFrame()
    local stamp = tostring(os.time()) .. "-" .. tostring(frame)
    local suffix, stem = 0, nil
    repeat
        suffix = suffix + 1
        stem = "starter-probe-" .. string.lower(scene) .. "-" .. stamp .. "-" .. suffix
        local bin = io.open(output_dir .. stem .. ".bin", "rb")
        local txt = io.open(output_dir .. stem .. ".txt", "rb")
        local exists = bin ~= nil or txt ~= nil
        if bin ~= nil then bin:close() end
        if txt ~= nil then txt:close() end
    until not exists

    local ewram = emu:readRange(0x02000000, 0x40000)
    local iwram = emu:readRange(0x03000000, 0x8000)
    if type(ewram) ~= "string" or #ewram ~= 0x40000
        or type(iwram) ~= "string" or #iwram ~= 0x8000 then
        error("Lettura RAM incompleta; nessuna acquisizione salvata")
    end

    local first, second = emu:read8(0x0818F216), emu:read8(0x0818F217)
    local function save(name, data)
        local file, message = io.open(output_dir .. name, "wb")
        if file == nil then error("Impossibile creare " .. name .. ": " .. tostring(message)) end
        local written, write_error = file:write(data)
        file:close()
        if not written then error("Scrittura incompleta: " .. tostring(write_error)) end
    end

    -- Format: 16-byte header STPROBE1 + two ROM signature bytes + 6 zeroes,
    -- then EWRAM (256 KiB) and IWRAM (32 KiB). No save-state is created.
    local header = "STPROBE1" .. string.char(first, second) .. string.rep("\0", 6)
    save(stem .. ".bin", header .. ewram .. iwram)
    local telemetry_window = ewram:sub(0x3FD01, 0x40000)
    local telemetry_parts = {}
    for _, key in ipairs({"SEED", "OAK"}) do
        for value in telemetry_window:gmatch(key .. ";[^%z$]*") do
            telemetry_parts[#telemetry_parts + 1] = value:gsub("%c", "?")
        end
    end
    local telemetry = table.concat(telemetry_parts, "$")
    save(stem .. ".txt", "scene=" .. scene .. "\nframe=" .. tostring(frame)
        .. "\nROM_signature=" .. string.format("%02X%02X", first, second)
        .. "\ntelemetry=" .. telemetry .. "\n")
    report("Acquisizione " .. scene .. " completata.\nFile: " .. stem
        .. "\nRAM e salvataggi non modificati.")
end)
if not ok then
    report("Errore diagnostica: " .. tostring(failure)
        .. "\nRAM, ROM e salvataggi non modificati.")
end
