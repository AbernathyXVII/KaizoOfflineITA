-- Sonda diagnostica (sola lettura) per localizzare la preferenza TUTORIAL
-- nel menu Options personalizzato di Poly.
--
-- Uso:
--   1. Apri Options nel gioco e lascia visibile la voce TUTORIAL.
--   2. Carica questo file dalla finestra Scripting di mGBA.
--   3. Nei successivi 30 secondi modifica SOLO TUTORIAL una volta, poi esci
--      normalmente dal menu. Non modificare altre Options in questa prova.
--   4. Attendi il messaggio di conclusione e inviaci i file generati.
--
-- Questa sonda usa soltanto emu:readRange e file locali diagnostici: non
-- scrive mai RAM, ROM, save-state o file .sav dell'emulatore.

local OUTPUT_DIR = (os.getenv("LOCALAPPDATA") or ".") .. "\\KaizoIronmonRunDesk\\"
local EWRAM_BASE, EWRAM_SIZE = 0x02000000, 0x40000
local IWRAM_BASE, IWRAM_SIZE = 0x03000000, 0x8000

-- Uno snapshot ogni mezzo secondo per 30 secondi: abbastanza fitto per
-- catturare il cambio, ma senza appesantire inutilmente l'emulatore.
local CAPTURE_INTERVAL_FRAMES = 30
local CAPTURE_DURATION_FRAMES = 1800

local buffer = console:createBuffer("Tutorial toggle probe")
local clock_millis = math.floor((os.clock() or 0) * 1000)
local session = tostring(os.time()) .. "-" .. tostring(emu:currentFrame()) .. "-" .. tostring(clock_millis)
local log_lines = {
    "Options Tutorial toggle probe (read only)",
    "session=" .. session,
    "event,emu_frame,elapsed_frames,ewram_file,iwram_file",
}

local state = "initializing"
local start_frame = emu:currentFrame()
local next_capture_frame = start_frame + CAPTURE_INTERVAL_FRAMES
local capture_serial = 0
local last_emu_frame = start_frame
local reset_logged = false

local function write_file(name, data)
    local output = io.open(OUTPUT_DIR .. name, "wb")
    if output == nil then return false end
    output:write(data)
    output:close()
    return true
end

local function write_log()
    return write_file("options-tutorial-toggle-probe-" .. session .. ".txt", table.concat(log_lines, "\r\n") .. "\r\n")
end

local function show_error(message)
    state = "error"
    buffer:clear()
    buffer:print("Errore: " .. message .. "\n")
    buffer:print("La sonda non ha modificato RAM, ROM o salvataggi.\n")
end

local function capture(label, elapsed)
    local ewram = emu:readRange(EWRAM_BASE, EWRAM_SIZE)
    local iwram = emu:readRange(IWRAM_BASE, IWRAM_SIZE)
    if type(ewram) ~= "string" or #ewram ~= EWRAM_SIZE
        or type(iwram) ~= "string" or #iwram ~= IWRAM_SIZE then
        show_error("lettura RAM non riuscita")
        return false
    end

    local stem = "options-tutorial-toggle-probe-" .. session .. "-" .. label
    local ewram_name = stem .. "-ewram.bin"
    local iwram_name = stem .. "-iwram.bin"
    if not write_file(ewram_name, ewram) or not write_file(iwram_name, iwram) then
        show_error("impossibile salvare i dump diagnostici in KaizoIronmonRunDesk")
        return false
    end

    log_lines[#log_lines + 1] = string.format(
        "%s,%d,%d,%s,%s",
        label,
        emu:currentFrame(),
        elapsed,
        ewram_name,
        iwram_name)
    if not write_log() then
        show_error("impossibile aggiornare il log diagnostico")
        return false
    end
    return true
end

local function show_progress(elapsed)
    local remaining = math.max(0, math.ceil((CAPTURE_DURATION_FRAMES - elapsed) / 60))
    buffer:clear()
    buffer:print("Sonda Tutorial attiva (sola lettura).\n")
    buffer:print("Cambia SOLO TUTORIAL una volta, poi esci normalmente da Options.\n")
    buffer:print("Secondi rimanenti: " .. tostring(remaining) .. "\n")
    buffer:print("Reset rilevato = acquisizione chiusa in sicurezza; riapri Options e ricarica la sonda.\n")
end

local function stop_for_reset(source)
    if state == "error" or state == "done" or reset_logged then return end
    reset_logged = true
    state = "stopped_after_reset"
    log_lines[#log_lines + 1] = string.format("reset_detected_%s,%d,0,,", source, emu:currentFrame())
    write_log()
    buffer:clear()
    buffer:print("Reset rilevato: acquisizione chiusa senza sovrascrivere alcun campione.\n")
    buffer:print("Per una seconda prova, torna in Options e ricarica questo file.\n")
    buffer:print("La sonda non ha modificato RAM, ROM o salvataggi.\n")
end

local function on_reset()
    stop_for_reset("callback")
end

local function on_frame()
    if state ~= "capturing" then return end

    local current_frame = emu:currentFrame()
    -- Fallback per reset manuali che non emettono il callback Lua.
    if current_frame < last_emu_frame then
        stop_for_reset("frame_counter")
        return
    end
    last_emu_frame = current_frame

    local elapsed = current_frame - start_frame
    if elapsed >= CAPTURE_DURATION_FRAMES then
        if capture_serial == 0 or current_frame >= next_capture_frame then
            capture_serial = capture_serial + 1
            capture(string.format("B%02d", capture_serial), elapsed)
        end
        if state == "error" then return end
        state = "done"
        buffer:clear()
        buffer:print("Acquisizione conclusa. Puoi chiudere la sonda.\n")
        buffer:print("Invia i file options-tutorial-toggle-probe-" .. session .. "* in KaizoIronmonRunDesk.\n")
        return
    end

    if current_frame < next_capture_frame then return end
    capture_serial = capture_serial + 1
    if not capture(string.format("B%02d", capture_serial), elapsed) then return end
    next_capture_frame = next_capture_frame + CAPTURE_INTERVAL_FRAMES
    while next_capture_frame <= current_frame do
        next_capture_frame = next_capture_frame + CAPTURE_INTERVAL_FRAMES
    end
    show_progress(elapsed)
end

if capture("A00-before-toggle", 0) then
    state = "capturing"
    show_progress(0)
else
    state = "error"
end

callbacks:add("reset", on_reset)
callbacks:add("frame", on_frame)
