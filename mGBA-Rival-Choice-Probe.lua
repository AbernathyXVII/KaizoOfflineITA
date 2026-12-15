-- Sonda temporanea per trovare la variabile che Poly usa per la scelta del
-- rivale prima che la squadra venga caricata nei buffer di battaglia.
-- Caricare in mGBA con Tools > Scripting > File > Load script. Non premere Run.

local OUTPUT_DIR = (os.getenv("LOCALAPPDATA") or ".") .. "\\KaizoIronmonRunDesk\\"
local EWRAM_BASE = 0x02000000
local EWRAM_SIZE = 0x40000
-- mGBA può emulare ben oltre 60 fps: usare il tempo di parete, non i frame,
-- lascia all'utente il tempo reale di avanzare la scena con A.
local WALL_INTERVAL_SECONDS = 1
local SNAPSHOT_COUNT = 25

local buffer = console:createBuffer("Rival choice probe")
local next_capture_at = os.time()
local captured = 0
local previous = nil
local changes = {}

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
        if string.byte(before, index) ~= string.byte(after, index) then
            count = count + 1
        end
    end
    return count
end

local function write_log()
    local lines = {
        "Rival-choice probe",
        "Ogni file .bin contiene l'intera EWRAM (0x02000000-0x0203FFFF).",
        "frame, file, byte_modificati_dal_dump_precedente"
    }
    for _, line in ipairs(changes) do lines[#lines + 1] = line end
    save_file("rival-choice-r2.txt", table.concat(lines, "\r\n") .. "\r\n")
end

local function capture()
    local snapshot = emu:readRange(EWRAM_BASE, EWRAM_SIZE)
    if type(snapshot) ~= "string" or #snapshot ~= EWRAM_SIZE then
        buffer:clear()
        buffer:print("Errore: lettura EWRAM non riuscita.\n")
        return
    end

    local file_name = string.format("rival-choice-r2-%02d.bin", captured)
    if not save_file(file_name, snapshot) then
        buffer:clear()
        buffer:print("Errore: non posso salvare in " .. OUTPUT_DIR .. "\n")
        return
    end

    local delta = changed_bytes(previous, snapshot)
    changes[#changes + 1] = string.format("%d, %s, %d", emu:currentFrame(), file_name, delta)
    previous = snapshot
    captured = captured + 1
    write_log()

    buffer:clear()
    buffer:print("Sonda scelta rivale attiva\n")
    buffer:print("Dump " .. captured .. "/" .. SNAPSHOT_COUNT .. " salvato: " .. file_name .. "\n")
    if captured == 1 then
        buffer:print("Ora avanza normalmente la scena di Green.\n")
    elseif captured >= SNAPSHOT_COUNT then
        buffer:print("Acquisizione conclusa. Puoi fermare o resettare solo questo script.\n")
    else
        buffer:print("Continua normalmente; la sonda salva ogni 2 secondi.\n")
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
