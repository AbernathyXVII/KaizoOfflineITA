-- Sonda finale per la scelta del rivale in Poly.
-- Salva EWRAM e IWRAM prima e dopo l'avanzamento del dialogo di Green.
-- Caricare quando compare "GREEN: I'll take this one, then!", prima di A.

local OUTPUT_DIR = (os.getenv("LOCALAPPDATA") or ".") .. "\\KaizoIronmonRunDesk\\"
local EWRAM_BASE, EWRAM_SIZE = 0x02000000, 0x40000
local IWRAM_BASE, IWRAM_SIZE = 0x03000000, 0x8000
local WALL_INTERVAL_SECONDS = 1
local SNAPSHOT_COUNT = 25

local buffer = console:createBuffer("Rival choice probe R3")
local captured = 0
local next_capture_at = os.time()
local previous_ewram, previous_iwram = nil, nil
local log_lines = {
    "Rival choice probe R3",
    "frame, file, EWRAM_modified, IWRAM_modified"
}

local function save_file(name, data)
    local output = io.open(OUTPUT_DIR .. name, "wb")
    if output == nil then return false end
    output:write(data)
    output:close()
    return true
end

local function changed_bytes(before, after)
    if before == nil or after == nil then return 0 end
    local count = 0
    for index = 1, math.min(#before, #after) do
        if string.byte(before, index) ~= string.byte(after, index) then count = count + 1 end
    end
    return count
end

local function write_log()
    save_file("rival-choice-r3.txt", table.concat(log_lines, "\r\n") .. "\r\n")
end

local function capture()
    local ewram = emu:readRange(EWRAM_BASE, EWRAM_SIZE)
    local iwram = emu:readRange(IWRAM_BASE, IWRAM_SIZE)
    if type(ewram) ~= "string" or #ewram ~= EWRAM_SIZE or type(iwram) ~= "string" or #iwram ~= IWRAM_SIZE then
        buffer:clear()
        buffer:print("Errore: lettura RAM non riuscita.\n")
        return
    end

    local stem = string.format("rival-choice-r3-%02d", captured)
    if not save_file(stem .. "-ewram.bin", ewram) or not save_file(stem .. "-iwram.bin", iwram) then
        buffer:clear()
        buffer:print("Errore: non posso salvare i dump.\n")
        return
    end

    log_lines[#log_lines + 1] = string.format("%d, %s, %d, %d", emu:currentFrame(), stem,
        changed_bytes(previous_ewram, ewram), changed_bytes(previous_iwram, iwram))
    previous_ewram, previous_iwram = ewram, iwram
    captured = captured + 1
    write_log()

    buffer:clear()
    buffer:print("Sonda R3 attiva — dump " .. captured .. "/" .. SNAPSHOT_COUNT .. " salvato.\n")
    if captured == 1 then
        buffer:print("Ora premi A e avanza normalmente la scena.\n")
    elseif captured >= SNAPSHOT_COUNT then
        buffer:print("Acquisizione conclusa.\n")
    else
        buffer:print("Non ricaricare script; campionamento ogni secondo reale.\n")
    end
end

local function on_frame()
    if captured >= SNAPSHOT_COUNT then return end
    if os.time() >= next_capture_at then
        capture()
        next_capture_at = os.time() + WALL_INTERVAL_SECONDS
    end
end

capture()
next_capture_at = os.time() + WALL_INTERVAL_SECONDS
callbacks:add("frame", on_frame)
