-- Diagnostica one-shot, esclusivamente in lettura, per l'errore Poly
-- "INVALID SPECIES". Caricare prima della scelta dello starter e/o mentre
-- la schermata blu è visibile, senza resettare prima della lettura.
-- Scrive un nuovo file diagnostico locale in KaizoIronmonRunDesk. Non
-- scrive RAM, ROM, salvataggi, save-state né comandi all'emulatore.

local output_dir = (os.getenv("LOCALAPPDATA") or ".") .. "\\KaizoIronmonRunDesk\\"
local buffer = console:createBuffer("Invalid Species Probe")

local function report(message)
    buffer:clear()
    buffer:print(message .. "\n")
end

local ok, failure = pcall(function()
    local frame = emu:currentFrame()
    local stamp = tostring(os.time()) .. "-" .. tostring(frame)
    local suffix = 0
    local stem
    -- Non sovrascrivere dump o note delle acquisizioni precedenti.
    repeat
        suffix = suffix + 1
        stem = "invalid-species-probe-" .. stamp .. "-" .. suffix
        local exists = false
        local file = io.open(output_dir .. stem .. ".bin", "rb")
        if file ~= nil then file:close(); exists = true end
    until not exists

    local ewram = emu:readRange(0x02000000, 0x40000)
    local iwram = emu:readRange(0x03000000, 0x8000)
    if type(ewram) ~= "string" or #ewram ~= 0x40000
        or type(iwram) ~= "string" or #iwram ~= 0x8000 then
        error("Lettura RAM incompleta; nessuna acquisizione salvata")
    end

    -- I due byte distinguono la ROM originale dalla specifica variante
    -- guardata disponibile nel progetto; NON sono un hash dell'intera ROM.
    local first, second = emu:read8(0x0818F216), emu:read8(0x0818F217)
    local flavor = "firma non riconosciuta"
    if first == 0x28 and second == 0x00 then flavor = "firma originale" end
    if first == 0xF7 and second == 0xE7 then flavor = "firma guard sperimentale" end

    local function save(name, data)
        local file, message = io.open(output_dir .. name, "wb")
        if file == nil then error("Impossibile creare " .. name .. ": " .. tostring(message)) end
        local written, write_error = file:write(data)
        file:close()
        if not written then error("Scrittura incompleta per " .. name .. ": " .. tostring(write_error)) end
    end

    -- Formato del singolo file: 16 byte di intestazione ("ISPROBE1", due
    -- byte di firma ROM, sei zeri), poi EWRAM e IWRAM nell'ordine indicato.
    local header = "ISPROBE1" .. string.char(first, second) .. string.rep("\0", 6)
    save(stem .. ".bin", header .. ewram .. iwram)
    report("Diagnostica acquisita. " .. flavor .. ".\n"
        .. "File: " .. stem .. ".bin\n"
        .. "RAM e salvataggi non modificati. Puoi scrivere: fatto.")
end)
if not ok then
    report("Errore diagnostica: " .. tostring(failure) .. "\n"
        .. "RAM, ROM e salvataggi non sono stati modificati.")
end
