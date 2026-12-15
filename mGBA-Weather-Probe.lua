-- Sonda meteorologica one-shot: caricare mentre la pioggia è visibile in
-- battaglia. Legge soltanto la RAM emulata, senza reset o scritture nel gioco.
-- Scrive un unico file diagnostico locale con nome nuovo a ogni acquisizione.

local output_dir = (os.getenv("LOCALAPPDATA") or ".") .. "\\KaizoIronmonRunDesk\\"
local buffer = console:createBuffer("Weather Probe")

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
        stem = "weather-probe-" .. stamp .. "-" .. suffix
        local existing = io.open(output_dir .. stem .. ".bin", "rb")
        if existing ~= nil then existing:close() end
    until existing == nil

    local ewram = emu:readRange(0x02000000, 0x40000)
    local iwram = emu:readRange(0x03000000, 0x8000)
    if type(ewram) ~= "string" or #ewram ~= 0x40000
        or type(iwram) ~= "string" or #iwram ~= 0x8000 then
        error("Lettura RAM incompleta; nessuna acquisizione salvata")
    end

    -- Questi valori provengono dagli stessi due snapshot scritti nel file.
    local weather = ewram:byte(0x3C1) + 256 * ewram:byte(0x3C2)
    local flags = iwram:byte(0x6F2A)
    local in_battle = math.floor(flags / 2) % 2 == 1

    local file, message = io.open(output_dir .. stem .. ".bin", "wb")
    if file == nil then error("Impossibile creare file: " .. tostring(message)) end
    -- File: magic 8 byte WXPROBE1, poi EWRAM (0x40000) e IWRAM (0x8000).
    local written, write_error = file:write("WXPROBE1", ewram, iwram)
    file:close()
    if not written then error("Scrittura incompleta: " .. tostring(write_error)) end

    report("Diagnostica meteo acquisita.\n"
        .. string.format("Weather raw: 0x%04X; battaglia: %s\n", weather, in_battle and "SI" or "NO")
        .. "File: " .. stem .. ".bin\n"
        .. "Non modifica gioco o salvataggi. Puoi scrivere: fatto.")
end)
if not ok then
    report("Errore diagnostica: " .. tostring(failure) .. "\n"
        .. "RAM, ROM e salvataggi non sono stati modificati.")
end
