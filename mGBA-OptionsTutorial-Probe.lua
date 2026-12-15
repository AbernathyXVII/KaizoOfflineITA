-- Sonda diagnostica (sola lettura) per le Options di Poly e la preferenza Tutorial.
--
-- Uso:
--   1. Imposta TUTTE le Options come preferisci, incluso TUTORIAL, poi esci dal menu.
--   2. Carica questo file dalla finestra Scripting di mGBA: viene salvato lo snapshot A.
--   3. Avvia un reset della run (Ctrl+R / New run) e lascia proseguire il gioco.
--   4. Attendi circa 35 secondi: la sonda salva automaticamente gli snapshot B.
--
-- Non scrive mai RAM, ROM o .sav. I dump servono unicamente a localizzare i
-- byte di configurazione da ripristinare in modo mirato in una versione futura
-- del bridge.

local OUTPUT_DIR = (os.getenv("LOCALAPPDATA") or ".") .. "\\KaizoIronmonRunDesk\\"
local EWRAM_BASE, EWRAM_SIZE = 0x02000000, 0x40000
local IWRAM_BASE, IWRAM_SIZE = 0x03000000, 0x8000

-- Frame dopo il reset. Coprono boot, menu e ritorno al prompt di setup.
local POST_RESET_CAPTURE_FRAMES = { 45, 180, 480, 900, 1440, 2100 }

local buffer = console:createBuffer("Options + tutorial probe")
local session = tostring(os.time()) .. "-" .. tostring(emu:currentFrame())
local baseline_ewram, baseline_iwram = nil, nil
local log_lines = {
    "Options + tutorial probe (read only)",
    "session=" .. session,
    "event,emu_frame,post_reset_frame,ewram_changed,iwram_changed,ewram_file,iwram_file",
}
local state = "initializing"
local post_reset_frames = 0
local next_post_capture = 1
local reset_serial = 0
local last_emu_frame = emu:currentFrame()

local function write_file(name, data)
    local output = io.open(OUTPUT_DIR .. name, "wb")
    if output == nil then return false end
    output:write(data)
    output:close()
    return true
end

local function changed_bytes(before, after)
    if type(before) ~= "string" or type(after) ~= "string" then return -1 end
    local changed = 0
    local length = math.min(#before, #after)
    for index = 1, length do
        if string.byte(before, index) ~= string.byte(after, index) then
            changed = changed + 1
        end
    end
    return changed + math.abs(#before - #after)
end

local function write_log()
    write_file("options-tutorial-probe-" .. session .. ".txt", table.concat(log_lines, "\r\n") .. "\r\n")
end

local function capture(label, post_reset_frame)
    local ewram = emu:readRange(EWRAM_BASE, EWRAM_SIZE)
    local iwram = emu:readRange(IWRAM_BASE, IWRAM_SIZE)
    if type(ewram) ~= "string" or #ewram ~= EWRAM_SIZE
        or type(iwram) ~= "string" or #iwram ~= IWRAM_SIZE then
        buffer:clear()
        buffer:print("Errore: lettura RAM non riuscita. Nessuna memoria e' stata modificata.\n")
        state = "error"
        return false
    end

    local stem = "options-tutorial-probe-" .. session .. "-" .. label
    local ewram_name = stem .. "-ewram.bin"
    local iwram_name = stem .. "-iwram.bin"
    if not write_file(ewram_name, ewram) or not write_file(iwram_name, iwram) then
        buffer:clear()
        buffer:print("Errore: impossibile salvare i dump diagnostici.\n")
        state = "error"
        return false
    end

    local ewram_changed = changed_bytes(baseline_ewram, ewram)
    local iwram_changed = changed_bytes(baseline_iwram, iwram)
    log_lines[#log_lines + 1] = string.format(
        "%s,%d,%d,%d,%d,%s,%s",
        label,
        emu:currentFrame(),
        post_reset_frame or 0,
        ewram_changed,
        iwram_changed,
        ewram_name,
        iwram_name)
    write_log()
    return true
end

local function show_awaiting_reset()
    buffer:clear()
    buffer:print("Snapshot A salvato.\n")
    buffer:print("Ora avvia UN reset della run e lascia mGBA aperto per circa 35 secondi.\n")
    buffer:print("La sonda e' in sola lettura: non modifica RAM, ROM o save.\n")
end

local function begin_post_reset(source)
    if state == "error" or state == "done" then return end
    reset_serial = reset_serial + 1
    state = "after_reset"
    post_reset_frames = 0
    next_post_capture = 1
    last_emu_frame = emu:currentFrame()
    log_lines[#log_lines + 1] = string.format("reset_%02d_%s,%d,0,-1,-1,,", reset_serial, source, last_emu_frame)
    write_log()
    buffer:clear()
    buffer:print("Reset rilevato. Acquisisco i campioni post-reset automaticamente.\n")
end

local function on_reset()
    begin_post_reset("callback")
end

local function on_frame()
    local current_frame = emu:currentFrame()
    -- Ctrl+R/manual reset di mGBA puo' non emettere il callback Lua reset.
    -- Il contatore frame torna indietro in entrambi i percorsi, percio' lo
    -- usiamo come fallback senza dover scrivere alcun dato nella memoria GBA.
    if state == "awaiting_reset" and current_frame < last_emu_frame then
        begin_post_reset("frame_counter")
    end
    last_emu_frame = current_frame

    if state ~= "after_reset" then return end
    post_reset_frames = post_reset_frames + 1
    local target = POST_RESET_CAPTURE_FRAMES[next_post_capture]
    if target == nil or post_reset_frames < target then return end

    -- Il numero del reset evita di sovrascrivere i campioni se l'utente
    -- preme accidentalmente Reset una seconda volta durante l'acquisizione.
    local label = string.format("R%02d-B%02d", reset_serial, next_post_capture)
    if not capture(label, post_reset_frames) then return end
    next_post_capture = next_post_capture + 1

    if next_post_capture > #POST_RESET_CAPTURE_FRAMES then
        state = "done"
        buffer:clear()
        buffer:print("Acquisizione conclusa. Puoi richiudere questa sonda.\n")
        buffer:print("I file options-tutorial-probe-" .. session .. "* sono in KaizoIronmonRunDesk.\n")
    end
end

baseline_ewram = emu:readRange(EWRAM_BASE, EWRAM_SIZE)
baseline_iwram = emu:readRange(IWRAM_BASE, IWRAM_SIZE)
if type(baseline_ewram) ~= "string" or #baseline_ewram ~= EWRAM_SIZE
    or type(baseline_iwram) ~= "string" or #baseline_iwram ~= IWRAM_SIZE then
    buffer:print("Errore: impossibile acquisire lo snapshot iniziale.\n")
    state = "error"
elseif capture("A-options-set", 0) then
    state = "awaiting_reset"
    show_awaiting_reset()
end

callbacks:add("reset", on_reset)
callbacks:add("frame", on_frame)
