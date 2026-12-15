-- Tutorial nuova ROM, prototipo isolato per test.
-- Nessun reset automatico, lettura squadra, scrittura di coda o file di gioco.
-- ATTENZIONE: da verificare in mGBA prima di distribuzione.
local OPTIONS_CACHE_PATH = (os.getenv("LOCALAPPDATA") or ".") .. "\\KaizoIronmonRunDesk\\poly-tutorial-preference.txt"
local POLY_COMMAND_QUEUE_BASE = 0x03002D88
local POLY_COMMAND_RECORD_SIZE = 0x40
local POLY_COMMAND_SLOT_COUNT = 8
local POLY_COMMAND_PRODUCER = 0x03001D5D
local POLY_COMMAND_CONSUMER = 0x03001D5E
local POLY_COMMAND_PAYLOAD_OFFSET = 0x1C
local POLY_COMMAND_VALID_OFFSET = 0x3C
local POLY_COMMAND_TUTORIAL = "CMD_TUTORIAL_PREF"
local function u8(a) return emu:read8(a) end
local function u16(a) return emu:read16(a) end
local function u32(a) return emu:read32(a) end
local function w16(a,v) return emu:write16(a,v) end
local function unsigned32(x) return x % 4294967296 end
local function supported_rom()
    return unsigned32(u32(0x080000AC)) == 0x45525042
       and unsigned32(u32(0x08165A18)) == 0x4C4AB530
       and unsigned32(u32(0x081683FC)) == 0x7C5B4B08
       and unsigned32(u32(0x08164238)) == 0x0000409D
end
local tutorial_preference = {
    value = nil,
    cache_loaded = false,
    pending_restore = false,
    pending_producer = nil,
    last_command_index = nil,
    last_command_value = nil,
    reset_frame = nil,
    deadline_frame = nil,
    queued_index = nil,
    expected_consumer = nil,
    queued_frame = nil,
    restore_attempted = false,
    last_frame = nil,
    note = nil
}
local function valid_tutorial_preference(value)
    return type(value) == "number" and (value == 0 or value == 1)
end

local function tutorial_label(value)
    return value == 1 and "ON" or "OFF"
end

-- La cache è volutamente un file testuale di una sola riga utile. È solo un
-- paracadute per il riavvio manuale dello script: la fonte primaria continua
-- a essere il comando che il gioco ha davvero pubblicato nella sua coda.
local function load_tutorial_preference_cache()
    if tutorial_preference.cache_loaded then return end
    tutorial_preference.cache_loaded = true
    local input = io.open(OPTIONS_CACHE_PATH, "r")
    if input == nil then return end
    for line in input:lines() do
        local parsed = line:match("^tutorial=(%d+)$")
        if parsed then
            local value = tonumber(parsed)
            if valid_tutorial_preference(value) then
                tutorial_preference.value = value
                tutorial_preference.note = "Tutorial: preferenza precedente in cache; stato corrente non verificato."
            end
            break
        end
    end
    input:close()
end

local function save_tutorial_preference_cache(value)
    if not valid_tutorial_preference(value) then return end
    local output = io.open(OPTIONS_CACHE_PATH, "w")
    if output == nil then return end
    output:write("version=1\n")
    output:write("tutorial=" .. value .. "\n")
    output:close()
end

local function command_record_base(index)
    return POLY_COMMAND_QUEUE_BASE + (index * POLY_COMMAND_RECORD_SIZE)
end

local function poly_command_queue_state()
    local producer, consumer = u8(POLY_COMMAND_PRODUCER), u8(POLY_COMMAND_CONSUMER)
    if type(producer) ~= "number" or type(consumer) ~= "number"
        or producer < 0 or producer >= POLY_COMMAND_SLOT_COUNT
        or consumer < 0 or consumer >= POLY_COMMAND_SLOT_COUNT then
        return nil
    end
    return producer, consumer
end

