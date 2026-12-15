-- Sonda in attesa per l'anteprima degli allenatori.
-- Caricarla FUORI battaglia insieme al bridge: conserva pochi frame precedenti
-- e salva automaticamente la transizione appena cambia il BattleMon nemico.
-- Non scrive vbam-live.txt e non modifica ROM, salvataggio o tracker.

local OUTPUT_DIR = (os.getenv("LOCALAPPDATA") or ".") .. "\\KaizoIronmonRunDesk\\"
local EWRAM_BASE, EWRAM_SIZE = 0x02000000, 0x40000
local ENEMY_BATTLE_MON = 0x020004D2
local SIGNATURE_SIZE = 0x58
local PRE_SNAPSHOTS, PRE_INTERVAL = 6, 15
local POST_SNAPSHOTS, POST_INTERVAL = 45, 20
local WARMUP_FRAMES = 90

local buffer = console:createBuffer("Trainer preview probe R5")
local started_frame = emu:currentFrame()
local session = tostring(os.time()) .. "-" .. tostring(started_frame)
local baseline = nil
local ring, log_lines = {}, { "Trainer preview probe R5", "session=" .. session, "frame,file" }
local state, post_count, next_post_frame = "waiting", 0, 0

local function write_file(name, data)
    local output = io.open(OUTPUT_DIR .. name, "wb")
    if output == nil then return false end
    output:write(data)
    output:close()
    return true
end

local function write_log()
    write_file("trainer-preview-r5-" .. session .. ".txt", table.concat(log_lines, "\r\n") .. "\r\n")
end

local function save_blob(kind, index, frame, data)
    local name = string.format("trainer-preview-r5-%s-%s-%02d-ewram.bin", session, kind, index)
    if not write_file(name, data) then return false end
    log_lines[#log_lines + 1] = string.format("%d,%s", frame, name)
    write_log()
    return true
end

local function remember_pre(frame)
    local data = emu:readRange(EWRAM_BASE, EWRAM_SIZE)
    if type(data) ~= "string" or #data ~= EWRAM_SIZE then return end
    ring[#ring + 1] = { frame = frame, data = data }
    if #ring > PRE_SNAPSHOTS then table.remove(ring, 1) end
end

local function capture_post(frame)
    local data = emu:readRange(EWRAM_BASE, EWRAM_SIZE)
    if type(data) ~= "string" or #data ~= EWRAM_SIZE then return false end
    if not save_blob("post", post_count, frame, data) then return false end
    post_count = post_count + 1
    return true
end

local function arm_baseline(frame)
    if frame < started_frame + WARMUP_FRAMES then return false end
    local signature = emu:readRange(ENEMY_BATTLE_MON, SIGNATURE_SIZE)
    if type(signature) ~= "string" or #signature ~= SIGNATURE_SIZE then return false end
    baseline = signature
    buffer:clear()
    buffer:print("Sonda R5 armata. Ora puoi avviare l'allenatore quando vuoi.\n")
    return true
end

local function trigger(frame)
    state = "capturing"
    for index, entry in ipairs(ring) do
        if not save_blob("pre", index - 1, entry.frame, entry.data) then
            state = "error"
            buffer:clear()
            buffer:print("Errore: non posso salvare il dump pre-battaglia.\n")
            return
        end
    end
    if not capture_post(frame) then
        state = "error"
        buffer:clear()
        buffer:print("Errore: non posso salvare il dump della transizione.\n")
        return
    end
    next_post_frame = frame + POST_INTERVAL
    buffer:clear()
    buffer:print("Transizione rilevata: salvo i frame della squadra allenatore.\n")
end

local function on_frame()
    if state == "error" or state == "done" then return end
    local frame = emu:currentFrame()
    if state == "waiting" then
        if frame % PRE_INTERVAL == 0 then remember_pre(frame) end
        if baseline == nil then arm_baseline(frame); return end
        local signature = emu:readRange(ENEMY_BATTLE_MON, SIGNATURE_SIZE)
        if type(signature) == "string" and #signature == SIGNATURE_SIZE and signature ~= baseline then
            trigger(frame)
        end
        return
    end
    if state == "capturing" and frame >= next_post_frame then
        if not capture_post(frame) then
            state = "error"
            buffer:clear()
            buffer:print("Errore: non posso salvare il dump post-battaglia.\n")
        elseif post_count >= POST_SNAPSHOTS then
            state = "done"
            buffer:clear()
            buffer:print("Acquisizione R5 conclusa. Non premere Run.\n")
        else
            next_post_frame = frame + POST_INTERVAL
        end
    end
end

buffer:print("Sonda R5 in inizializzazione: attendi un istante, poi resta armata.\n")
callbacks:add("frame", on_frame)
