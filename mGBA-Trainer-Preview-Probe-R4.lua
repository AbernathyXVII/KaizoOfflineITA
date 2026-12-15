-- Sonda non invasiva per localizzare la squadra di un rivale/allenatore
-- prima e durante l'avvio della battaglia. Caricarla insieme a R24: non
-- scrive vbam-live.txt e non modifica la ROM, il salvataggio o il tracker.

local OUTPUT_DIR = (os.getenv("LOCALAPPDATA") or ".") .. "\\KaizoIronmonRunDesk\\"
local EWRAM_BASE, EWRAM_SIZE = 0x02000000, 0x40000
local SNAPSHOT_COUNT = 60
local FRAME_INTERVAL = 20

local buffer = console:createBuffer("Trainer preview probe R4")
local captured = 0
local next_frame = 0
local session = tostring(os.time()) .. "-" .. tostring(emu:currentFrame())
local log_lines = { "Trainer preview probe R4", "session=" .. session, "frame,file" }

local function write_file(name, data)
    local output = io.open(OUTPUT_DIR .. name, "wb")
    if output == nil then return false end
    output:write(data)
    output:close()
    return true
end

local function write_log()
    write_file("trainer-preview-" .. session .. ".txt", table.concat(log_lines, "\r\n") .. "\r\n")
end

local function capture()
    local ewram = emu:readRange(EWRAM_BASE, EWRAM_SIZE)
    if type(ewram) ~= "string" or #ewram ~= EWRAM_SIZE then
        buffer:clear()
        buffer:print("Errore: lettura EWRAM non riuscita.\n")
        return false
    end
    local stem = string.format("trainer-preview-%s-%02d-ewram.bin", session, captured)
    if not write_file(stem, ewram) then
        buffer:clear()
        buffer:print("Errore: non posso salvare il dump.\n")
        return false
    end
    log_lines[#log_lines + 1] = string.format("%d,%s", emu:currentFrame(), stem)
    captured = captured + 1
    write_log()
    buffer:clear()
    buffer:print("Sonda anteprima attiva — dump " .. captured .. "/" .. SNAPSHOT_COUNT .. " salvato.\n")
    if captured == 1 then
        buffer:print("Ora avvia l'incontro e gioca normalmente.\n")
    elseif captured >= SNAPSHOT_COUNT then
        buffer:print("Acquisizione conclusa. Non premere Run.\n")
    end
    return true
end

local function on_frame()
    if captured >= SNAPSHOT_COUNT or emu:currentFrame() < next_frame then return end
    if capture() then next_frame = emu:currentFrame() + FRAME_INTERVAL end
end

capture()
next_frame = emu:currentFrame() + FRAME_INTERVAL
callbacks:add("frame", on_frame)