local function command_record_matches(index, command)
    if index < 0 or index >= POLY_COMMAND_SLOT_COUNT then return false end
    local raw = emu:readRange(command_record_base(index), #command + 1)
    return type(raw) == "string" and #raw == (#command + 1)
        and raw:sub(1, #command) == command and raw:byte(#command + 1) == 0
        and u32(command_record_base(index) + POLY_COMMAND_VALID_OFFSET) == 1
end

local function command_slot_is_blank(index)
    local raw = emu:readRange(command_record_base(index), POLY_COMMAND_RECORD_SIZE)
    return type(raw) == "string" and #raw == POLY_COMMAND_RECORD_SIZE
        and raw == string.rep("\0", POLY_COMMAND_RECORD_SIZE)
end

local function latest_tutorial_command()
    local producer = poly_command_queue_state()
    if producer == nil then return nil end
    -- Il produttore punta al prossimo slot libero; camminare all'indietro
    -- sceglie l'ultima scelta Tutorial anche se nel frattempo sono arrivati
    -- altri comandi Poly.
    for step = 1, POLY_COMMAND_SLOT_COUNT do
        local index = (producer - step) % POLY_COMMAND_SLOT_COUNT
        if command_record_matches(index, POLY_COMMAND_TUTORIAL) then
            local value = u32(command_record_base(index) + POLY_COMMAND_PAYLOAD_OFFSET)
            if valid_tutorial_preference(value) then return value, index end
        end
    end
    return nil
end

local function capture_tutorial_preference()
    load_tutorial_preference_cache()
    if tutorial_preference.pending_restore then
        -- Dopo l'avvio è possibile cambiare Options prima che il ripristino
        -- sia pronto. Considera soltanto i record pubblicati dall'ultimo
        -- producer osservato: eventuali vecchi record non sono nuove scelte.
        local producer = poly_command_queue_state()
        if producer == nil then return end
        local previous = tutorial_preference.pending_producer
        tutorial_preference.pending_producer = producer
        if previous == nil or previous == producer then return end
        local count = (producer - previous) % POLY_COMMAND_SLOT_COUNT
        local chosen_value, chosen_index = nil, nil
        for step = 0, count - 1 do
            local index = (previous + step) % POLY_COMMAND_SLOT_COUNT
            if command_record_matches(index, POLY_COMMAND_TUTORIAL) then
                local value = u32(command_record_base(index) + POLY_COMMAND_PAYLOAD_OFFSET)
                if valid_tutorial_preference(value) then chosen_value, chosen_index = value, index end
            end
        end
        if chosen_index ~= nil then
            tutorial_preference.value = chosen_value
            tutorial_preference.last_command_index, tutorial_preference.last_command_value = chosen_index, chosen_value
            tutorial_preference.pending_restore = false
            tutorial_preference.note = "Tutorial aggiornato dal menu: " .. tutorial_label(chosen_value) .. "."
            save_tutorial_preference_cache(chosen_value)
        end
        return
    end
    local value, index = latest_tutorial_command()
    if value == nil then return end
    if index == tutorial_preference.last_command_index
        and value == tutorial_preference.last_command_value then return end
    tutorial_preference.last_command_index, tutorial_preference.last_command_value = index, value
    if value == tutorial_preference.value then return end
    tutorial_preference.value = value
    tutorial_preference.note = "Tutorial: rilevata preferenza in uscita dal menu; stato dopo reset non verificato."
    save_tutorial_preference_cache(value)
end

local function arm_tutorial_restore(reason)
    load_tutorial_preference_cache()
    tutorial_preference.queued_index = nil
    tutorial_preference.expected_consumer = nil
    tutorial_preference.queued_frame = nil
    tutorial_preference.restore_attempted = false
    -- Un callback di reset osservato distingue il boot dal caricamento
    -- del bridge a partita avviata, che puo avvenire nel menu Options.
    tutorial_preference.reset_observed = reason == "callback mGBA" or reason == "contatore frame"
    tutorial_preference.boot_seen = false
    -- Il callback reset puo gia vedere la fase azzerata; registrarla qui
    -- evita di perderla se il primo callback frame arriva a boot avanzato.
    if tutorial_preference.reset_observed then
        local ok, ptr, cb1 = pcall(function()
            return unsigned32(u32(0x030055EC)), unsigned32(u32(0x03006AEC))
        end)
        tutorial_preference.boot_seen = ok and ptr == 0 and cb1 == 0
    end
    tutorial_preference.observed_ptr = nil
    tutorial_preference.stable_since = nil
    -- Su reset la RAM può non essere ancora stata azzerata: inizializza il
    -- producer al primo frame successivo. Al caricamento invece è già noto.
    tutorial_preference.pending_producer = nil
    if reason == "avvio bridge" then
        local ok, producer = pcall(poly_command_queue_state)
        if ok then tutorial_preference.pending_producer = producer end
    end
    if not valid_tutorial_preference(tutorial_preference.value) then
        tutorial_preference.pending_restore = false
        tutorial_preference.note = "Tutorial non ancora noto: nessun ripristino dopo il reset."
        return
    end
    local now = emu:currentFrame()
    tutorial_preference.pending_restore = true
    tutorial_preference.reset_frame = now
    tutorial_preference.deadline_frame = now + 1800
    tutorial_preference.note = "Reset rilevato (" .. reason .. "): Tutorial in attesa del boot Poly."
end

-- In questa ROM VarSet(0x409D) scrive la scelta Tutorial in SaveBlock1 a
-- +0x32DC. Il puntatore è dinamico: dopo il reset può essere nullo e può
-- cambiare in seguito, pertanto non si usa mai un indirizzo EWRAM fisso.
local function service_tutorial_variable_restore()
    if not tutorial_preference.pending_restore then return end
    -- Draft only: both fast and slow paths must reject unknown ROM code.
    if unsigned32(u32(0x080000AC)) ~= 0x45525042
        or unsigned32(u32(0x08165A18)) ~= 0x4C4AB530
        or unsigned32(u32(0x081683FC)) ~= 0x7C5B4B08
        or unsigned32(u32(0x08164238)) ~= 0x0000409D then
        tutorial_preference.pending_restore = false
        tutorial_preference.note = "ROM non riconosciuta: nessuna scrittura tutorial."
        return
    end
    local now = emu:currentFrame()
    if now > tutorial_preference.deadline_frame then
        tutorial_preference.pending_restore = false
        tutorial_preference.note = "Tutorial non ripristinato: inizializzazione non verificata."
        return
    end
    local ptr = unsigned32(u32(0x030055EC))
    -- Il callback reset puo arrivare prima che mGBA azzeri la RAM: un
    -- puntatore e callback ancora validi non dimostrano che il nuovo boot
    -- sia iniziato. Nella traccia verificata entrambi sono nulli durante
    -- il boot. Se non osserviamo questa fase, non scriviamo nella RAM.
    if tutorial_preference.reset_observed and ptr == 0
        and unsigned32(u32(0x03006AEC)) == 0 then
        tutorial_preference.boot_seen = true
    end
    if ptr < 0x02006000 or ptr > 0x02008000 or ptr % 4 ~= 0 then
        tutorial_preference.observed_ptr, tutorial_preference.stable_since = nil, nil
        return
    end
    -- Neppure il ripristino lento dopo un reset puo usare il SaveBlock della
    -- run precedente se non si e mai osservata l'inizializzazione del boot.
    if tutorial_preference.reset_observed and not tutorial_preference.boot_seen then return end
    if tutorial_preference.observed_ptr ~= ptr then
        tutorial_preference.observed_ptr, tutorial_preference.stable_since = ptr, now
        return
    end
    -- Trace della ROM Poly: il SaveBlock viene inizializzato/spostato e i
    -- callback seguenti indicano che il campo di gioco e attivo. Solo dopo un
    -- reset osservato possiamo ripristinare senza attendere 180 frame; il
    -- puntatore deve comunque essere rimasto invariato per almeno un frame.
    -- Al caricamento dello script a partita avviata non usiamo il percorso
    -- rapido: gli stessi callback compaiono anche nel menu delle opzioni.
    local elapsed = now - tutorial_preference.reset_frame
    local stable = now - tutorial_preference.stable_since
    local early_boot_ready = tutorial_preference.reset_observed and tutorial_preference.boot_seen
        and elapsed >= 0 and elapsed < 180
        and stable >= 1 and unsigned32(u32(0x080000AC)) == 0x45525042
        and unsigned32(u32(0x08165A18)) == 0x4C4AB530
        and unsigned32(u32(0x081683FC)) == 0x7C5B4B08
        and unsigned32(u32(0x03006AEC)) == 0x08165A19
        and unsigned32(u32(0x03006AF0)) == 0x081683FD
    if not early_boot_ready and (elapsed < 180 or stable < 30) then return end
    if unsigned32(u32(0x03006AEC)) ~= 0x08165A19
        or unsigned32(u32(0x03006AF0)) ~= 0x081683FD then return end
    local address = ptr + 0x32DC
    local before = u16(address)
    if before ~= 0 and before ~= 1 then return end
    w16(address, tutorial_preference.value)
    local verified = u16(address) == tutorial_preference.value
    tutorial_preference.pending_restore = false
    -- Le vecchie notifiche potrebbero ancora essere nella coda. Memorizza
    -- quella già presente, affinché non annulli il ripristino al frame dopo;
    -- una nuova scelta nel menu avrà invece uno slot o un valore diverso.
    local found, previous_value, previous_index = pcall(latest_tutorial_command)
    if found then
        tutorial_preference.last_command_index = previous_index
        tutorial_preference.last_command_value = previous_value
    end
    tutorial_preference.note = verified
        and ("Tutorial ripristinato in RAM: " .. tutorial_label(tutorial_preference.value) .. ".")
        or "Tutorial non ripristinato: rilettura della variabile fallita."
end

local function detect_manual_reset_for_tutorial()
    local now = emu:currentFrame()
    if tutorial_preference.last_frame ~= nil and now < tutorial_preference.last_frame then
        arm_tutorial_restore("contatore frame")
    end
    tutorial_preference.last_frame = now
end


pcall(function()
    if not supported_rom() then return end
    load_tutorial_preference_cache()
    if valid_tutorial_preference(tutorial_preference.value) then
        local found, value, index = pcall(latest_tutorial_command)
        if found then tutorial_preference.last_command_index, tutorial_preference.last_command_value = index, value end
        arm_tutorial_restore("avvio bridge")
    else
        capture_tutorial_preference()
    end
    tutorial_preference.last_frame = emu:currentFrame()
end)
callbacks:add("frame", function()
    pcall(function()
        if not supported_rom() then return end
        detect_manual_reset_for_tutorial()
        capture_tutorial_preference()
        service_tutorial_variable_restore()
    end)
end)
callbacks:add("reset", function()
    pcall(function()
        if not supported_rom() then return end
        arm_tutorial_restore("callback mGBA")
        tutorial_preference.last_frame = emu:currentFrame()
    end)
end)
