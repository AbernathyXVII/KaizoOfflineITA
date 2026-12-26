-- Kaizo / Ironmon Run Desk — bridge per mGBA 0.10 e 0.11.
-- Legge la RAM della ROM GBA e aggiorna l'overlay locale ogni 15 frame.
-- Il tutorial viene ripristinato dal modulo integrato, con guardia ROM.
-- Lo carica il launcher; a mano, da mGBA: Tools > Scripting > File > Load script.

local OUTPUT_PATH = (os.getenv("LOCALAPPDATA") or ".") .. "\\KaizoIronmonRunDesk\\vbam-live.txt"
local RESET_REQUEST_PATH = (os.getenv("LOCALAPPDATA") or ".") .. "\\KaizoIronmonRunDesk\\reset-request.txt"
local CONFIG_PATH = (os.getenv("LOCALAPPDATA") or ".") .. "\\KaizoIronmonRunDesk\\bridge-address.txt"
local BATTLE_CONFIG_PATH = (os.getenv("LOCALAPPDATA") or ".") .. "\\KaizoIronmonRunDesk\\battle-address.txt"
local OPTIONS_CACHE_PATH = (os.getenv("LOCALAPPDATA") or ".") .. "\\KaizoIronmonRunDesk\\poly-tutorial-preference.txt"
local MAP_PATH = (os.getenv("LOCALAPPDATA") or ".") .. "\\KaizoIronmonRunDesk\\KaizoOfflineITA-map.lua"
-- Lingua scelta nel tracker (language.txt: "en", altrimenti italiano), riletta al massimo ogni 2 secondi:
-- si può cambiare con la run avviata, senza ricaricare lo script. Una sola tabella: il file è al limite di 200 local.
local tracker_language = {}
do
    local path = (os.getenv("LOCALAPPDATA") or ".") .. "\\KaizoIronmonRunDesk\\language.txt"
    local state = { checked = -10, english = false }
    function tracker_language.english()
        local now = os.time()
        if now - state.checked >= 2 then
            state.checked = now
            local file = io.open(path, "r")
            state.english = file ~= nil and ((file:read("*l") or ""):match("^%s*en") ~= nil)
            if file then file:close() end
        end
        return state.english
    end
    -- Gli avvisi per il tracker (diagnostic=) sono scritti in italiano; in inglese se ne sostituiscono i pezzi fissi,
    -- nomi e numeri restano. I pezzi più lunghi vengono prima dei più corti.
    local DIAGNOSTIC_EN = {
        { "Indirizzi BPRE non trovati; scansione EWRAM non ancora eseguita.", "BPRE addresses not found; EWRAM scan not run yet." },
        { "Squadra calibrata dal nome ", "Party calibrated from the name " },
        { " non trovato come PartyPokemon verificabile", " not found as a verifiable PartyPokemon" },
        { "; copie viste: ", "; copies seen: " },
        { "mGBA readRange non ha restituito dati EWRAM al blocco 0x", "mGBA readRange returned no EWRAM data at block 0x" },
        { "mGBA ha letto solo ", "mGBA read only " },
        { " byte al blocco EWRAM 0x", " bytes at EWRAM block 0x" },
        { "Tabella lotta calibrata: ", "Battle table calibrated: " },
        { "Coppia battaglia Skrelp/Dragalge non trovata", "Skrelp/Dragalge battle pair not found" },
        { "Lettura tabella lotta calibrata.", "Calibrated battle table read." },
        { "BattlePokemon non ancora cercati.", "BattlePokemon not searched yet." },
        { "Impossibile leggere EWRAM per cercare la battaglia.", "Unable to read EWRAM to look for the battle." },
        { "BattlePokemon trovati a 0x", "BattlePokemon found at 0x" },
        { "Nessuna coppia BattlePokemon valida: probabilmente non sei in battaglia.", "No valid BattlePokemon pair: you are probably not in a battle." },
        { "Fuori battaglia: ordine mosse riletto dalla squadra.", "Out of battle: move order read again from the party." },
        { "Fuori battaglia: squadra trovata, ordine mosse aggiornato.", "Out of battle: party found, move order updated." },
        { "Fuori battaglia: flag Poly inattivo, ultimo tuo Pokémon mantenuto.", "Out of battle: Poly flag off, your last Pokémon kept." },
        { "Fuori battaglia: flag Poly inattivo, avversario rimosso.", "Out of battle: Poly flag off, opponent removed." },
        { "Fuori battaglia: ultimo tuo Pokémon verificato mantenuto.", "Out of battle: your last verified Pokémon kept." },
        { "Transizione battaglia: BattleMon del nemico rilevato subito.", "Battle transition: opponent BattleMon detected at once." },
        { "Avversario sconfitto: dati della battaglia rimossi.", "Opponent defeated: battle data cleared." },
        { "Cambio avversario: BattleMon live preferito alla copia KO.", "Opponent switch: live BattleMon preferred to the fainted copy." },
        { "Avversario attivo verificato dalle due copie live.", "Active opponent verified from both live copies." },
        { "Mosse avversario incomplete: ", "Opponent moves incomplete: " },
        { "Lettura diretta verificata: PS avversario aggiornati dalla RAM live.", "Direct read verified: opponent HP updated from live RAM." },
        { "Lettura diretta verificata: alto = tuo Pokémon, basso = avversario.", "Direct read verified: high = your Pokémon, low = opponent." },
        { "Lettura diretta: tuo Pokémon + record live completo dell'avversario.", "Direct read: your Pokémon + full live record of the opponent." },
        { "Lettura diretta: tuo Pokémon + copia live dell'avversario.", "Direct read: your Pokémon + live copy of the opponent." },
        { "Cattura rilevata: abilita' live trasferita al nuovo Pokémon.", "Capture detected: live ability moved to the new Pokémon." },
        { "Cattura rilevata: copia residua dell'avversario rimossa.", "Capture detected: leftover opponent copy removed." },
        { "Cattura rilevata: copia live residua dell'avversario rimossa.", "Capture detected: leftover live opponent copy removed." },
        { "Lettura lotta legacy: rilevato solo il tuo Pokémon.", "Legacy battle read: only your Pokémon detected." },
        { "Lettura copie live: dati del giocatore verificati.", "Live copies read: player data verified." },
        { "Rilevato solo il buffer avversario.", "Only the opponent buffer detected." },
        { "In attesa di una lotta: i buffer non sono attivi fuori battaglia.", "Waiting for a battle: the buffers are not active outside battles." },
        { "Lettura live valida; previsione level-up non disponibile: ", "Valid live read; level-up forecast not available: " },
        { "Lettura live valida; tabella level-up non disponibile: ", "Valid live read; level-up table not available: " },
        { "Nuova run: in attesa del primo Pokémon.", "New run: waiting for the first Pokémon." },
        { "Run resettata: il bridge ha riavviato l'emulatore.", "Run reset: the bridge restarted the emulator." },
        { " a 0x", " at 0x" },
    }
    local function replace_plain(text, old, new)
        local parts, at = {}, 1
        while true do
            local first, last = text:find(old, at, true)
            if not first then break end
            parts[#parts + 1] = text:sub(at, first - 1) .. new
            at = last + 1
        end
        parts[#parts + 1] = text:sub(at)
        return table.concat(parts)
    end
    function tracker_language.diagnostic(text)
        if not tracker_language.english() then return text end
        for _, pair in ipairs(DIAGNOSTIC_EN) do text = replace_plain(text, pair[1], pair[2]) end
        return text
    end
end
local BRIDGE_REVISION = "R113"
local SCRIPT_BUFFER = console:createBuffer("Kaizo Bridge")
SCRIPT_BUFFER:print("Bridge " .. BRIDGE_REVISION .. " caricato.\n")
-- Poly ricompila la ROM ogni settimana e gli indirizzi cambiano: il launcher li ritrova
-- quando crea o avvia la ROM e li scrive in MAP_PATH. Le "checks" legano la mappa a quella ROM.
local ROM_MAP = (function()
    local chunk = loadfile(MAP_PATH)
    local ok, map = pcall(chunk or error)
    if ok and type(map) == "table" and type(map.checks) == "table" and map.move_table then return map end
    SCRIPT_BUFFER:print("Mappa della ROM non trovata: crea o avvia la ROM dal launcher, poi ricarica lo script.\n")
    -- Senza mappa la guardia non riconosce nessuna ROM; gli indirizzi servono solo a non avere nil.
    return { checks = { {0x080000AC, -1} }, move_table = 0x0862B8CC, species_table = 0x0864E8A4,
        gmain = 0x03006AEC, saveblock1_ptr = 0x030055EC, party_high = 0x0202924C, party_low = 0x02028FF4,
        battle_flags = 0x020003C0, live_battle = 0x0200044A, tracker_lead = 0x0203FD00 }
end)()
local PARTY_SIZE = 6
local MON_SIZE = 100

-- La ROM Poly fornita usa due buffer party distanti 0x258. A seconda della
-- scena uno dei due può essere vuoto: il bridge sceglie dinamicamente.
local POLY_HIGH_BUFFER = ROM_MAP.party_high
local POLY_LOW_BUFFER = ROM_MAP.party_low
-- Copie live usate dalla battaglia Poly: il record inizia con le statistiche
-- (non con la specie) e conserva il nome a +0x30.
-- Facoltative: senza, il bridge usa le altre copie della lotta.
local POLY_BATTLE_PLAYER_INFO = ROM_MAP.battle_info
local POLY_BATTLE_ENEMY_INFO = ROM_MAP.battle_info and ROM_MAP.battle_info + 0x200
-- Copie live Poly aggiornate durante il turno: iniziano direttamente dalle
-- statistiche e quindi, come i record di compatibilità, hanno le mosse da
-- +0x0A (non dal +0x0C del BattleMon standard).
local POLY_LIVE_BATTLE_PLAYER = ROM_MAP.live_battle
local POLY_LIVE_BATTLE_ENEMY = ROM_MAP.live_battle + 0x88
-- Indirizzo misurato nei dump della ROM Poly: gMain è a 0x03006AEC e
-- inBattle è il bit 1 di gMain+0x439. Il valore è 0 fuori lotta e 2 nel
-- menu Fight/Bag/Pokémon/Run.
local POLY_MAIN_FLAGS = ROM_MAP.gmain + 0x439
-- Tabella BattleMove della ROM Poly. Ogni record è lungo 0x48 byte e inizia
-- con il puntatore al nome della mossa nella ROM. Leggerla evita di mantenere
-- una lista incompleta di ID (la hack usa mosse fino alla nona generazione).
local POLY_MOVE_DATA_BASE = ROM_MAP.move_table
local POLY_MOVE_DATA_SIZE = 0x48
-- Poly conserva il learnset di livello nel record dati della specie. Il
-- puntatore a una lista di coppie {mossa u16, livello u16} è a +0xA0.
-- Questi indirizzi sono ricavati dalla ROM Poly fornita, non da learnset
-- canonici esterni: in questo modo il tracker segue le modifiche di Poly.
local POLY_SPECIES_INFO_BASE = ROM_MAP.species_table
local POLY_SPECIES_INFO_SIZE = 0x110
local POLY_SPECIES_LEARNSET_OFFSET = 0xA0
local POLY_SPECIES_COUNT = 1572
-- Fallback BPRE retail per altre hack.
local RETAIL_PLAYER_PARTY_BASES = { 0x02024284, 0x02024280 }
local RETAIL_ENEMY_PARTY_BASES = { 0x0202402C, 0x02024028 }
local EWRAM_BASE = 0x02000000
local EWRAM_SIZE = 0x40000
local IWRAM_BASE = 0x03000000
local IWRAM_SIZE = 0x8000

-- Poly pubblica qui un piccolo pacchetto di telemetria per il proprio tracker.
-- E' una lettura soltanto: contiene l'ID abilità randomizzato del lead anche
-- fuori battaglia, quando PartyPokemon conserva ancora lo slot specie vecchio.
-- La finestra termina esattamente alla fine di EWRAM (0x02040000).
local POLY_TRACKER_LEAD_BASE = ROM_MAP.tracker_lead
local POLY_TRACKER_LEAD_SIZE = 0x300

local orders = {
    {0,1,2,3},{0,1,3,2},{0,2,1,3},{0,3,1,2},{0,2,3,1},{0,3,2,1},
    {1,0,2,3},{1,0,3,2},{2,0,1,3},{3,0,1,2},{2,0,3,1},{3,0,2,1},
    {1,2,0,3},{1,3,0,2},{2,1,0,3},{3,1,0,2},{2,3,0,1},{3,2,0,1},
    {1,2,3,0},{1,3,2,0},{2,1,3,0},{3,1,2,0},{2,3,1,0},{3,2,1,0}
}

-- Le abilità sono randomizzate da Poly per singolo Pokémon: il PartyPokemon
-- conserva soltanto il vecchio slot dell'abilità della specie, non l'ID
-- effettivo mostrato dalla ROM. Memorizziamo quindi solo gli ID provenienti
-- dal record live di battaglia, associandoli all'impronta completa del mon.
-- In questo modo restano visibili anche appena fuori dalla lotta senza
-- trasferirsi a un altro Pokémon con lo stesso nome o livello.
local live_ability_cache = {
    player = { signature = nil, ability = -1 },
    enemy = { signature = nil, ability = -1 },
    -- Per PID, l'abilità con cui ogni tuo Pokémon è entrato in lotta: quella vera, prima di Traccia, Baratto o di una Mega.
    entered = {}
}

-- mGBA usa metodi con ':'. Le operazioni sono mantenute senza librerie bit
-- per funzionare anche negli host Lua che non espongono bit/bit32.
local function u8(address) return emu:read8(address) end
local function u16(address) return emu:read16(address) end
local function u32(address) return emu:read32(address) end
-- Every emulator write and reset is checked against the actual loaded ROM.
-- Tutorial writes use this guard and additionally validate the tutorial variable.
local w8, w16, w32, guarded_reset, rom_is_supported
 do
local function create_guard(read32)
    assert(type(read32) == 'function', 'read32 required')
    local signatures = ROM_MAP.checks
    local guard = {}
    function guard:verified()
        for _, signature in ipairs(signatures) do
            local ok, value = pcall(read32, signature[1])
            if not ok or type(value) ~= 'number' or value % 4294967296 ~= signature[2] then
                return false
            end
        end
        return true
    end
    function guard:run(action)
        if type(action) ~= 'function' then return false, 'invalid action' end
        if not self:verified() then return false, 'ROM non riconosciuta' end
        local ok, result = pcall(action)
        if not ok then return false, result end
        return true, result
    end
    return guard
end

    local guard = create_guard(u32)
    rom_is_supported = function() return guard:verified() end
    local function perform(fn)
        local ok, result = guard:run(fn)
        if not ok then error(result) end
        return result
    end
    w8 = function(a, v) return perform(function() return emu:write8(a, v) end) end
    w16 = function(a, v) return perform(function() return emu:write16(a, v) end) end
    w32 = function(a, v) return perform(function() return emu:write32(a, v) end) end
    guarded_reset = function()
        local ok, result = guard:run(function() return emu:reset() end)
        if not ok then SCRIPT_BUFFER:clear(); SCRIPT_BUFFER:print("Reset bloccato: " .. tostring(result)) end
        return ok
    end
 end

local function game_reports_active_battle()
    return (u8(POLY_MAIN_FLAGS) % 4) >= 2
end

local function unsigned32(value)
    value = value % 4294967296
    if value < 0 then value = value + 4294967296 end
    return value
end

-- Coda di comandi interna di Poly: all'avvio il gioco scrive CMD_RANDOMIZER_SEED nel primo record.
-- Produttore, consumatore e seed della run stanno a distanza fissa prima della coda
-- (uguale nelle ROM di novembre, del 5/12 e del 15/12/2026, anche quando la coda si sposta).
local POLY_COMMAND_SEED = "CMD_RANDOMIZER_SEED"
local poly_queue_base, poly_queue_retry = nil, -1
local function poly_queue()
    if poly_queue_base or emu:currentFrame() < poly_queue_retry then return poly_queue_base end
    poly_queue_retry = emu:currentFrame() + 60
    local raw = emu:readRange(IWRAM_BASE, IWRAM_SIZE)
    if type(raw) ~= "string" then return nil end
    local at = raw:find(POLY_COMMAND_SEED .. "\0", 1, true)
    while at do
        local base = IWRAM_BASE + at - 1
        if (at - 1) % 4 == 0 and base - 0x103C >= IWRAM_BASE and u8(base - 0x102B) < 8 and u8(base - 0x102A) < 8 then
            poly_queue_base = base
            return base
        end
        at = raw:find(POLY_COMMAND_SEED .. "\0", at + 1, true)
    end
    -- Script caricato a run iniziata: il record del seed è già stato sovrascritto. Riconosci la
    -- coda dalla forma (8 record da 0x40 byte, ognuno "CMD_..." o vuoto) e dal seed che la precede,
    -- uguale a quello del salvataggio.
    local save = unsigned32(u32(ROM_MAP.saveblock1_ptr))
    if save < EWRAM_BASE or save + 0x3B6C > EWRAM_BASE + EWRAM_SIZE then return nil end
    local save_seed = unsigned32(u32(save + 0x3B68))
    if save_seed == 0 then return nil end
    at = raw:find("CMD_", 1, true)
    while at do
        if (at - 1) % 4 == 0 then
            for slot = 0, 7 do
                local base = IWRAM_BASE + at - 1 - slot * 0x40
                if base - 0x103C >= IWRAM_BASE and base + 0x200 <= IWRAM_BASE + IWRAM_SIZE
                    and unsigned32(u32(base - 0x103C)) == save_seed and u8(base - 0x102B) < 8 and u8(base - 0x102A) < 8 then
                    local shaped = true
                    for record = 0, 7 do
                        local first = u8(base + record * 0x40)
                        if first ~= 0 and emu:readRange(base + record * 0x40, 4) ~= "CMD_" then shaped = false; break end
                    end
                    if shaped then poly_queue_base = base; return base end
                end
            end
        end
        at = raw:find("CMD_", at + 1, true)
    end
    return nil
end
local function poly_command_vars()
    local base = poly_queue()
    if not base then return nil end
    return { queue = base, producer = base - 0x102B, consumer = base - 0x102A, seed = base - 0x103C }
end
local function poly_run_seed()
    local vars = poly_command_vars()
    return vars and unsigned32(u32(vars.seed)) or 0
end

local function bxor2(a, b)
    a, b = unsigned32(a), unsigned32(b)
    local result, power = 0, 1
    while a > 0 or b > 0 do
        local abit, bbit = a % 2, b % 2
        if abit ~= bbit then result = result + power end
        a, b, power = math.floor(a / 2), math.floor(b / 2), power * 2
    end
    return result
end

local function bxor(...)
    local result = 0
    for i = 1, select("#", ...) do result = bxor2(result, select(i, ...)) end
    return result
end

local function decoded_name(address, length)
    local value = {}
    for i = 0, (length or 10) - 1 do
        local c = u8(address + i)
        if c == 0xFF then break end
        if c >= 0xBB and c <= 0xD4 then
            value[#value + 1] = string.char(65 + c - 0xBB)
        elseif c >= 0xD5 and c <= 0xEE then
            value[#value + 1] = string.char(97 + c - 0xD5)
        elseif c >= 0xA1 and c <= 0xAA then
            value[#value + 1] = string.char(48 + c - 0xA1)
        elseif c == 0x00 then
            value[#value + 1] = " "
        elseif c == 0xAD then
            value[#value + 1] = "."
        elseif c == 0xAE then
            value[#value + 1] = "-"
        elseif c == 0xF0 then
            -- ':' e' un separatore nel protocollo del tracker; lo rendiamo
            -- uno spazio per nomi come Type: Null, senza scartare il record.
            value[#value + 1] = " "
        elseif c == 0xB3 or c == 0xB4 then
            -- Le due virgolette singole GBA vengono rese entrambe con
            -- l'apostrofo normale, leggibile anche dal font dell'overlay.
            value[#value + 1] = "'"
        else
            value[#value + 1] = "?"
        end
    end
    local name = table.concat(value):gsub("^%s*(.-)%s*$", "%1"):gsub("%s+", " ")
    return name ~= "" and name or "Pokémon"
end

local function decoded_move_name(move)
    -- Nella tabella della ROM ogni mossa punta alla sua stringa terminata da
    -- 0xFF. Gli ID letti dal Pokémon restano la fonte autorevole: il nome è
    -- solo una traduzione per l'overlay.
    if move == nil or move <= 0 or move > 2000 then return nil end
    local pointer = u32(POLY_MOVE_DATA_BASE + move * POLY_MOVE_DATA_SIZE)
    if pointer < 0x08000000 or pointer >= 0x0A000000 then return nil end

    local value = {}
    for i = 0, 23 do
        local c = u8(pointer + i)
        if c == 0xFF then break end
        if c >= 0xBB and c <= 0xD4 then
            value[#value + 1] = string.char(65 + c - 0xBB)
        elseif c >= 0xD5 and c <= 0xEE then
            value[#value + 1] = string.char(97 + c - 0xD5)
        elseif c >= 0xA1 and c <= 0xAA then
            value[#value + 1] = string.char(48 + c - 0xA1)
        elseif c == 0x00 then
            value[#value + 1] = " "
        elseif c == 0xAB then
            value[#value + 1] = "!"
        elseif c == 0xAC then
            value[#value + 1] = "?"
        elseif c == 0xAD then
            value[#value + 1] = "."
        elseif c == 0xAE then
            value[#value + 1] = "-"
        elseif c == 0xB3 or c == 0xB4 then
            value[#value + 1] = "'"
        elseif c == 0xB8 then
            value[#value + 1] = ","
        elseif c == 0xBA then
            value[#value + 1] = "/"
        elseif c == 0xF0 then
            value[#value + 1] = ":"
        else
            value[#value + 1] = "?"
        end
    end
    local name = table.concat(value):gsub("^%s*(.-)%s*$", "%1")
    -- Il formato di scambio usa virgola, punto e virgola e due punti come
    -- separatori: un nome non può quindi contenerli letteralmente.
    name = name:gsub("[,;:]", " ")
    return name ~= "" and name or nil
end

local function decoded_move_base_pp(move)
    if move == nil or move <= 0 or move > 2000 then return nil end
    -- La struttura estesa di Poly conserva il PP base al byte +0x0E. È lo
    -- stesso valore che appare nella pagina mosse della ROM prima dei PP Up.
    local pp = u8(POLY_MOVE_DATA_BASE + move * POLY_MOVE_DATA_SIZE + 0x0E)
    return pp > 0 and pp or nil
end

-- Il nome mostrato nel BattleMon non sempre porta con sé l'ID specie: nelle
-- copie live di Poly tale campo può essere 0. I record specie della ROM però
-- contengono il nome a +0x38, perciò costruiamo un indice una sola volta e
-- ricaviamo in modo affidabile la tabella dei livelli dal nome visibile.
local function normalized_species_name(name)
    return (name or ""):upper():gsub("[^A-Z0-9]", "")
end

local find_species_for_learnset
-- Gli indici appartengono solo al resolver: delimitarne lo scope mantiene
-- il bridge entro il limite di 200 variabili locali del compilatore Lua.
do
local species_name_index = {}
local species_name_pointer = {}
local species_short_index = {}
local species_short_pointer = {}
local species_name_index_built = false
local species_level_signatures = {}

-- Le forme possono avere puntatori diversi ma la stessa sequenza di livelli.
-- Se differiscono realmente, un nome senza ID specie non basta a sceglierle.
local function species_level_signature(pointer)
    local cached = species_level_signatures[pointer]
    if cached ~= nil then return cached or nil end
    if pointer < 0x08000000 or pointer + 80 * 4 > 0x0A000000 then
        species_level_signatures[pointer] = false
        return nil
    end
    local levels = {}
    for index = 0, 79 do
        local move, level = u16(pointer + index * 4), u16(pointer + index * 4 + 2)
        if move == 0xFFFF then
            local signature = table.concat(levels, ":")
            species_level_signatures[pointer] = signature
            return signature
        end
        if move > 0 and level > 1 and level <= 100 then levels[#levels + 1] = level end
    end
    species_level_signatures[pointer] = false
    return nil
end

local function index_species_name(index, pointers, key, species, pointer)
    if key == "" or key == "POKMON" then return end
    if index[key] == nil then
        index[key], pointers[key] = species, pointer
    elseif index[key] ~= false and pointers[key] ~= pointer then
        local old_levels = species_level_signature(pointers[key])
        local new_levels = species_level_signature(pointer)
        if old_levels == nil or new_levels == nil or old_levels ~= new_levels then
            index[key] = false
        end
    end
end

local function decoded_species_table_name(species)
    if species == nil or species < 1 or species > POLY_SPECIES_COUNT then return nil end
    local record = POLY_SPECIES_INFO_BASE + ((species - 1) * POLY_SPECIES_INFO_SIZE)
    -- Il campo nome della tabella ROM è lungo 13 byte; i soprannomi party
    -- restano invece limitati a 10 byte. Non troncare il nome ROM a 10.
    return decoded_name(record + 0x38, 13)
end

find_species_for_learnset = function(mon)
    if mon == nil then return nil end
    local wanted = normalized_species_name(mon.name)
    if wanted == "" then return nil end

    -- Usa l'ID quando è davvero coerente con il nome: è il percorso rapido
    -- per le strutture PartyPokemon complete.
    if mon.species and mon.species >= 1 and mon.species <= POLY_SPECIES_COUNT then
        local rom_name = decoded_species_table_name(mon.species)
        if normalized_species_name(rom_name) == wanted
            or normalized_species_name(rom_name:sub(1, 10)) == wanted then
            return mon.species
        end
    end

    if not species_name_index_built then
        for species = 1, POLY_SPECIES_COUNT do
            local name = decoded_species_table_name(species)
            local key = normalized_species_name(name)
            local record = POLY_SPECIES_INFO_BASE + ((species - 1) * POLY_SPECIES_INFO_SIZE)
            local pointer = u32(record + POLY_SPECIES_LEARNSET_OFFSET)
            index_species_name(species_name_index, species_name_pointer, key, species, pointer)
            local short_key = normalized_species_name(name:sub(1, 10))
            index_species_name(species_short_index, species_short_pointer, short_key, species, pointer)
        end
        species_name_index_built = true
    end
    return species_name_index[wanted] or species_short_index[wanted] or nil
end
end

local function decoded_next_level_move(species, current_level)
    if species == nil or current_level == nil
        or species < 1 or species > POLY_SPECIES_COUNT
        or current_level < 1 or current_level >= 100 then
        return nil
    end

    local record = POLY_SPECIES_INFO_BASE + ((species - 1) * POLY_SPECIES_INFO_SIZE)
    local pointer = u32(record + POLY_SPECIES_LEARNSET_OFFSET)
    if pointer < 0x08000000 or pointer >= 0x0A000000 then return nil end

    -- Ogni specie ha al massimo poche decine di mosse. Il limite protegge da
    -- eventuali puntatori corrotti senza rallentare gli aggiornamenti live.
    for index = 0, 79 do
        local entry = pointer + (index * 4)
        local move, learn_level = u16(entry), u16(entry + 2)
        if move == 0xFFFF then break end
        -- Il livello 0 è una mossa appresa nell'evoluzione: non è una futura
        -- mossa level-up e quindi non compare nel riquadro "NEXT MOVE".
        if move > 0 and learn_level > current_level and learn_level <= 100 then
            -- In Kaizo ci serve il livello; l'ID statico della mossa viene
            -- poi randomizzato dalla run. Non scartare un level-up solo
            -- perché quella vecchia voce ROM non ha un nome BattleMove.
            return { move = move, level = learn_level, name = decoded_move_name(move) }
        end
    end
    return nil
end

-- Poly conserva nella ROM la scaletta dei livelli, ma sceglie la mossa
-- concreta soltanto quando il level-up avviene. Esporre tutta la sequenza
-- permette quindi al tracker di mostrare la stessa griglia di livelli del
-- tracker originale senza inventare il nome di una mossa futura.
local function decoded_level_up_levels(species)
    if species == nil or species < 1 or species > POLY_SPECIES_COUNT then
        return {}
    end

    local record = POLY_SPECIES_INFO_BASE + ((species - 1) * POLY_SPECIES_INFO_SIZE)
    local pointer = u32(record + POLY_SPECIES_LEARNSET_OFFSET)
    if pointer < 0x08000000 or pointer >= 0x0A000000 then return {} end

    local levels = {}
    for index = 0, 79 do
        local entry = pointer + (index * 4)
        local move, learn_level = u16(entry), u16(entry + 2)
        if move == 0xFFFF then break end
        -- Le entry di livello 1 costituiscono il moveset iniziale. Manteniamo
        -- invece ordine e duplicati dei veri level-up: Mewtwo, per esempio,
        -- ha due entry al livello 57 anche nel tracker di Poly.
        if move > 0 and learn_level > 1 and learn_level <= 100 then
            levels[#levels + 1] = learn_level
        end
    end
    return levels
end

local function serialize_next_level_move(mon)
    if mon == nil then return "" end
    local species = find_species_for_learnset(mon)
    local next_move = decoded_next_level_move(species, mon.level)
    if next_move == nil then return "" end
    -- Kaizo randomizza la mossa assegnata a ogni livello durante la run. La
    -- tabella ROM ci dà quindi il livello esatto, ma il suo ID mossa statico
    -- non è quello che il gioco assegnerà davvero (es. Hydrapple al 16).
    -- Comunichiamo onestamente il prossimo level-up, senza un nome falso.
    return next_move.level .. ":0:RANDOM MOVE"
end

local function serialize_level_up_schedule(mon)
    if mon == nil then return "" end
    local species = find_species_for_learnset(mon)
    local levels = decoded_level_up_levels(species)
    if #levels == 0 then return "" end
    local serialized = {}
    for _, level in ipairs(levels) do
        serialized[#serialized + 1] = tostring(level)
    end
    return table.concat(serialized, ":")
end

local function serialized_move(move, pp, pp_bonuses, slot)
    local base_pp = decoded_move_base_pp(move)
    local pp_up_count = 0
    if pp_bonuses ~= nil and slot ~= nil then
        pp_up_count = math.floor(pp_bonuses / (4 ^ slot)) % 4
    end
    -- Ogni PP Up aggiunge il 20% del PP base; questa è la stessa formula
    -- mostrata dal menu riepilogo della ROM, con arrotondamento intero.
    local max_pp = base_pp and (base_pp + math.floor(base_pp * 20 * pp_up_count / 100)) or nil
    -- Lo slot è incluso dalla R41. Serve per distinguere una mossa realmente
    -- assente dalla copia BattleMon da una mossa che Poly ha temporaneamente
    -- nascosto durante l'aggiornamento della RAM.
    return move .. ":" .. (pp == nil and "" or pp) .. ":" .. (max_pp == nil and "" or max_pp)
        .. ":" .. (decoded_move_name(move) or "") .. ":" .. (slot == nil and "" or slot)
end

local function serialized_empty_slot(pp, slot)
    -- ID 0 indica soltanto uno slot BattleMon vuoto/nascosto. Non viene mai
    -- inviato all'overlay come una vera mossa: serve solo al merge interno.
    return "0:" .. (pp == nil and "" or pp) .. ":::" .. (slot == nil and "" or slot)
end

local function substruct_position(personality, wanted)
    local order = orders[(personality % 24) + 1]
    -- La tabella contiene già l'indice fisico del blocco (Growth, Attacks,
    -- EV/Contest, Misc) nella struttura cifrata. Cercare il valore inverso
    -- qui leggeva il blocco sbagliato: il dump conferma che checksum e RAM
    -- erano corretti, ma specie/mosse venivano decifrate dall'offset errato.
    return order[wanted + 1]
end

local function decrypted_word(address, offset, key)
    return bxor(u32(address + 0x20 + offset), key)
end

local function decrypted_u16(address, offset, key)
    local word_offset = math.floor(offset / 4) * 4
    local word = decrypted_word(address, word_offset, key)
    if (offset % 4) == 0 then return word % 65536 end
    return math.floor(word / 65536) % 65536
end

-- In questa build SpeciesInfo usa tre ID abilità a 16 bit, a +0x24.
-- Poly però randomizza l'abilità effettiva per ogni incontro/run: il vecchio
-- slot cifrato del PartyPokemon non identifica più l'abilità visualizzata
-- nella pagina Skills. L'ID attendibile arriva dal record live di battaglia.
local function species_ability(species, ability_slot)
    if species == nil or species < 1 or species > POLY_SPECIES_COUNT then return 0 end
    local slot = math.floor(ability_slot or 0) % 3
    local record = POLY_SPECIES_INFO_BASE + ((species - 1) * POLY_SPECIES_INFO_SIZE)
    return u16(record + 0x24 + (slot * 2))
end

-- Natura cambiata in gioco (l'NPC delle nature, come le mente di pokeemerald-expansion): la ROM
-- la calcola come (personality % 25) XOR i 5 bit alti del byte +0x12, dove i 3 bassi sono la
-- lingua (GetBoxMonData, 0x0818AC6E nella patch del 15/12). I record di lotta non hanno quel
-- byte: usano la natura vista nella squadra per lo stesso personality.
local natures = { seen = {} }
function natures.party(personality, language_byte)
    local nature = bxor(personality % 25, math.floor(language_byte / 8))
    if nature > 24 then nature = personality % 25 end
    natures.seen[personality] = nature
    return nature
end
function natures.battle(personality)
    return natures.seen[personality] or personality % 25
end

-- Le ROM di Poly calcolano lo shiny in GetBoxMonData (MON_DATA_IS_SHINY):
-- XOR<8, invertito dal bit 6 del byte +0x1F (shinyModifier). Il launcher
-- ritrova quel codice in ogni settimana e ne scrive le parole nella mappa:
-- il bit in più si usa solo se la ROM caricata le ha ancora uguali.
do
    local getter = ROM_MAP.shiny
    function natures.shiny(personality, ot_id, flags)
        local value = bxor(ot_id % 65536, math.floor(ot_id / 65536), personality % 65536, math.floor(personality / 65536))
        local base = value < 8 and 1 or 0
        if type(getter) ~= "table" or #getter == 0 then return base, false end
        for _, word in ipairs(getter) do
            local ok, same = pcall(function() return u32(word[1]) % 4294967296 == word[2] end)
            if not ok or not same then return base, false end
        end
        return bxor(base, math.floor(flags / 64) % 2), true
    end
end

local function party_ability(address, personality, key, species)
    -- Non pubblicare il fallback statico: sarebbe un'abilità sbagliata per
    -- la randomizzazione di Poly. Viene sostituita dal campo live appena il
    -- Pokémon è stato visto nella RAM di battaglia.
    return -1
end

local function read_mon(address)
    local personality = unsigned32(u32(address))
    local ot_id = unsigned32(u32(address + 4))
    if personality == 0 then return nil end
    local key = bxor(personality, ot_id)
    local checksum = 0
    for offset = 0, 46, 2 do -- tutti i 24 valori da 16 bit: senza l'ultimo, metà dei Pokémon non risultava mai verificata
        checksum = (checksum + decrypted_u16(address, offset, key)) % 65536
    end
    if checksum ~= u16(address + 0x1C) then return nil end

    local growth = substruct_position(personality, 0) * 12
    local attacks = substruct_position(personality, 1) * 12
    local species = decrypted_u16(address, growth, key) % 2048
    if species == 0 then return nil end

    local moves = {}
    local pp_bonuses = decrypted_u16(address, growth + 8, key) % 256
    local pp_word = decrypted_word(address, attacks + 8, key)
    for i = 0, 3 do
        local move = decrypted_u16(address, attacks + (i * 2), key)
        local pp = math.floor(pp_word / (256 ^ i)) % 256
        if move ~= 0 then
            moves[#moves + 1] = serialized_move(move, pp, pp_bonuses, i)
        end
    end

    local shiny, shiny_verified = natures.shiny(personality, ot_id, u8(address + 0x1F))
    return {
        name = decoded_name(address + 8), species = species, personality = personality, level = u8(address + 0x54),
        hp = u16(address + 0x56), max_hp = u16(address + 0x58),
        atk = u16(address + 0x5A), def = u16(address + 0x5C), spe = u16(address + 0x5E),
        spa = u16(address + 0x60), spd = u16(address + 0x62), nature = natures.party(personality, u8(address + 0x12)),
        shiny = shiny, shiny_verified = shiny_verified, party_verified = true, item = decrypted_u16(address, growth + 2, key), ability = party_ability(address, personality, key, species),
        status1 = unsigned32(u32(address + 0x50)),
        moves = table.concat(moves, ";")
    }
end

-- Durante la chiusura di una cattura la hack può lasciare per pochi frame una
-- copia PartyPokemon con checksum transitorio. La struttura conserva però
-- nome, dati cifrati, PS e statistiche validi. Questo lettore è usato solo
-- dal campionamento del cambio di buffer alto, mai dalla lettura normale.
local function read_poly_capture_copy(address)
    local personality = unsigned32(u32(address))
    if personality == 0 then return nil end
    local name = decoded_name(address + 8)
    local level, hp, max_hp = u8(address + 0x54), u16(address + 0x56), u16(address + 0x58)
    local atk, def, spe = u16(address + 0x5A), u16(address + 0x5C), u16(address + 0x5E)
    local spa, spd = u16(address + 0x60), u16(address + 0x62)
    if name == "Pokémon" or name:find("%?") or level < 1 or level > 100
        or max_hp < 1 or hp > max_hp or atk < 1 or def < 1 or spe < 1 or spa < 1 or spd < 1 then return nil end

    local ot_id = unsigned32(u32(address + 4))
    local key = bxor(personality, ot_id)
    local growth = substruct_position(personality, 0) * 12
    local attacks = substruct_position(personality, 1) * 12
    local moves, pp_word = {}, decrypted_word(address, attacks + 8, key)
    local pp_bonuses = decrypted_u16(address, growth + 8, key) % 256
    for i = 0, 3 do
        local move = decrypted_u16(address, attacks + (i * 2), key)
        local pp = math.floor(pp_word / (256 ^ i)) % 256
        if move > 0 and move <= 5000 then moves[#moves + 1] = serialized_move(move, pp, pp_bonuses, i) end
    end
    return {
        name = name, species = decrypted_u16(address, growth, key) % 2048, personality = personality, level = level,
        hp = hp, max_hp = max_hp, atk = atk, def = def, spe = spe, spa = spa, spd = spd,
        -- Personalità, allenatore e byte +0x1F non sono cifrati: lo shiny si mostra anche con il checksum provvisorio.
        -- Senza shiny_verified, però, Pokédex e storico aspettano la copia valida.
        nature = natures.party(personality, u8(address + 0x12)), shiny = natures.shiny(personality, ot_id, u8(address + 0x1F)), item = decrypted_u16(address, growth + 2, key), ability = party_ability(address, personality, key, decrypted_u16(address, growth, key) % 2048),
        status1 = unsigned32(u32(address + 0x50)),
        moves = table.concat(moves, ";")
    }
end

-- Helper per analizzare le copie EWRAM senza effettuare migliaia di chiamate
-- singole all'emulatore. Devono essere dichiarati prima dei lettori buffer,
-- così Lua li cattura come locali nelle relative closure.
local function buffer_u8(buffer, offset)
    return string.byte(buffer, offset + 1) or 0
end

local function buffer_u16(buffer, offset)
    return buffer_u8(buffer, offset) + (buffer_u8(buffer, offset + 1) * 256)
end

local function buffer_u32(buffer, offset)
    return buffer_u16(buffer, offset) + (buffer_u16(buffer, offset + 2) * 65536)
end

-- In battaglia la hack può usare buffer party temporanei diversi. I due
-- combattenti mostrati a schermo sono però sempre copie BattlePokemon non
-- cifrate: specie/stat/PS/mosse iniziano agli stessi offset Gen 3.
local BATTLE_MON_STRIDES = { 0x58, 0x5C, 0x60, 0x64, 0x68 }

local function decode_battle_name(read_byte, start)
    local value = {}
    for i = 0, 14 do
        local c = read_byte(start + i)
        if c == 0xFF then break end
        if c >= 0xBB and c <= 0xD4 then
            value[#value + 1] = string.char(65 + c - 0xBB)
        elseif c >= 0xD5 and c <= 0xEE then
            value[#value + 1] = string.char(97 + c - 0xD5)
        elseif c >= 0xA1 and c <= 0xAA then
            value[#value + 1] = string.char(48 + c - 0xA1)
        elseif c == 0x00 then
            value[#value + 1] = " "
        elseif c == 0xAD then
            value[#value + 1] = "."
        elseif c == 0xAE then
            value[#value + 1] = "-"
        elseif c == 0xF0 then
            value[#value + 1] = " "
        elseif c == 0xB3 or c == 0xB4 then
            value[#value + 1] = "'"
        else
            value[#value + 1] = "?"
        end
    end
    local name = table.concat(value):gsub("^%s*(.-)%s*$", "%1"):gsub("%s+", " ")
    return name ~= "" and name or "Pokémon"
end

local function valid_battle_values(species, level, hp, max_hp, atk, def, spe, spa, spd, allow_zero_species)
    -- Le hack con Pokédex espanso possono usare ID interni superiori a quelli
    -- della cartuccia originale: non applicare qui il limite delle 386 specie.
    return (species > 0 or allow_zero_species)
        and level >= 1 and level <= 100
        and max_hp >= 1 and max_hp <= 1999 and hp >= 0 and hp <= max_hp
        and atk >= 1 and atk <= 1999 and def >= 1 and def <= 1999
        and spe >= 1 and spe <= 1999 and spa >= 1 and spa <= 1999 and spd >= 1 and spd <= 1999
end

local function read_battle_mon(address, allow_zero_species)
    local species = u16(address)
    local atk, def, spe = u16(address + 2), u16(address + 4), u16(address + 6)
    local spa, spd = u16(address + 8), u16(address + 10)
    local hp, level, max_hp = u16(address + 0x28), u8(address + 0x2A), u16(address + 0x2C)
    if not valid_battle_values(species, level, hp, max_hp, atk, def, spe, spa, spd, allow_zero_species) then return nil end
    local moves = {}
    local pp_bonuses = u8(address + 0x3B)
    for i = 0, 3 do
        local move, pp = u16(address + 0x0C + (i * 2)), u8(address + 0x24 + i)
        if move > 0 and move <= 5000 and pp <= 99 then
            moves[#moves + 1] = serialized_move(move, pp, pp_bonuses, i)
        elseif move == 0 and pp <= 99 then
            moves[#moves + 1] = serialized_empty_slot(pp, i)
        end
    end
    local personality = unsigned32(u32(address + 0x48))
    return {
        name = decode_battle_name(u8, address + 0x30), species = species, personality = personality, level = level,
        hp = hp, max_hp = max_hp, atk = atk, def = def, spe = spe, spa = spa, spd = spd,
        nature = natures.battle(personality), shiny = 0, item = u16(address + 0x2E), ability = u16(address + 0x20), moves = table.concat(moves, ";")
    }
end

-- Manteniamo tutti i dati già verificati nel buffer PartyPokemon e sostituiamo
-- soltanto i PS con quelli della struttura live. Il confronto impedisce che
-- una struttura residua della battaglia precedente venga attribuita al nemico.
local function same_mon_identity(first, second)
    return first ~= nil and second ~= nil
        and first.name:upper() == second.name:upper()
        and first.level == second.level
end

-- Un level-up rende diverse le statistiche e il livello delle due copie.
-- Il PID non nullo identifica lo stesso esemplare senza richiedere che il
-- vecchio record di compatibilità abbia già ricevuto l'aggiornamento.
local function same_player_pid(first, second)
    if first == nil or second == nil or first.personality == nil
        or second.personality == nil or first.personality == 0
        or first.personality ~= second.personality then return false end
    local a, b = normalized_species_name(first.name), normalized_species_name(second.name)
    if a == b then return true end
    local short, long = a, b
    if #a > #b then short, long = b, a end
    return #short >= 9 and #short <= 10 and long:sub(1, #short) == short
end

-- Per l'abilità non basta nome + livello: due copie o incontri distinti
-- possono coincidere. Le cinque statistiche e i PS massimi restano stabili
-- durante il combattimento e formano una firma sicura senza includere i PS
-- correnti, che invece cambiano a ogni turno.
local function same_ability_identity(first, second)
    return first ~= nil and second ~= nil
        and normalized_species_name(first.name) == normalized_species_name(second.name)
        and first.level == second.level and first.max_hp == second.max_hp
        and first.atk == second.atk and first.def == second.def
        and first.spa == second.spa and first.spd == second.spd
        and first.spe == second.spe
        and (first.personality == nil or first.personality == 0
            or second.personality == nil or second.personality == 0
            or first.personality == second.personality)
end

-- PartyPokemon conserva il soprannome entro il limite GBA di dieci byte.
-- Alcune specie moderne, per esempio "WALKING WAKE", arrivano quindi dal
-- PartyPokemon come "WALKING WA" mentre il BattleMon compatto conserva il
-- nome intero. Questa equivalenza vale soltanto per la fusione istantanea
-- dell'abilità live: cache e trasferimento cattura continuano a usare la
-- firma stretta esistente, così un prefisso non può contaminare un altro mon.
local function same_live_ability_identity(first, second)
    if same_ability_identity(first, second) then return true end
    if first == nil or second == nil then return false end
    local first_name = normalized_species_name(first.name)
    local second_name = normalized_species_name(second.name)
    local shorter, longer = first_name, second_name
    if #second_name < #first_name then shorter, longer = second_name, first_name end
    -- Dopo la rimozione degli spazi il prefisso della stringa GBA può essere
    -- lungo nove o dieci caratteri ("WALKING WA" -> "WALKINGWA").
    if #shorter < 9 or #shorter > 10 or #longer <= #shorter
        or longer:sub(1, #shorter) ~= shorter then
        return false
    end
    -- Un prefisso è accettabile solo con l'impronta completa e PID non nullo
    -- uguale: nome, livello e statistiche da soli non identificano una
    -- cattura/lotta in modo abbastanza sicuro.
    return first.level == second.level and first.max_hp == second.max_hp
        and first.atk == second.atk and first.def == second.def
        and first.spa == second.spa and first.spd == second.spd
        and first.spe == second.spe
        and first.personality ~= nil and first.personality > 0
        and second.personality ~= nil and second.personality > 0
        and first.personality == second.personality
end

local function ability_signature(mon)
    if mon == nil or mon.name == nil then return nil end
    local signature = normalized_species_name(mon.name) .. "|" .. tostring(mon.level) .. "|"
        .. tostring(mon.max_hp) .. "|" .. tostring(mon.atk) .. "|"
        .. tostring(mon.def) .. "|" .. tostring(mon.spa) .. "|"
        .. tostring(mon.spd) .. "|" .. tostring(mon.spe)
    if mon.personality ~= nil and mon.personality > 0 then
        signature = signature .. "|" .. tostring(mon.personality)
    end
    return signature
end

local function remember_live_ability(side, mon)
    if side == nil or mon == nil or mon.ability == nil
        or mon.ability < 1 or mon.ability > 319 then return end
    local signature = ability_signature(mon)
    if signature == nil then return end
    live_ability_cache[side] = { signature = signature, ability = mon.ability }
end

local function apply_cached_live_ability(mon, side)
    if mon == nil or side == nil then return mon end
    local cached = live_ability_cache[side]
    if cached and cached.ability and cached.ability > 0
        and cached.signature == ability_signature(mon) then
        mon.ability = cached.ability
    end
    return mon
end

-- Fuori battaglia il PartyPokemon non espone l'abilità randomizzata. Poly
-- però aggiorna il suo pacchetto tracker con LEAD_ABILITY e con una firma
-- del lead. Confrontiamo natura, PS massimi e le cinque statistiche, oltre
-- al livello quando presente, prima di usare l'ID. La telemetria non espone
-- il PID: due esemplari con statistiche identiche possono essere ambigui.
local function tracker_lead_ability(mon)
    if mon == nil then return nil end
    local raw = emu:readRange(POLY_TRACKER_LEAD_BASE, POLY_TRACKER_LEAD_SIZE)
    if type(raw) ~= "string" or #raw < POLY_TRACKER_LEAD_SIZE then return nil end
    -- Il buffer è riutilizzato: messaggi diversi sono separati da NUL.
    -- Non associare mai l'abilità di un frammento alle statistiche di un
    -- altro. Alcuni messaggi completi non contengono LEAD_LEVEL.
    local result = nil
    for packet in raw:gmatch("[^%z]+") do
        local ability = tonumber(packet:match("LEAD_ABILITY;(%d+)|"))
        local hp, max_hp = packet:match("LEAD_HP;(%d+)|(%d+)")
        local stat_hp, atk, def, spa, spd, spe = packet:match(
            "LEAD_STATS;(%d+)|(%d+)|(%d+)|(%d+)|(%d+)|(%d+)")
        hp, max_hp = tonumber(hp), tonumber(max_hp)
        stat_hp, atk, def, spa, spd, spe = tonumber(stat_hp), tonumber(atk), tonumber(def),
            tonumber(spa), tonumber(spd), tonumber(spe)
        local consistent, nature_seen, ability_count, stats_count, hp_count = true, false, 0, 0, 0
        for value in packet:gmatch("LEAD_ABILITY;(%d+)|") do
            ability_count = ability_count + 1
            if tonumber(value) ~= ability then consistent = false end
        end
        for value in packet:gmatch("LEAD_NATURE;(%d+)|") do
            nature_seen = true
            if tonumber(value) ~= mon.nature then consistent = false end
        end
        for value in packet:gmatch("LEAD_LEVEL;(%d+)") do
            if tonumber(value) ~= mon.level then consistent = false end
        end
        for _ in packet:gmatch("LEAD_STATS;") do stats_count = stats_count + 1 end
        for _ in packet:gmatch("LEAD_HP;") do hp_count = hp_count + 1 end
        if consistent and nature_seen and ability_count == 1 and stats_count == 1 and hp_count == 1
            and ability and ability >= 1 and ability <= 319
            and hp and max_hp and hp == mon.hp and hp <= max_hp and max_hp == mon.max_hp and stat_hp == mon.max_hp
            and atk == mon.atk and def == mon.def and spa == mon.spa and spd == mon.spd and spe == mon.spe then
            if result and result ~= ability then return nil end
            result = ability
        end
    end
    return result
end

local function merge_tracker_lead_ability(mon, outside_battle)
    -- Il BattleMon è la fonte live più diretta; la telemetria può essere
    -- rimasta indietro dopo un cambio temporaneo dell'abilità in battaglia.
    -- Fuori lotta invece vince la telemetria: l'abilità ricordata dalla lotta
    -- può essere quella copiata con Trace (o scambiata), non quella vera.
    if mon == nil or (mon.ability and mon.ability > 0 and not outside_battle) then return mon end
    local ability = tracker_lead_ability(mon)
    if ability ~= nil then
        mon.ability = ability
        remember_live_ability("player", mon)
    end
    return mon
end

-- Una cattura non può essere identificata con il solo nome/livello: in una
-- run possono comparire due esemplari uguali. Per spostare l'abilità live
-- dell'avversario nella cache del giocatore pretendiamo la firma completa e
-- lo stesso personality non nullo. Quest'ultimo è conservato sia nel record
-- live Poly sia nella PartyPokemon appena creata dalla cattura.
local function same_captured_mon_identity(player, enemy)
    if not same_ability_identity(player, enemy) then return false end
    -- A differenza della cache ordinaria, qui anche i PS correnti sono
    -- stabili: la cattura conserva esattamente i PS dell'avversario.
    if player.hp ~= enemy.hp then return false end
    if player.personality == nil or player.personality == 0
        or enemy.personality == nil or enemy.personality == 0
        or player.personality ~= enemy.personality then
        return false
    end
    -- I record live compatti non espongono sempre la specie (0). Quando
    -- entrambi gli ID sono disponibili devono però concordare anch'essi.
    if player.species and player.species > 0 and enemy.species and enemy.species > 0
        and player.species ~= enemy.species then
        return false
    end
    return true
end

-- Copia solo i campi stabili che compongono la firma; non tratteniamo una
-- reference al BattleMon, che la ROM può riscrivere nel frame successivo.
local function captured_enemy_snapshot(mon)
    if mon == nil then return nil end
    return {
        name = mon.name, species = mon.species, personality = mon.personality,
        level = mon.level, hp = mon.hp, max_hp = mon.max_hp,
        atk = mon.atk, def = mon.def, spa = mon.spa, spd = mon.spd, spe = mon.spe,
        ability = mon.ability
    }
end

-- Trasferisce l'abilità soltanto dopo la verifica stretta sopra. La cache
-- viene indicizzata con la firma del nuovo PartyPokemon, non con quella
-- dell'avversario residuo, quindi non può contaminare un futuro incontro.
local function transfer_captured_enemy_ability(player, enemy)
    if not same_captured_mon_identity(player, enemy)
        or enemy.ability == nil or enemy.ability < 1 or enemy.ability > 319 then
        return false
    end
    local player_signature = ability_signature(player)
    local enemy_signature = ability_signature(enemy)
    if player_signature == nil or player_signature ~= enemy_signature then return false end
    live_ability_cache.player = { signature = player_signature, ability = enemy.ability }
    player.ability = enemy.ability
    return true
end

-- Dopo la cattura possono coesistere fino a tre copie del vecchio nemico.
-- La guardia è la preferita perché è stata fotografata durante la lotta;
-- i record live/residui sono soltanto un recupero sicuro dopo un reload del
-- bridge. Ogni candidato passa comunque la stessa verifica completa.
local function restore_captured_enemy_ability(player, guard, live_enemy, remembered_enemy, residual_enemy)
    if transfer_captured_enemy_ability(player, guard) then return true end
    if transfer_captured_enemy_ability(player, live_enemy) then return true end
    if transfer_captured_enemy_ability(player, remembered_enemy) then return true end
    if transfer_captured_enemy_ability(player, residual_enemy) then return true end
    return false
end

-- Un Pokémon appena catturato eredita nome, livello, PS e statistiche del
-- selvatico, mentre la RAM di battaglia conserva ancora una copia con un ID
-- interno diverso. La hack può riscrivere i PP durante la cattura, quindi le
-- mosse non sono una firma affidabile; le sei statistiche invece restano
-- identiche tra la copia catturata e il BattleMon residuo.
local function looks_like_captured_residue(player, enemy)
    return same_mon_identity(player, enemy)
        and player.species ~= enemy.species
        and player.hp == enemy.hp and player.max_hp == enemy.max_hp
        and player.atk == enemy.atk and player.def == enemy.def
        and player.spa == enemy.spa and player.spd == enemy.spd
        and player.spe == enemy.spe
end

local function serialized_move_id(entry)
    return tonumber((entry or ""):match("^(%d+):"))
end

local function serialized_move_slot(entry)
    return tonumber((entry or ""):match("^[^:]*:[^:]*:[^:]*:[^:]*:(%d+)$"))
end

local function serialized_move_with_slot(entry, slot)
    if slot == nil then return entry end
    return (entry or ""):gsub("^(%d+:[^:]*:[^:]*:[^:]*:)%d+$", "%1" .. slot)
end

local function has_same_complete_move_set(party_entries, live_entries)
    if #party_entries ~= #live_entries or #party_entries == 0 then return false end
    local counts = {}
    for _, entry in ipairs(party_entries) do
        local move = serialized_move_id(entry)
        if move == nil or move <= 0 then return false end
        counts[move] = (counts[move] or 0) + 1
    end
    for _, entry in ipairs(live_entries) do
        local move = serialized_move_id(entry)
        if move == nil or move <= 0 or counts[move] == nil or counts[move] == 0 then return false end
        counts[move] = counts[move] - 1
    end
    for _, count in pairs(counts) do
        if count ~= 0 then return false end
    end
    return true
end

local function serialized_move_zero_pp(entry)
    -- Poly può nascondere una mossa (in particolare una mossa curativa)
    -- azzerandone l'ID solo nella copia BattleMon. Il record resta noto, ma
    -- per il tracker il PP corretto è zero.
    return (entry or ""):gsub("^(%d+):[^:]*:", "%1:0:")
end

local function split_serialized_moves(value)
    local result = {}
    for entry in (value or ""):gmatch("[^;]+") do
        result[#result + 1] = entry
    end
    return result
end

local function serialized_move_count(value)
    local count = 0
    for _, entry in ipairs(split_serialized_moves(value)) do
        if (serialized_move_id(entry) or 0) > 0 then count = count + 1 end
    end
    return count
end

local function merge_live_moves(party_moves, live_moves, missing_means_zero)
    local party_entries = split_serialized_moves(party_moves)
    local live_entries = split_serialized_moves(live_moves)
    if #party_entries == 0 or #live_entries == 0 then return party_moves end
    -- Riordinare le mosse nel menu aggiorna subito PartyPokemon, mentre la
    -- copia BattleMon può rimanere un frame (o una lotta) indietro. Se le
    -- quattro mosse sono le stesse, l'ordine della squadra è l'autorità;
    -- prendiamo comunque i PP aggiornati dalla copia live.
    local preserve_party_slots = has_same_complete_move_set(party_entries, live_entries)

    local merged, used_live = {}, {}
    for _, party_entry in ipairs(party_entries) do
        local party_id, party_slot, match_index = serialized_move_id(party_entry), serialized_move_slot(party_entry), nil
        for index, live_entry in ipairs(live_entries) do
            local live_id, live_slot = serialized_move_id(live_entry), serialized_move_slot(live_entry)
            local same_move = live_id ~= nil and live_id > 0 and live_id == party_id
            -- Quando si sceglie una nuova mossa, Poly scrive il nuovo ID
            -- nello stesso slot prima di aggiornare la copia Party. Non è
            -- un "buco" da colmare: è una sostituzione reale e va preferita
            -- subito, altrimenti il tracker conserva la mossa dimenticata.
            local same_slot_replaced = not preserve_party_slots and live_id ~= nil and live_id > 0
                and party_slot ~= nil and live_slot == party_slot
            local same_slot_hidden = live_id == 0 and party_slot ~= nil and live_slot == party_slot
            if not used_live[index] and (same_move or same_slot_replaced or same_slot_hidden) then
                match_index = index
                break
            end
        end
        if match_index ~= nil then
            used_live[match_index] = true
            local live_entry = live_entries[match_index]
            if serialized_move_id(live_entry) == 0 then
                local live_pp = tonumber((live_entry or ""):match("^[^:]*:([^:]*):"))
                -- Solo un PP esplicitamente a zero indica la disabilitazione
                -- reale. Un ID transitoriamente nascosto ma con PP valido non
                -- può trasformare una mossa mai usata in un falso 0/15.
                if missing_means_zero and live_pp == 0 then
                    merged[#merged + 1] = serialized_move_zero_pp(party_entry)
                else
                    merged[#merged + 1] = party_entry
                end
            else
                merged[#merged + 1] = preserve_party_slots
                    and serialized_move_with_slot(live_entry, party_slot)
                    or live_entry
            end
        else
            -- Un record live incompleto non prova che la mossa sia stata
            -- usata: si conserva il PP decifrato dalla copia PartyPokemon.
            merged[#merged + 1] = party_entry
        end
    end
    -- Se la copia live espone una mossa aggiuntiva, non perderla. I marker
    -- con ID 0 non sono mosse e non devono comparire nell'overlay.
    for index, live_entry in ipairs(live_entries) do
        if not used_live[index] and (serialized_move_id(live_entry) or 0) > 0 then
            merged[#merged + 1] = live_entry
        end
    end
    -- Quando una copia party ha perso il primo slot, questo viene aggiunto
    -- dalla copia live alla fine del merge. Riordina per lo slot reale per
    -- farlo ricomparire nella sua posizione originale, non come quarta mossa.
    table.sort(merged, function(first, second)
        local first_slot = serialized_move_slot(first) or 99
        local second_slot = serialized_move_slot(second) or 99
        return first_slot < second_slot
    end)
    return table.concat(merged, ";")
end

local function merge_live_hp(party_mon, live_mon, missing_means_zero)
    if not same_mon_identity(party_mon, live_mon) then return party_mon end
    party_mon.hp = live_mon.hp
    party_mon.max_hp = live_mon.max_hp
    party_mon.moves = merge_live_moves(party_mon.moves, live_mon.moves, missing_means_zero)
    return party_mon
end

local function merge_player_battle(party_mon, live_mon)
    if party_mon == nil or live_mon == nil then return party_mon end
    local same_pid = same_player_pid(party_mon, live_mon)
    -- L'abilità vale anche appena sali di livello, quando la copia live ha ancora il livello di prima.
    if same_pid and live_mon.ability and live_mon.ability > 0 then party_mon.ability = live_mon.ability end
    if same_pid and live_mon.level >= party_mon.level then
        party_mon.level = live_mon.level
        party_mon.hp, party_mon.max_hp = live_mon.hp, live_mon.max_hp
        party_mon.atk, party_mon.def, party_mon.spe = live_mon.atk, live_mon.def, live_mon.spe
        party_mon.spa, party_mon.spd = live_mon.spa, live_mon.spd
        party_mon.moves = merge_live_moves(party_mon.moves, live_mon.moves, true)
        return party_mon
    end
    return merge_live_hp(party_mon, live_mon, true)
end

-- Il bridge legge soltanto le copie live già predisposte da Poly. Non cerca
-- né scandisce altre strutture: questo evita di usare dati estranei mentre
-- la ROM cambia scena o carica un nuovo incontro.
local function merge_live_ability(party_mon, live_mon)
    if same_live_ability_identity(party_mon, live_mon)
        and live_mon.ability ~= nil and live_mon.ability > 0 and live_mon.ability <= 319 then
        party_mon.ability = live_mon.ability
    end
    return party_mon
end

local function read_battle_mon_from_buffer(buffer, offset)
    local function b(relative) return buffer_u8(buffer, offset + relative) end
    local function w(relative) return buffer_u16(buffer, offset + relative) end
    local species = w(0)
    local atk, def, spe, spa, spd = w(2), w(4), w(6), w(8), w(10)
    local hp, level, max_hp = w(0x28), b(0x2A), w(0x2C)
    if not valid_battle_values(species, level, hp, max_hp, atk, def, spe, spa, spd) then return nil end
    local moves = {}
    local pp_bonuses = b(0x3B)
    for i = 0, 3 do
        local move, pp = w(0x0C + (i * 2)), b(0x24 + i)
        if move > 0 and move <= 5000 and pp <= 99 then
            moves[#moves + 1] = serialized_move(move, pp, pp_bonuses, i)
        elseif move == 0 and pp <= 99 then
            moves[#moves + 1] = serialized_empty_slot(pp, i)
        end
    end
    local personality = buffer_u32(buffer, offset + 0x48)
    return {
        name = decode_battle_name(function(index) return buffer_u8(buffer, index) end, offset + 0x30), species = species, personality = personality, level = level,
        hp = hp, max_hp = max_hp, atk = atk, def = def, spe = spe, spa = spa, spd = spd,
        nature = natures.battle(personality), shiny = 0, item = w(0x2E), ability = w(0x20), moves = table.concat(moves, ";")
    }
end

-- Variabili di battaglia Poly ricavate dal codice della ROM: gBattleWeather
-- a 0x020003C0; status1/status2 ai rispettivi offset +0x4E/+0x52 dei
-- record live compatti. Non pubblicare il vecchio BattleMon fuori lotta.
local battle_conditions = {}

-- Le copie live dei due Pokémon si riempiono insieme circa mezzo secondo dopo l'inizio della lotta: fino ad allora sono quelle
-- della lotta prima. Lo dice l'avversario, che dev'essere nella squadra di adesso; dopo un secondo valgono comunque.
battle_conditions.live_is_current = function()
    local from = battle_conditions.run_log and battle_conditions.run_log.battle_from
    if from and emu:currentFrame() - from >= 60 then return true end
    local pid = u32(POLY_LIVE_BATTLE_ENEMY + 0x4A)
    for slot = 0, PARTY_SIZE - 1 do
        if pid ~= 0 and u32(POLY_LOW_BUFFER + slot * MON_SIZE) == pid then return true end
    end
    return false
end

local function read_poly_battle_info(address, live_pp)
    -- Il tuo Pokémon è lo stesso della lotta prima: senza questo controllo ne riprenderebbe PS, PP, frecce, tipi e abilità.
    if address == POLY_LIVE_BATTLE_PLAYER and game_reports_active_battle() and not battle_conditions.live_is_current() then return nil end
    local atk, def, spe = u16(address), u16(address + 2), u16(address + 4)
    local spa, spd = u16(address + 6), u16(address + 8)
    local hp, level, max_hp = u16(address + 0x28), u8(address + 0x2A), u16(address + 0x2C)
    -- Poly conserva il personality completo a +0x4A (non a +0x48). È lo
    -- stesso valore della PartyPokemon cifrata e permette di ricavare subito
    -- la natura dell'avversario, quindi anche i colori delle statistiche.
    local personality = unsigned32(u32(address + 0x4A))
    local name = decode_battle_name(u8, address + 0x30)
    if name == "Pokémon" or name:find("%?") or level < 1 or level > 100
        or max_hp < 1 or hp > max_hp or atk < 1 or def < 1 or spe < 1 or spa < 1 or spd < 1 then return nil end
    local moves = {}
    -- I PP extra dei PP-su sono a +0x3D: il soprannome parte da +0x30 e ha 12 lettere, quindi +0x3B è ancora suo.
    local pp_bonuses = live_pp and u8(address + 0x3D) or nil
    for i = 0, 3 do
        -- Questo è il record di compatibilità specifico di Poly, non il
        -- BattlePokemon standard: qui la tabella delle mosse parte da +0x0A.
        -- Leggerla da +0x0C saltava la prima mossa e includeva soltanto gli
        -- slot 2-4 nel tracker. Il lettore BattlePokemon standard, invece,
        -- continua correttamente a usare +0x0C.
        local move = u16(address + 0x0A + (i * 2))
        -- I record fissi +0x0044A/+0x004D2 aggiornano anche i PP, mentre le
        -- copie +0x0D2F2/+0x0D4F2 servono soltanto da fallback delle mosse.
        -- Nel record compatto di Poly i quattro PP iniziano da +0x23. Da
        -- +0x24 si leggeva il PP dello slot successivo: Snipe Shot 15
        -- veniva quindi mostrata come 5/15 dopo un solo utilizzo.
        local pp = live_pp and u8(address + 0x23 + i) or decoded_move_base_pp(move)
        if move > 0 and move <= 2000 then
            moves[#moves + 1] = serialized_move(move, pp, pp_bonuses, i)
        end
    end
    -- Il record compatto di Poly conserva le otto variazioni statistiche a
    -- +0x16..+0x1D e poi l'ID abilità esteso a 16 bit a +0x1E. La R61 lo
    -- leggeva per errore da +0x20, cioè dai due byte dei tipi: il risultato
    -- era sempre un ID fuori tabella e l'overlay mostrava "Ability —".
    -- Fuori dalla lotta il buffer può restare residuo, quindi accettiamo
    -- soltanto ID della tabella abilità effettivamente disponibile nella ROM.
    local ability = u16(address + 0x1E)
    if ability < 1 or ability > 319 then ability = -1 end
    return {
        name = name, species = 0, personality = personality, level = level, hp = hp, max_hp = max_hp,
        atk = atk, def = def, spe = spe, spa = spa, spd = spd,
        nature = natures.battle(personality), shiny = 0, item = u16(address + 0x2E), ability = ability, moves = table.concat(moves, ";")
    }
end

-- Fallback per hack con globali spostate: la struttura PartyPokemon è di
-- 100 byte e contiene un checksum cifrato. La scansione usa una sola lettura
-- della EWRAM e avviene al massimo una volta per avvio dello script.
local function buffer_name(buffer, offset)
    local value = {}
    for i = 0, 9 do
        local c = buffer_u8(buffer, offset + 8 + i)
        if c == 0xFF then break end
        if c >= 0xBB and c <= 0xD4 then
            value[#value + 1] = string.char(65 + c - 0xBB)
        elseif c >= 0xD5 and c <= 0xEE then
            value[#value + 1] = string.char(97 + c - 0xD5)
        elseif c >= 0xA1 and c <= 0xAA then
            value[#value + 1] = string.char(48 + c - 0xA1)
        elseif c == 0x00 then
            value[#value + 1] = " "
        elseif c == 0xF0 then
            value[#value + 1] = " "
        elseif c == 0xB3 or c == 0xB4 then
            value[#value + 1] = "'"
        else
            value[#value + 1] = "?"
        end
    end
    local name = table.concat(value):gsub("^%s*(.-)%s*$", "%1"):gsub("%s+", " ")
    return name ~= "" and name or "Pokémon"
end

local function read_mon_from_buffer(buffer, offset)
    local personality = buffer_u32(buffer, offset)
    local ot_id = buffer_u32(buffer, offset + 4)
    if personality == 0 then return nil end
    local key = bxor(personality, ot_id)
    local function decrypted_word(relative)
        return bxor(buffer_u32(buffer, offset + 0x20 + relative), key)
    end
    local function decrypted_u16(relative)
        local word = decrypted_word(math.floor(relative / 4) * 4)
        if relative % 4 == 0 then return word % 65536 end
        return math.floor(word / 65536) % 65536
    end
    local checksum = 0
    for relative = 0, 46, 2 do checksum = (checksum + decrypted_u16(relative)) % 65536 end
    if checksum ~= buffer_u16(buffer, offset + 0x1C) then return nil end

    local growth = substruct_position(personality, 0) * 12
    local attacks = substruct_position(personality, 1) * 12
    local species = decrypted_u16(growth) % 2048
    local level, hp, max_hp = buffer_u8(buffer, offset + 0x54), buffer_u16(buffer, offset + 0x56), buffer_u16(buffer, offset + 0x58)
    if species == 0 or species > 5000 or level < 1 or level > 100 or max_hp < 1 or max_hp > 999 or hp > max_hp then return nil end

    local moves, pp_word = {}, decrypted_word(attacks + 8)
    local pp_bonuses = decrypted_u16(growth + 8) % 256
    for i = 0, 3 do
        local move = decrypted_u16(attacks + (i * 2))
        local pp = math.floor(pp_word / (256 ^ i)) % 256
        if move ~= 0 then moves[#moves + 1] = serialized_move(move, pp, pp_bonuses, i) end
    end
    local shiny, shiny_verified = natures.shiny(personality, ot_id, buffer_u8(buffer, offset + 0x1F))
    return {
        name = buffer_name(buffer, offset), species = species, personality = personality, level = level,
        hp = hp, max_hp = max_hp, atk = buffer_u16(buffer, offset + 0x5A), def = buffer_u16(buffer, offset + 0x5C),
        spe = buffer_u16(buffer, offset + 0x5E), spa = buffer_u16(buffer, offset + 0x60), spd = buffer_u16(buffer, offset + 0x62),
        nature = natures.party(personality, buffer_u8(buffer, offset + 0x12)), shiny = shiny, shiny_verified = shiny_verified, party_verified = true, item = decrypted_u16(growth + 2), ability = -1,
        status1 = buffer_u32(buffer, offset + 0x50),
        moves = table.concat(moves, ";")
    }
end

local function scan_for_party_base()
    local buffer = emu:readRange(EWRAM_BASE, EWRAM_SIZE)
    if type(buffer) ~= "string" or #buffer < EWRAM_SIZE then return nil end
    local best_base, best_score = nil, -1
    for offset = 0, EWRAM_SIZE - (MON_SIZE * PARTY_SIZE), 4 do
        local first = read_mon_from_buffer(buffer, offset)
        if first then
            local valid, empty = 1, 0
            for slot = 1, PARTY_SIZE - 1 do
                local next_offset = offset + (slot * MON_SIZE)
                if buffer_u32(buffer, next_offset) == 0 then
                    empty = empty + 1
                elseif read_mon_from_buffer(buffer, next_offset) then
                    valid = valid + 1
                else
                    break
                end
            end
            local score = (valid * 100) + empty
            if score > best_score then
                best_base, best_score = EWRAM_BASE + offset, score
            end
        end
    end
    return best_base
end

local function first_valid_party(bases)
    for _, base in ipairs(bases) do
        for slot = 0, PARTY_SIZE - 1 do
            local mon = read_mon(base + (slot * MON_SIZE))
            if mon ~= nil then return mon end
        end
    end
    return nil
end

-- La squadra persistente di Poly può avere un checksum in aggiornamento
-- mentre il giocatore riordina le mosse. Il lettore permissivo conserva
-- comunque nome, statistiche e blocco Mosse cifrato; lo usiamo soltanto su
-- una base già calibrata e mai per cercare strutture casuali in RAM.
local function first_readable_party(base)
    if base == nil then return nil end
    for slot = 0, PARTY_SIZE - 1 do
        local address = base + (slot * MON_SIZE)
        local mon = read_mon(address) or read_poly_capture_copy(address)
        if mon ~= nil then return mon end
    end
    return nil
end

local discovered_player_base = nil
local player_scan_finished = false
local scan_diagnostic = "Indirizzi BPRE non trovati; scansione EWRAM non ancora eseguita."
-- Stato deliberatamente minimo: contiene solo la preferenza Tutorial (0/1).
-- Non è un dump della RAM e non conserva seed, RNG, squadra o salvataggio.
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
local last_player = nil
local last_enemy = nil
local last_source = nil
local last_player_frame = -999999
local battle_was_active = false
local battle_end_empty_snapshots = 0
local fainted_enemy_snapshots = 0
local automatic_reset_requested = false
local fainted_player_frames = 0
local last_high_personality = nil
-- Dopo una cattura Poly può lasciare la copia dell'avversario in RAM con PS
-- ancora validi. Questa firma è impostata solo quando il nuovo Pokémon del
-- giocatore coincide con l'ultimo avversario effettivamente visto.
local captured_enemy_guard = nil
local next_name_probe_frame = 0
local next_transition_probe_frame = 0
local read_ewram_snapshot
local read_iwram_snapshot
local checked_saved_party_base = false
local checked_saved_battle_base = false
local discovered_battle_base = nil
local discovered_battle_stride = nil
local next_battle_probe_frame = 0
local move_probe = {
    player = { signature = nil, result = nil, next_frame = 0 },
    enemy = { signature = nil, result = nil, next_frame = 0 }
}
-- Cache distinta dalla ricerca mosse: qui accettiamo una copia PartyPokemon
-- anche se ha le stesse quattro mosse, perché ci servono personality/natura.
local metadata_probe = {
    player = { signature = nil, result = nil, next_frame = 0 },
    enemy = { signature = nil, result = nil, next_frame = 0 }
}
-- Le copie PartyPokemon del giocatore sono cifrate e persistenti; quelle
-- dell'avversario, in Poly, possono invece sparire dal normale array party.
-- Questa cache conserva la corrispondente BattlePokemon standard, dove il
-- personality (e quindi la natura) resta disponibile durante la lotta.
local battle_metadata_probe = {
    player = { signature = nil, result = nil, next_frame = 0 },
    enemy = { signature = nil, result = nil, next_frame = 0 }
}
local enemy_nature_probe_signature = nil

local function read_saved_party_base()
    local file = io.open(CONFIG_PATH, "r")
    if file == nil then return nil end
    local line = file:read("*l")
    file:close()
    if line == nil then return nil end
    local value = line:match("^party_base=(0x%x+)$")
    return value and tonumber(value) or nil
end

local function save_party_base(address)
    local file = io.open(CONFIG_PATH, "w")
    if file == nil then return end
    file:write("party_base=0x" .. string.format("%08X", address) .. "\n")
    file:close()
end

local function read_saved_battle_base()
    local file = io.open(BATTLE_CONFIG_PATH, "r")
    if file == nil then return nil, nil end
    local base, stride = nil, nil
    for line in file:lines() do
        local value = line:match("^battle_base=(0x%x+)$")
        if value then base = tonumber(value) end
        value = line:match("^battle_stride=(0x%x+)$")
        if value then stride = tonumber(value) end
    end
    file:close()
    return base, stride
end

local function save_battle_base(base, stride)
    local file = io.open(BATTLE_CONFIG_PATH, "w")
    if file == nil then return end
    file:write("battle_base=0x" .. string.format("%08X", base) .. "\n")
    file:write("battle_stride=0x" .. string.format("%X", stride) .. "\n")
    file:close()
end

local function gen3_upper_pattern(text)
    local bytes = {}
    for index = 1, #text do
        local c = string.byte(text, index)
        if c >= string.byte("A") and c <= string.byte("Z") then
            bytes[#bytes + 1] = string.char(0xBB + c - string.byte("A"))
        elseif c == string.byte(" ") then
            bytes[#bytes + 1] = string.char(0x00)
        elseif c == string.byte(".") then
            bytes[#bytes + 1] = string.char(0xAD)
        elseif c == string.byte("-") then
            bytes[#bytes + 1] = string.char(0xAE)
        elseif c == string.byte("'") then
            bytes[#bytes + 1] = string.char(0xB4)
        end
    end
    -- Il terminatore riduce le coincidenze con le tabelle testuali della ROM.
    bytes[#bytes + 1] = string.char(0xFF)
    return table.concat(bytes)
end

local function discover_party_from_known_name(reference)
    -- La base della squadra cambia fra le build di Poly. Calibrala con il
    -- Pokémon che il bridge sta già mostrando, non con un vecchio nome fisso:
    -- dopo una nuova run "DRAMPA" può non esistere più in RAM.
    local wanted = (reference and reference.name or "DRAMPA"):upper()
    local snapshot = read_ewram_snapshot()
    if snapshot == nil then return nil end
    local pattern = gen3_upper_pattern(wanted)
    local cursor, matches = 1, {}
    while true do
        local begin_at = string.find(snapshot, pattern, cursor, true)
        if begin_at == nil then break end
        local base = EWRAM_BASE + begin_at - 1 - 8 -- nickname in PartyPokemon: +0x08
        matches[#matches + 1] = string.format("0x%08X", base)
        local mon = read_mon(base) or read_poly_capture_copy(base)
        if mon and mon.name:upper() == wanted
            and (reference == nil or same_mon_identity(mon, reference)) then
            scan_diagnostic = "Squadra calibrata dal nome " .. wanted .. " a 0x" .. string.format("%08X", base) .. "."
            return base
        end
        cursor = begin_at + 1
    end
    local suffix = #matches > 0 and ("; copie viste: " .. table.concat(matches, ", ")) or ""
    scan_diagnostic = wanted .. " non trovato come PartyPokemon verificabile" .. suffix .. "."
    return nil
end

read_ewram_snapshot = function()
    local chunks = {}
    -- Blocchi piccoli: compatibile anche con build che limitano readRange.
    for offset = 0, EWRAM_SIZE - 1, 0x4000 do
        local chunk = emu:readRange(EWRAM_BASE + offset, 0x4000)
        if type(chunk) ~= "string" then
            scan_diagnostic = "mGBA readRange non ha restituito dati EWRAM al blocco 0x" .. string.format("%X", offset)
            return nil
        end
        if #chunk < 0x4000 then
            scan_diagnostic = "mGBA ha letto solo " .. #chunk .. " byte al blocco EWRAM 0x" .. string.format("%X", offset)
            return nil
        end
        chunks[#chunks + 1] = chunk
    end
    return table.concat(chunks)
end

-- Alcune build di Poly usano memoria interna per buffer provvisori del
-- nemico. Non e' la fonte primaria, ma e' abbastanza piccola da controllare
-- quando la normale squadra avversaria non e' esposta in EWRAM.
read_iwram_snapshot = function()
    local data = emu:readRange(IWRAM_BASE, IWRAM_SIZE)
    if type(data) ~= "string" or #data < IWRAM_SIZE then return nil end
    return data
end

local function find_all_positions(text, needle)
    local positions, cursor = {}, 1
    while true do
        local at = string.find(text, needle, cursor, true)
        if at == nil then break end
        positions[#positions + 1] = at
        cursor = at + 1
    end
    return positions
end

local function little_endian_u16(value)
    local safe = math.floor(value or 0) % 65536
    return string.char(safe % 256, math.floor(safe / 256))
end

local function same_enemy_fingerprint(candidate, enemy)
    -- Le copie complete del team allenatore possono non avere il nickname
    -- scritto nello stesso punto del BattleMon. Livello, PS massimi e tutte
    -- e cinque le statistiche insieme formano però un'identità affidabile.
    return candidate ~= nil and enemy ~= nil
        and candidate.level == enemy.level and candidate.max_hp == enemy.max_hp
        and candidate.atk == enemy.atk and candidate.def == enemy.def
        and candidate.spa == enemy.spa and candidate.spd == enemy.spd
        and candidate.spe == enemy.spe
end

local function same_metadata_identity(candidate, mon)
    return candidate ~= nil and mon ~= nil and candidate.name:upper() == mon.name:upper()
        and candidate.level == mon.level and candidate.max_hp == mon.max_hp
        and candidate.atk == mon.atk and candidate.def == mon.def
        and candidate.spa == mon.spa and candidate.spd == mon.spd and candidate.spe == mon.spe
        and (candidate.personality == nil or candidate.personality == 0
            or mon.personality == nil or mon.personality == 0
            or candidate.personality == mon.personality)
end

-- Poly conserva normalmente le due squadre complete alle basi BPRE, anche
-- quando i buffer di battaglia temporanei sono attivi. Provale prima della
-- scansione generale: sono rapide e contengono il personality autentico.
local function find_fixed_party_metadata(mon, side)
    local bases = side == "player" and RETAIL_PLAYER_PARTY_BASES or RETAIL_ENEMY_PARTY_BASES
    for _, base in ipairs(bases) do
        for slot = 0, PARTY_SIZE - 1 do
            local candidate = read_mon(base + (slot * MON_SIZE))
            if same_metadata_identity(candidate, mon) then return candidate end
        end
    end
    return nil
end

-- Alcune lotte Poly lasciano l'ID della prima mossa fuori dalle due copie
-- standard (party/BattleMon). Cerchiamo le copie complete sia tramite il
-- nickname, sia tramite l'impronta di statistiche: la seconda copre record
-- del team allenatore che non espongono il nickname alla posizione consueta.
local function find_complete_move_copy(mon, side)
    if mon == nil or mon.name == nil or mon.name == "Pokémon" then return nil end
    local cache = move_probe[side]
    if cache == nil then return nil end
    local signature = mon.name:upper() .. "|" .. mon.level
    if cache.signature ~= signature then
        cache.signature, cache.result, cache.next_frame = signature, nil, 0
    end
    if cache.result then return cache.result end
    if emu:currentFrame() < cache.next_frame then return nil end
    -- Le copie del team allenatore possono apparire qualche frame dopo il
    -- menu di lotta. Una verifica al secondo è leggera e permette di
    -- completare subito il primo slot senza aspettare vari secondi.
    cache.next_frame = emu:currentFrame() + 240
    local snapshot = read_ewram_snapshot()
    if snapshot == nil then return nil end

    local best, best_count = nil, serialized_move_count(mon.moves)
    local function consider_candidate(candidate)
        local candidate_count = serialized_move_count(candidate and candidate.moves)
        if candidate_count > best_count
            and (same_mon_identity(candidate, mon) or same_enemy_fingerprint(candidate, mon)) then
            best, best_count = candidate, candidate_count
        end
    end
    local terminated_pattern = gen3_upper_pattern(mon.name:upper())
    -- Alcune copie della squadra del trainer terminano il nome in modo
    -- diverso da 0xFF. Cerca entrambe le forme, poi convalida rigorosamente
    -- le strutture prima di usare qualunque dato.
    local patterns = { terminated_pattern, terminated_pattern:sub(1, -2) }
    for _, pattern in ipairs(patterns) do
        for _, begin_at in ipairs(find_all_positions(snapshot, pattern)) do
            local party_offset = begin_at - 1 - 8
            if party_offset >= 0 and party_offset + MON_SIZE <= EWRAM_SIZE then
                consider_candidate(read_mon_from_buffer(snapshot, party_offset))
            end
            local battle_offset = begin_at - 1 - 0x30
            if battle_offset >= 0 and battle_offset + 0x68 <= EWRAM_SIZE then
                consider_candidate(read_battle_mon_from_buffer(snapshot, battle_offset))
            end
        end
    end
    -- Ricerca indipendente dal nome: stat BattleMon (+0x02) e PartyPokemon
    -- (+0x5A) hanno la stessa sequenza ATK/DEF/SPE/SPA/SPD in little-endian.
    -- string.find lavora in C sull'intero snapshot, evitando una scansione Lua
    -- byte per byte e mantenendo l'overlay reattivo anche ad alta velocità.
    local stats_pattern = little_endian_u16(mon.atk) .. little_endian_u16(mon.def)
        .. little_endian_u16(mon.spe) .. little_endian_u16(mon.spa) .. little_endian_u16(mon.spd)
    for _, begin_at in ipairs(find_all_positions(snapshot, stats_pattern)) do
        local battle_offset = begin_at - 1 - 2
        if battle_offset >= 0 and battle_offset + 0x68 <= EWRAM_SIZE then
            consider_candidate(read_battle_mon_from_buffer(snapshot, battle_offset))
        end
        local party_offset = begin_at - 1 - 0x5A
        if party_offset >= 0 and party_offset + MON_SIZE <= EWRAM_SIZE then
            consider_candidate(read_mon_from_buffer(snapshot, party_offset))
        end
    end
    if best then cache.result = best end
    return best
end

-- I record live di Poly espongono PS e PP aggiornati, ma il campo personality
-- non è una copia del PartyPokemon. Cerca perciò la struttura cifrata reale
-- del Pokémon: è la fonte attendibile di natura, cromaticità, strumento e ID.
local function find_party_metadata_copy(mon, side)
    if mon == nil or mon.name == nil or mon.name == "Pokémon" then return nil end
    local cache = metadata_probe[side]
    if cache == nil then return nil end
    local signature = mon.name:upper() .. "|" .. mon.level .. "|" .. mon.max_hp
        .. "|" .. mon.atk .. "|" .. mon.def .. "|" .. mon.spa .. "|" .. mon.spd .. "|" .. mon.spe
    if cache.signature ~= signature then
        cache.signature, cache.result, cache.next_frame = signature, nil, 0
    end
    if cache.result then return cache.result end
    if emu:currentFrame() < cache.next_frame then return nil end
    -- Una ricerca completa al secondo finché la copia non appare: poi il
    -- risultato resta in cache per tutta la presenza dello stesso Pokémon.
    cache.next_frame = emu:currentFrame() + 240
    local function find_in_buffer(snapshot, size)
        if snapshot == nil then return nil end
        local function consider(party_offset)
            if party_offset < 0 or party_offset + MON_SIZE > size then return nil end
            local candidate = read_mon_from_buffer(snapshot, party_offset)
            if same_metadata_identity(candidate, mon) then return candidate end
            return nil
        end
        local terminated_pattern = gen3_upper_pattern(mon.name:upper())
        local patterns = { terminated_pattern, terminated_pattern:sub(1, -2) }
        for _, pattern in ipairs(patterns) do
            for _, begin_at in ipairs(find_all_positions(snapshot, pattern)) do
                local candidate = consider(begin_at - 1 - 8)
                if candidate then return candidate end
            end
        end
        -- Fallback per le copie allenatore che usano una terminazione nickname
        -- non standard: localizza la sequenza delle cinque statistiche e verifica
        -- comunque checksum e identità prima di fidarsi della copia.
        local stats_pattern = little_endian_u16(mon.atk) .. little_endian_u16(mon.def)
            .. little_endian_u16(mon.spe) .. little_endian_u16(mon.spa) .. little_endian_u16(mon.spd)
        for _, begin_at in ipairs(find_all_positions(snapshot, stats_pattern)) do
            local candidate = consider(begin_at - 1 - 0x5A)
            if candidate then return candidate end
        end
        return nil
    end
    local candidate = find_in_buffer(read_ewram_snapshot(), EWRAM_SIZE)
        or find_in_buffer(read_iwram_snapshot(), IWRAM_SIZE)
    if candidate then
        cache.result = candidate
        return candidate
    end
    return nil
end

-- I record compatti di Poly non hanno un personality affidabile. La normale
-- gBattleMons della ROM ce l'ha invece a +0x48, ma la sua base varia da una
-- build all'altra. Cerchiamo quindi solo una BattlePokemon che corrisponda
-- esattamente a nome, livello e cinque statistiche del combattente mostrato.
-- Non usiamo questo record per mosse o PS: serve unicamente come fonte della
-- natura, evitando di reintrodurre il vecchio problema del primo slot mossa.
local function find_battle_metadata_copy(mon, side)
    if mon == nil or mon.name == nil or mon.name == "Pokémon" then return nil end
    local cache = battle_metadata_probe[side]
    if cache == nil then return nil end
    local signature = mon.name:upper() .. "|" .. mon.level .. "|" .. mon.max_hp
        .. "|" .. mon.atk .. "|" .. mon.def .. "|" .. mon.spa .. "|" .. mon.spd .. "|" .. mon.spe
    if cache.signature ~= signature then
        cache.signature, cache.result, cache.next_frame = signature, nil, 0
    end
    if cache.result then return cache.result end
    if emu:currentFrame() < cache.next_frame then return nil end
    cache.next_frame = emu:currentFrame() + 240

    local function find_in_buffer(snapshot, size)
        if snapshot == nil then return nil end
        local function consider(battle_offset)
            if battle_offset < 0 or battle_offset + 0x68 > size then return nil end
            local candidate = read_battle_mon_from_buffer(snapshot, battle_offset)
            if same_metadata_identity(candidate, mon) then return candidate end
            return nil
        end
        -- Prima il soprannome, il cui offset è fisso in BattlePokemon; poi le
        -- cinque statistiche per coprire nomi con terminazione non convenzionale.
        local terminated_pattern = gen3_upper_pattern(mon.name:upper())
        local patterns = { terminated_pattern, terminated_pattern:sub(1, -2) }
        for _, pattern in ipairs(patterns) do
            for _, begin_at in ipairs(find_all_positions(snapshot, pattern)) do
                local candidate = consider(begin_at - 1 - 0x30)
                if candidate then return candidate end
            end
        end
        local stats_pattern = little_endian_u16(mon.atk) .. little_endian_u16(mon.def)
            .. little_endian_u16(mon.spe) .. little_endian_u16(mon.spa) .. little_endian_u16(mon.spd)
        for _, begin_at in ipairs(find_all_positions(snapshot, stats_pattern)) do
            local candidate = consider(begin_at - 1 - 2)
            if candidate then return candidate end
        end
        return nil
    end
    local candidate = find_in_buffer(read_ewram_snapshot(), EWRAM_SIZE)
        or find_in_buffer(read_iwram_snapshot(), IWRAM_SIZE)
    if candidate then
        cache.result = candidate
        return candidate
    end
    return nil
end

-- Solo per la build di correzione: se una natura avversaria non e' presente
-- nelle strutture note, conserva un unico dump locale dell'incontro. Il file
-- non viene inviato da nessuna parte e permette di mappare l'area Poly senza
-- mai scrivere in ROM o salvataggio; viene sovrascritto al prossimo nemico.
local function save_missing_enemy_nature_probe(mon)
    if mon == nil or mon.nature == nil or mon.nature >= 0 then return end
    local signature = mon.name:upper() .. "|" .. mon.level .. "|" .. mon.max_hp
        .. "|" .. mon.atk .. "|" .. mon.def .. "|" .. mon.spa .. "|" .. mon.spd .. "|" .. mon.spe
    if enemy_nature_probe_signature == signature then return end
    enemy_nature_probe_signature = signature
    local root = (os.getenv("LOCALAPPDATA") or ".") .. "\\KaizoIronmonRunDesk\\"
    local text = io.open(root .. "enemy-nature-probe.txt", "w")
    if text then
        text:write("bridge=" .. BRIDGE_REVISION .. "\n")
        text:write("enemy=" .. signature .. "\n")
        text:write("compact_enemy=0x" .. string.format("%08X", POLY_BATTLE_ENEMY_INFO or 0) .. "\n")
        text:write("live_enemy=0x" .. string.format("%08X", POLY_LIVE_BATTLE_ENEMY) .. "\n")
        text:close()
    end
    local function save_binary(name, data)
        if data == nil then return end
        local file = io.open(root .. name, "wb")
        if file then file:write(data); file:close() end
    end
    save_binary("enemy-nature-ewram.bin", read_ewram_snapshot())
    save_binary("enemy-nature-iwram.bin", read_iwram_snapshot())
end

-- Durante una lotta Poly conserva il PartyPokemon dell'avversario nel buffer
-- basso. Il checksum può essere provvisorio, ma personality, nome e cinque
-- statistiche restano validi: read_poly_capture_copy è fatto appositamente
-- per questa forma transitoria. Usalo solo come fallback metadati, non per
-- mosse o PP, che arrivano dalle copie live dedicate.
local function find_poly_buffer_metadata_copy(mon, side)
    if mon == nil then return nil end
    local base = side == "player" and POLY_HIGH_BUFFER or POLY_LOW_BUFFER
    for slot = 0, PARTY_SIZE - 1 do
        local candidate = read_poly_capture_copy(base + (slot * MON_SIZE))
        if same_metadata_identity(candidate, mon) then return candidate end
    end
    return nil
end

local function apply_verified_party_metadata(mon, side)
    local live_ability = mon and mon.ability or -1
    local party_copy = find_fixed_party_metadata(mon, side) or find_party_metadata_copy(mon, side)
    -- Durante un cambio il gioco può nascondere per pochi frame entrambe le
    -- squadre fisse. Per il giocatore conserva allora i metadati dell'ultima
    -- copia Party già validata, ma solo se l'identità statistica coincide.
    if party_copy == nil then
        local remembered = side == "player" and last_player or last_enemy
        if remembered and remembered.nature and remembered.nature >= 0
            and same_metadata_identity(remembered, mon) then
            party_copy = remembered
        end
    end
    if party_copy then
        mon.species = party_copy.species
        mon.nature = party_copy.nature
        mon.shiny = party_copy.shiny
        mon.shiny_verified = party_copy.shiny_verified
        mon.party_verified = party_copy.party_verified
        mon.item = party_copy.item
        -- L'abilità della PartyPokemon è solo lo slot legacy della specie,
        -- non quella randomizzata da Poly. Non usarla come fallback visivo.
        if live_ability > 0 then mon.ability = live_ability end
        return mon
    end
    local poly_buffer_copy = find_poly_buffer_metadata_copy(mon, side)
    if poly_buffer_copy then
        mon.nature = poly_buffer_copy.nature
        mon.shiny = poly_buffer_copy.shiny
        mon.item = poly_buffer_copy.item
        if live_ability > 0 then mon.ability = live_ability end
        return mon
    end
    -- In particolare per l'avversario: se l'array PartyPokemon non e'
    -- esposto dalla hack, recupera la natura dalla BattlePokemon reale.
    -- Gli altri campi del record Poly restano intatti.
    local battle_copy = find_battle_metadata_copy(mon, side)
    if battle_copy then
        mon.nature = battle_copy.nature
    end
    if live_ability > 0 then mon.ability = live_ability end
    if side == "enemy" then save_missing_enemy_nature_probe(mon) end
    return mon
end

local function discover_battle_from_visible_names()
    -- Calibrazione one-shot della tabella gBattleMons usando la lotta attuale:
    -- Skrelp del giocatore e Dragalge avversario sono a distanza di uno stride.
    local snapshot = read_ewram_snapshot()
    if snapshot == nil then return nil, nil end
    local player_hits = find_all_positions(snapshot, gen3_upper_pattern("SKRELP"))
    local enemy_hits = find_all_positions(snapshot, gen3_upper_pattern("DRAGALGE"))
    for _, player_at in ipairs(player_hits) do
        for _, enemy_at in ipairs(enemy_hits) do
            local stride = enemy_at - player_at
            for _, expected_stride in ipairs(BATTLE_MON_STRIDES) do
                if stride == expected_stride then
                    local base = EWRAM_BASE + player_at - 1 - 0x30
                    local player = read_battle_mon(base)
                    local enemy = read_battle_mon(base + stride)
                    if player and enemy and player.name:upper() == "SKRELP" and enemy.name:upper() == "DRAGALGE" then
                        save_battle_base(base, stride)
                        scan_diagnostic = "Tabella lotta calibrata: Skrelp -> Dragalge a 0x" .. string.format("%08X", base) .. "."
                        return base, stride
                    end
                end
            end
        end
    end
    scan_diagnostic = "Coppia battaglia Skrelp/Dragalge non trovata (Skrelp: " .. #player_hits .. ", Dragalge: " .. #enemy_hits .. ")."
    return nil, nil
end

local function resolve_calibrated_battle()
    if not checked_saved_battle_base then
        checked_saved_battle_base = true
        discovered_battle_base, discovered_battle_stride = read_saved_battle_base()
    end
    if discovered_battle_base and discovered_battle_stride then
        local player = read_battle_mon(discovered_battle_base)
        local enemy = read_battle_mon(discovered_battle_base + discovered_battle_stride)
        if player and enemy and player.name ~= "Pokémon" and enemy.name ~= "Pokémon" then
            scan_diagnostic = "Lettura tabella lotta calibrata."
            return player, enemy, "battle_calibrated"
        end
        discovered_battle_base, discovered_battle_stride = nil, nil
    end
    if emu:currentFrame() < next_battle_probe_frame then return nil, nil, nil end
    next_battle_probe_frame = emu:currentFrame() + 1800
    discovered_battle_base, discovered_battle_stride = discover_battle_from_visible_names()
    if discovered_battle_base then
        local player = read_battle_mon(discovered_battle_base)
        local enemy = read_battle_mon(discovered_battle_base + discovered_battle_stride)
        if player and enemy then return player, enemy, "battle_calibrated" end
    end
    return nil, nil, nil
end

-- gBattleMons contiene, in un normale incontro singolo, due BattlePokemon
-- contigui: indice 0 = giocatore, indice 1 = avversario. La posizione del
-- globale cambia nelle ROM decomp/espansioni, quindi la troviamo dalla forma
-- della struttura invece di riutilizzare i buffer party temporanei (che in
-- questa hack sono invertiti in alcune scene).
local discovered_battle_base = nil
local discovered_battle_stride = nil
local battle_scan_cooldown = 0
local battle_diagnostic = "BattlePokemon non ancora cercati."

local function battle_mon_score(mon)
    if mon == nil then return -1000 end
    local move_count = 0
    for _ in mon.moves:gmatch("[^;]+") do move_count = move_count + 1 end
    local score = 20 + (move_count * 8)
    if mon.name ~= "Pokémon" and #mon.name >= 2 and not mon.name:find("%?") then
        score = score + 18
    end
    if mon.item <= 5000 then score = score + 2 end
    return score
end

local function has_battle_name(mon)
    -- Una tabella dati della ROM può imitare specie/PS/statistiche, ma non
    -- contiene un soprannome Gen 3 leggibile. Questo filtro elimina il falso
    -- positivo 0x0202B710 (???????????????, 253, 254, 255, ...).
    return mon ~= nil and mon.name ~= "Pokémon" and #mon.name >= 2
        and not mon.name:find("%?")
end

local function scan_for_active_battle()
    local snapshot = read_ewram_snapshot()
    if snapshot == nil then
        battle_diagnostic = "Impossibile leggere EWRAM per cercare la battaglia."
        return nil, nil
    end

    local best_base, best_stride, best_score = nil, nil, -1
    -- Le strutture ARM sono allineate a 4 byte. Il margine copre anche lo
    -- stride più grande e il terzo slot (vuoto nelle lotte singole).
    for offset = 0, EWRAM_SIZE - (0x68 * 3), 4 do
        local first = read_battle_mon_from_buffer(snapshot, offset)
        if has_battle_name(first) then
            for _, stride in ipairs(BATTLE_MON_STRIDES) do
                local second = read_battle_mon_from_buffer(snapshot, offset + stride)
                if has_battle_name(second) then
                    local score = battle_mon_score(first) + battle_mon_score(second)
                    local third = read_battle_mon_from_buffer(snapshot, offset + (stride * 2))
                    -- Nei combattimenti singoli il terzo BattlePokemon è
                    -- normalmente vuoto: è un forte segnale anti-falsi positivi.
                    if third == nil then score = score + 25 end
                    if score > best_score then
                        best_base, best_stride, best_score = EWRAM_BASE + offset, stride, score
                    end
                end
            end
        end
    end

    if best_base then
        battle_diagnostic = "BattlePokemon trovati a 0x" .. string.format("%08X", best_base)
            .. " (stride 0x" .. string.format("%X", best_stride) .. ")."
    else
        battle_diagnostic = "Nessuna coppia BattlePokemon valida: probabilmente non sei in battaglia."
    end
    return best_base, best_stride
end

local function resolve_active_battle()
    -- Una coppia memorizzata viene riletta dalla RAM live; se è stata
    -- sovrascritta si torna subito alla ricerca.
    if discovered_battle_base and discovered_battle_stride then
        local player = read_battle_mon(discovered_battle_base)
        local enemy = read_battle_mon(discovered_battle_base + discovered_battle_stride)
        if has_battle_name(player) and has_battle_name(enemy) then
            scan_diagnostic = battle_diagnostic
            return player, enemy, "battle"
        end
        discovered_battle_base, discovered_battle_stride = nil, nil
        battle_scan_cooldown = 0
    end

    -- La ricerca dell'intera EWRAM è costosa: riprova ogni circa 2,5 secondi
    -- finché non inizia una lotta. Al primo avvio viene eseguita subito.
    if battle_scan_cooldown <= 0 then
        discovered_battle_base, discovered_battle_stride = scan_for_active_battle()
        battle_scan_cooldown = 10
        if discovered_battle_base then
            local player = read_battle_mon(discovered_battle_base)
            local enemy = read_battle_mon(discovered_battle_base + discovered_battle_stride)
            if has_battle_name(player) and has_battle_name(enemy) then
                scan_diagnostic = battle_diagnostic
                return player, enemy, "battle"
            end
            discovered_battle_base, discovered_battle_stride = nil, nil
        end
    else
        battle_scan_cooldown = battle_scan_cooldown - 1
    end
    return nil, nil, nil
end

-- Nei primi frame dell'animazione d'ingresso Poly può esporre la copia live
-- del giocatore prima di quella del nemico. La gBattleMons normale contiene
-- gia' entrambi: localizziamola con il nome del tuo Pokémon dell'ultimo
-- frame, invece di aspettare che i due buffer compatti siano completi o di
-- scandire ogni possibile struttura di EWRAM.
local function resolve_transition_battle_from_player(reference)
    if reference == nil or reference.name == nil or reference.name == "Pokémon" then return nil, nil end
    local snapshot = read_ewram_snapshot()
    if snapshot == nil then return nil, nil end
    local full_pattern = gen3_upper_pattern(reference.name:upper())
    local patterns = { full_pattern, full_pattern:sub(1, -2) }
    for _, pattern in ipairs(patterns) do
        for _, begin_at in ipairs(find_all_positions(snapshot, pattern)) do
            local player_offset = begin_at - 1 - 0x30
            if player_offset >= 0 and player_offset + 0x68 <= EWRAM_SIZE then
                local player = read_battle_mon_from_buffer(snapshot, player_offset)
                if has_battle_name(player) and same_mon_identity(player, reference) then
                    for _, stride in ipairs(BATTLE_MON_STRIDES) do
                        local enemy_offset = player_offset + stride
                        if enemy_offset + 0x68 <= EWRAM_SIZE then
                            local enemy = read_battle_mon_from_buffer(snapshot, enemy_offset)
                            if has_battle_name(enemy) and not same_mon_identity(enemy, player) then
                                return player, enemy
                            end
                        end
                    end
                end
            end
        end
    end
    return nil, nil
end

local function resolve_live_parties()
    local high = first_valid_party({ POLY_HIGH_BUFFER })
    local low = first_valid_party({ POLY_LOW_BUFFER })
    -- Il flag del gioco è l'autorità sullo stato della lotta. Poly mantiene
    -- BattleMon validi in RAM dopo una cattura, ma quando il flag è spento
    -- quelle copie non rappresentano un avversario da mostrare.
    if not game_reports_active_battle() then
        next_transition_probe_frame = 0
        battle_was_active = false
        battle_end_empty_snapshots = 0
        fainted_enemy_snapshots = 0
        -- Il flag può spegnersi tra il cambio del buffer alto e il prossimo
        -- refresh (15 frame). Trasferisci dunque l'abilità dell'avversario
        -- catturato prima di scartare le ultime copie live della battaglia.
        local residual_player_live = read_poly_battle_info(POLY_LIVE_BATTLE_PLAYER, true)
        local residual_enemy_live = read_poly_battle_info(POLY_LIVE_BATTLE_ENEMY, true)
        -- Non basta che due Pokémon siano identici: il trasferimento fuori
        -- battaglia richiede anche il segnale di cattura visto al cambio del
        -- buffer, oppure la coppia catturato/residuo riconosciuta dopo un
        -- reload. Così un eventuale clone non riceve l'abilità di un nemico.
        local has_capture_evidence = captured_enemy_guard ~= nil
            or (high ~= nil and low ~= nil and looks_like_captured_residue(high, low))
        local captured_ability_transferred = false
        if has_capture_evidence and high then
            captured_ability_transferred = restore_captured_enemy_ability(
                high, captured_enemy_guard, residual_enemy_live, last_enemy, low)
        end
        captured_enemy_guard = nil
        move_probe.player = { signature = nil, result = nil, next_frame = 0 }
        move_probe.enemy = { signature = nil, result = nil, next_frame = 0 }
        last_enemy = nil
        -- Il record live resta disponibile per qualche frame (e in molte
        -- schermate overworld) dopo la lotta. Usalo solo se coincide con il
        -- Pokémon party completo, poi conserva l'ID nel cache verificato.
        if residual_player_live and ((high and same_ability_identity(high, residual_player_live))
            or (last_player and same_ability_identity(last_player, residual_player_live))) then
            remember_live_ability("player", residual_player_live)
        end
        -- Finita la lotta torna l'abilità vera. Conta il PID: dopo una Mega o un livello nuovo le statistiche non coincidono più.
        local entered, mine = live_ability_cache.entered, high or last_player
        entered.active = nil
        if mine and same_player_pid(mine, entered[mine.personality]) then
            mine.ability = entered[mine.personality].ability
            remember_live_ability("player", mine)
        end
        if high then
            high = merge_live_ability(high, residual_player_live)
            high = apply_cached_live_ability(high, "player")
            last_player = high
            last_player_frame = emu:currentFrame()
            scan_diagnostic = captured_ability_transferred
                and "Cattura rilevata: abilita' live trasferita al nuovo Pokémon."
                or "Fuori battaglia: flag Poly inattivo, avversario rimosso."
            return high, nil, "outside_battle"
        end
        if last_player then
            -- Questo e' il ramo effettivamente usato sia nell'overworld sia
            -- nella schermata per riordinare le mosse. Le versioni precedenti
            -- eseguivano la ricerca piu' sotto, ma qui il return della cache
            -- la rendeva irraggiungibile: l'overlay poteva aggiornarsi solo
            -- riavviando il bridge.
            if discovered_player_base then
                local persistent_player = first_readable_party(discovered_player_base)
                if persistent_player then
                    persistent_player = merge_live_ability(persistent_player, residual_player_live)
                    persistent_player = apply_cached_live_ability(persistent_player, "player")
                    last_player = persistent_player
                    scan_diagnostic = "Fuori battaglia: ordine mosse riletto dalla squadra."
                    return persistent_player, nil, "session_party"
                end
                discovered_player_base = nil
            end
            if emu:currentFrame() >= next_name_probe_frame then
                -- Finche' la base non e' trovata, prova quattro volte al
                -- secondo. La scansione ha luogo solo fuori lotta, quindi non
                -- altera PP, natura o letture live dei combattimenti.
                next_name_probe_frame = emu:currentFrame() + 60
                player_scan_finished = true
                discovered_player_base = discover_party_from_known_name(last_player)
                if discovered_player_base then
                    local persistent_player = first_readable_party(discovered_player_base)
                    if persistent_player then
                        persistent_player = merge_live_ability(persistent_player, residual_player_live)
                        persistent_player = apply_cached_live_ability(persistent_player, "player")
                        last_player = persistent_player
                        scan_diagnostic = "Fuori battaglia: squadra trovata, ordine mosse aggiornato."
                        return persistent_player, nil, "session_party"
                    end
                    discovered_player_base = nil
                end
            end
            last_player = apply_cached_live_ability(last_player, "player")
            scan_diagnostic = "Fuori battaglia: flag Poly inattivo, ultimo tuo Pokémon mantenuto."
            return last_player, nil, "outside_battle_cached"
        end
    end
    local player_live = POLY_BATTLE_PLAYER_INFO and read_poly_battle_info(POLY_BATTLE_PLAYER_INFO)
    local enemy_live = POLY_BATTLE_ENEMY_INFO and read_poly_battle_info(POLY_BATTLE_ENEMY_INFO)
    -- Questi record live non sono BattleMon standard: le statistiche iniziano
    -- da +0x00 e il primo ID mossa da +0x0A. Leggerli con read_battle_mon
    -- iniziava a +0x0C e scartava sistematicamente la prima mossa.
    local player_battle_live = read_poly_battle_info(POLY_LIVE_BATTLE_PLAYER, true)
    local enemy_battle_live = read_poly_battle_info(POLY_LIVE_BATTLE_ENEMY, true)
    -- Questi sono gli unici record che contengono l'ID abilità randomizzato
    -- assegnato dalla patch. La cache non usa mai lo slot statico specie.
    if player_battle_live then
        remember_live_ability("player", player_battle_live)
        local entered, pid = live_ability_cache.entered, player_battle_live.personality
        if entered.active ~= pid and player_battle_live.ability > 0 then
            entered.active, entered[pid] = pid, { name = player_battle_live.name, personality = pid, ability = player_battle_live.ability }
        end
    end
    if enemy_battle_live then remember_live_ability("enemy", enemy_battle_live) end

    -- Fallback immediato soltanto nella breve finestra in cui il nemico non
    -- e' ancora presente nei record Poly. Una sonda ogni 60 frame e' leggera
    -- e impedisce al tracker di pubblicare "NO OPPONENT" a battaglia gia'
    -- visibile sullo schermo.
    if last_player and emu:currentFrame() >= next_transition_probe_frame
        and (low == nil or (enemy_live == nil and enemy_battle_live == nil)) then
        next_transition_probe_frame = emu:currentFrame() + 60
        local transition_player, transition_enemy = resolve_transition_battle_from_player(last_player)
        if transition_player and transition_enemy then
            transition_player = apply_verified_party_metadata(transition_player, "player")
            transition_enemy = apply_verified_party_metadata(transition_enemy, "enemy")
            transition_player = apply_cached_live_ability(transition_player, "player")
            transition_enemy = apply_cached_live_ability(transition_enemy, "enemy")
            last_player, last_enemy = transition_player, transition_enemy
            last_player_frame = emu:currentFrame()
            battle_was_active = true
            battle_end_empty_snapshots = 0
            scan_diagnostic = "Transizione battaglia: BattleMon del nemico rilevato subito."
            return transition_player, transition_enemy, "battle_transition"
        end
    end

    -- Fuori dalla battaglia Poly conserva spesso l'ultimo BattleMon in RAM.
    -- Tre snapshot a 0 PS distinguono il KO dalla lettura momentanea di un
    -- cambio turno e impediscono che un avversario sconfitto resti a schermo.
    local function hide_confirmed_faint(player, enemy)
        -- In un incontro con più Pokémon il vecchio BattleMon può rimanere a
        -- 0 PS mentre la ROM sta caricando il successivo. Il flag Poly resta
        -- attivo: non è fine battaglia e non dobbiamo svuotare l'avversario.
        if game_reports_active_battle() then
            fainted_enemy_snapshots = 0
            return false
        end
        if enemy == nil or enemy.hp > 0 then
            fainted_enemy_snapshots = 0
            return false
        end
        fainted_enemy_snapshots = fainted_enemy_snapshots + 1
        if fainted_enemy_snapshots < 3 then return false end
        last_player = player
        last_enemy = nil
        battle_was_active = false
        battle_end_empty_snapshots = 0
        scan_diagnostic = "Avversario sconfitto: dati della battaglia rimossi."
        return true
    end
    -- Il dump della lotta Overqwil/Rillaboom conferma questa mappa: il buffer
    -- alto 0x0202924C è il giocatore, il basso 0x02028FF4 è l'avversario.
    if high and low then
        -- I buffer di battaglia Poly possono troncare sempre lo slot 1. Prima
        -- di applicare i PP live, recuperiamo le quattro mosse dalla copia
        -- completa della squadra del giocatore, se presente in EWRAM.
        local scanned_player = nil
        if serialized_move_count(high.moves) < 4 then
            scanned_player = find_complete_move_copy(high, "player")
            if scanned_player and serialized_move_count(scanned_player.moves) > serialized_move_count(high.moves) then
                high.moves = merge_live_moves(scanned_player.moves, high.moves, false)
            end
        end
        high = merge_player_battle(high, player_battle_live)
        high = merge_live_ability(high, player_battle_live)
        high = apply_cached_live_ability(high, "player")
        -- La cattura aggiorna il buffer alto con il nuovo tuo Pokémon, ma il
        -- buffer basso può conservare per vari secondi la sua vecchia copia
        -- BattlePokemon. Se entrambe le copie identificano proprio il mon
        -- appena catturato, non siamo più in una lotta: conserva il giocatore
        -- e rimuovi soltanto l'avversario residuo.
        local captured_copy = captured_enemy_guard
            and same_mon_identity(high, captured_enemy_guard)
            and same_mon_identity(low, captured_enemy_guard)
        -- Se R30 viene caricato dopo la cattura non esiste ancora la
        -- transizione in memoria: riconosci comunque l'esatta coppia
        -- catturato/copia-battaglia senza trattarla come una lotta.
        local stale_copy_after_reload = not battle_was_active
            and looks_like_captured_residue(high, low)
        if captured_copy or stale_copy_after_reload then
            local ability_transferred = restore_captured_enemy_ability(
                high, captured_enemy_guard, enemy_battle_live, last_enemy, low)
            last_player = high
            last_enemy = nil
            last_player_frame = emu:currentFrame()
            battle_was_active = false
            battle_end_empty_snapshots = 0
            fainted_enemy_snapshots = 0
            scan_diagnostic = ability_transferred
                and "Cattura rilevata: abilita' live trasferita al nuovo Pokémon."
                or "Cattura rilevata: copia residua dell'avversario rimossa."
            return high, nil, "poly_after_capture"
        end
        if captured_enemy_guard and not same_mon_identity(low, captured_enemy_guard) then
            -- Un nuovo avversario è comparso: da qui la normale lettura di
            -- battaglia torna valida, anche se il Pokémon catturato è ancora
            -- il tuo caposquadra.
            captured_enemy_guard = nil
        end
        local enemy_before = low.hp
        -- Nei team degli allenatori Poly può lasciare nel buffer basso il
        -- Pokémon appena sconfitto. Il BattleMon fisso viene però aggiornato
        -- subito al nuovo ingresso: quando il primo è a 0 PS e l'altro è un
        -- Pokémon diverso con PS validi, quest'ultimo è l'avversario reale.
        local switched_enemy = false
        -- A 0 PS le copie live restano sul Pokémon appena sconfitto finché non entra il prossimo: valgono se sono di questa lotta.
        local live_is_current = battle_conditions.live_is_current()
        if low.hp == 0 and enemy_battle_live and enemy_battle_live.hp > 0
            and not same_mon_identity(low, enemy_battle_live) then
            low = apply_verified_party_metadata(enemy_battle_live, "enemy")
            switched_enemy = true
            scan_diagnostic = "Cambio avversario: BattleMon live preferito alla copia KO."
        elseif enemy_live and enemy_battle_live and (enemy_battle_live.hp > 0 or live_is_current)
            and enemy_live.personality and enemy_live.personality ~= 0
            and enemy_live.personality == enemy_battle_live.personality
            and same_ability_identity(enemy_live, enemy_battle_live)
            and not same_mon_identity(low, enemy_battle_live)
            and (same_live_ability_identity(high, player_battle_live)
                or same_player_pid(high, player_battle_live)) then
            -- Il buffer party basso può puntare a un altro componente del
            -- team (ad es. dopo Imposter). Il solo nome non basta: preferisci
            -- l'avversario attivo solo quando le due copie live indipendenti
            -- concordano su PID e statistiche e il giocatore coincide.
            low = apply_verified_party_metadata(enemy_battle_live, "enemy")
            switched_enemy = true
            scan_diagnostic = "Avversario attivo verificato dalle due copie live."
        elseif live_is_current then
            -- Dopo una fuga o una cattura capita di ritrovare lo stesso Pokémon allo stesso livello: nome e livello non bastano.
            low = merge_live_hp(low, enemy_battle_live, false)
            low = merge_live_ability(low, enemy_battle_live)
        end
        low = apply_cached_live_ability(low, "enemy")
        -- La copia di compatibilità a 0x0200D4F2 conserva talvolta la prima
        -- mossa che manca sia dal buffer party sia dal BattleMon. La usiamo
        -- esclusivamente se aggiunge una mossa verificabile e aggiorniamo
        -- comunque i PP delle altre dalla copia BattleMon.
        if enemy_live and same_mon_identity(low, enemy_live)
            and serialized_move_count(enemy_live.moves) > serialized_move_count(low.moves) then
            low.moves = merge_live_moves(enemy_live.moves, low.moves, false)
        end
        local scanned_enemy = nil
        if serialized_move_count(low.moves) < 4 then
            scanned_enemy = find_complete_move_copy(low, "enemy")
            if scanned_enemy and serialized_move_count(scanned_enemy.moves) > serialized_move_count(low.moves) then
                low.moves = merge_live_moves(scanned_enemy.moves, low.moves, false)
            end
        end
        if serialized_move_count(low.moves) < 4 then
            scan_diagnostic = "Mosse avversario incomplete: party=" .. serialized_move_count(low.moves)
                .. "/4, BattleMon=" .. serialized_move_count(enemy_battle_live and enemy_battle_live.moves)
                .. "/4, compat=" .. serialized_move_count(enemy_live and enemy_live.moves)
                .. "/4, scansione=" .. serialized_move_count(scanned_enemy and scanned_enemy.moves) .. "/4."
        elseif not switched_enemy and low.hp ~= enemy_before then
            scan_diagnostic = "Lettura diretta verificata: PS avversario aggiornati dalla RAM live."
        elseif not switched_enemy then
            scan_diagnostic = "Lettura diretta verificata: alto = tuo Pokémon, basso = avversario."
        end
        if hide_confirmed_faint(high, low) then return high, nil, "poly_after_faint" end
        last_player = high
        last_enemy = low
        last_player_frame = emu:currentFrame()
        battle_was_active = true
        battle_end_empty_snapshots = 0
        return high, low, "poly_battle"
    end
    if high then
        high = merge_player_battle(high, player_battle_live)
        high = merge_live_ability(high, player_battle_live)
        high = apply_cached_live_ability(high, "player")
        last_player = high
        last_player_frame = emu:currentFrame()
        -- In alcuni bush il buffer PartyPokemon avversario non viene creato.
        -- La vecchia copia contiene nome e PS d'ingresso, ma non specie né PS
        -- correnti; il BattleMon è completo e lo usiamo solo se identifica lo
        -- stesso Pokémon, evitando record residui della battaglia precedente.
        local fallback_enemy = enemy_live
        if enemy_battle_live and (enemy_live == nil or same_mon_identity(enemy_live, enemy_battle_live)) then
            fallback_enemy = enemy_battle_live
        end
        if fallback_enemy then
            fallback_enemy = apply_verified_party_metadata(fallback_enemy, "enemy")
            fallback_enemy = apply_cached_live_ability(fallback_enemy, "enemy")
            local captured_copy = captured_enemy_guard
                and same_mon_identity(high, captured_enemy_guard)
                and same_mon_identity(fallback_enemy, captured_enemy_guard)
            -- Stesso recupero anche per la copia BattleMon usata qui: è il
            -- caso esatto mostrato dopo la cattura di Annihilape.
            local stale_copy_after_reload = not battle_was_active
                and looks_like_captured_residue(high, fallback_enemy)
            if captured_copy or stale_copy_after_reload then
                local ability_transferred = restore_captured_enemy_ability(
                    high, captured_enemy_guard, enemy_battle_live, last_enemy, fallback_enemy)
                last_player = high
                last_enemy = nil
                last_player_frame = emu:currentFrame()
                battle_was_active = false
                battle_end_empty_snapshots = 0
                fainted_enemy_snapshots = 0
                scan_diagnostic = ability_transferred
                    and "Cattura rilevata: abilita' live trasferita al nuovo Pokémon."
                    or "Cattura rilevata: copia live residua dell'avversario rimossa."
                return high, nil, "poly_after_capture"
            end
            if captured_enemy_guard and not same_mon_identity(fallback_enemy, captured_enemy_guard) then
                captured_enemy_guard = nil
            end
            if hide_confirmed_faint(high, fallback_enemy) then return high, nil, "poly_after_faint" end
            last_enemy = fallback_enemy
            battle_was_active = true
            battle_end_empty_snapshots = 0
            scan_diagnostic = fallback_enemy == enemy_battle_live
                and "Lettura diretta: tuo Pokémon + record live completo dell'avversario."
                or "Lettura diretta: tuo Pokémon + copia live dell'avversario."
            return high, fallback_enemy, "poly_battle_live_enemy"
        end
        scan_diagnostic = "Lettura lotta legacy: rilevato solo il tuo Pokémon."
        return high, nil, "poly_player_only"
    end
    -- Alcuni incontri iniziali della hack usano solo le due copie live e non
    -- aggiornano i buffer PartyPokemon. Questo ramo entra solo quando il
    -- buffer alto è vuoto, quindi non modifica la lettura diretta normale.
    if player_live and enemy_live then
        local resolved_player = player_live
        local resolved_enemy = enemy_live
        if same_player_pid(player_live, player_battle_live) then
            resolved_player = merge_player_battle(player_live, player_battle_live)
        elseif same_mon_identity(player_live, player_battle_live) then
            resolved_player = player_battle_live
        end
        if same_mon_identity(enemy_live, enemy_battle_live) then resolved_enemy = enemy_battle_live end
        resolved_player = apply_verified_party_metadata(resolved_player, "player")
        resolved_enemy = apply_verified_party_metadata(resolved_enemy, "enemy")
        resolved_player = apply_cached_live_ability(resolved_player, "player")
        resolved_enemy = apply_cached_live_ability(resolved_enemy, "enemy")
        if hide_confirmed_faint(resolved_player, resolved_enemy) then return resolved_player, nil, "poly_after_faint" end
        last_player = resolved_player
        last_player_frame = emu:currentFrame()
        battle_was_active = true
        battle_end_empty_snapshots = 0
        last_enemy = resolved_enemy
        scan_diagnostic = "Lettura copie live: dati del giocatore verificati."
        return resolved_player, resolved_enemy, "poly_live_battle"
    end
    if low then
        low = apply_cached_live_ability(low, "enemy")
        scan_diagnostic = "Rilevato solo il buffer avversario."
        last_enemy = low
        battle_was_active = true
        battle_end_empty_snapshots = 0
        return nil, low, "poly_enemy_only"
    end
    -- I buffer live restano vuoti subito dopo una lotta. Non possiamo dedurre
    -- una cattura dai PS dell'avversario: anche una fuga lascerebbe PS > 0.
    -- Manteniamo dunque l'ultimo tuo Pokémon finché la ROM non fornisce un
    -- segnale esplicito di cattura.
    if battle_was_active then
        battle_end_empty_snapshots = battle_end_empty_snapshots + 1
        if battle_end_empty_snapshots >= 2 then
            battle_was_active = false
            battle_end_empty_snapshots = 0
            last_enemy = nil
        end
    end
    if last_player then
        scan_diagnostic = "Fuori battaglia: ultimo tuo Pokémon verificato mantenuto."
        return last_player, nil, "cached_player"
    end
    scan_diagnostic = "In attesa di una lotta: i buffer non sono attivi fuori battaglia."
    return nil, nil, "not_found"
end

-- Gli stadi sono separati dalle statistiche base inviate nell'oggetto mon.
-- La copia BattleMon può restare in RAM dopo la lotta o durante un cambio:
-- leggila solo col flag di battaglia e un'identità compatibile col pannello.
local battle_stage_payload
do
    battle_stage_payload = function(mon, address)
        if mon == nil or not game_reports_active_battle() then return "" end
        local live = read_poly_battle_info(address, true)
        if live == nil or not (same_live_ability_identity(mon, live) or same_player_pid(mon, live)) then
            return ""
        end
        -- statStages[0] è il segnaposto PS e resta sul valore neutro 6.
        -- Gli indici successivi sono ATK, DEF, SPE, SPA, SPD, ACC, EVA.
        if u8(address + 0x16) ~= 6 then return "" end
        local stages = {}
        for _, offset in ipairs({ 0x17, 0x18, 0x1A, 0x1B, 0x19, 0x1C, 0x1D }) do
            local value = u8(address + offset)
            if type(value) ~= "number" or value < 0 or value > 12 then return "" end
            stages[#stages + 1] = tostring(value - 6)
        end
        return table.concat(stages, ":")
    end

    -- Quando l'avversario valuta un cambio, per qualche fotogramma il gioco mette nella copia live gli altri della squadra, uno per volta;
    -- l'altra copia cambia solo quando qualcuno entra davvero. Finché non coincidono, true = lascia l'istantanea di prima, per due
    -- secondi al massimo (nelle lotte doppie capitano tre letture di fila). Senza l'altra copia non si può sapere: si scrive sempre.
    local skipped = 0
    battle_conditions.enemy_swapped = function()
        local entered = POLY_BATTLE_ENEMY_INFO and read_poly_battle_info(POLY_BATTLE_ENEMY_INFO)
        local live = read_poly_battle_info(POLY_LIVE_BATTLE_ENEMY, true)
        skipped = game_reports_active_battle() and entered and live and not same_player_pid(entered, live) and skipped + 1 or 0
        return skipped >= 1 and skipped <= 8
    end
end

local function serialize(mon)
    if mon == nil then return "" end
    -- In coda a ogni mossa i dati della ROM: potenza e precisione (vuote dove il riepilogo del gioco mette i trattini), tipo e classe.
    local moves = (mon.moves or ""):gsub("[^;]+", function(entry)
        local record = POLY_MOVE_DATA_BASE + tonumber(entry:match("^%d+")) * POLY_MOVE_DATA_SIZE
        local packed, accuracy = u16(record + 0x0A), u16(record + 0x0C) % 128
        local kind, class, power = packed % 32, math.floor(packed / 32) % 4, math.floor(packed / 128)
        return table.concat({ entry, power > 1 and power or "", accuracy > 0 and accuracy or "",
            battle_conditions.type_text(kind, kind) or "", ({ [0] = "Physical", "Special", "Status" })[class] or "" }, ":")
    end)
    return table.concat({ mon.name, mon.species, mon.level, mon.hp, mon.max_hp, mon.atk, mon.def, mon.spa, mon.spd, mon.spe, mon.nature, mon.shiny, mon.item, mon.ability or -1, moves }, ",")
end

-- Stato separato dal diario: soltanto un CMD_BATTLE_START nuovo e osservato
-- dal vivo conferma il tipo della lotta corrente. Mai usare la coda storica.
function battle_conditions.new_opponent_kind_guard()
    local g = { frame = nil, queue_frame = nil, active = false, kind = nil, pending = nil, pending_frame = nil }
    function g:tick(frame, active)
        local live = self.frame ~= nil and frame == self.frame + 1
        if self.frame ~= nil and not live then self.kind, self.pending, self.pending_frame = nil, nil, nil end
        if self.active and not active then self.kind, self.pending, self.pending_frame = nil, nil, nil end
        if self.pending_frame and frame - self.pending_frame > 120 then self.pending, self.pending_frame = nil, nil end
        if active and not self.active then self.kind, self.pending, self.pending_frame = self.pending, nil, nil end
        self.active, self.frame = active, frame
        return live
    end
    function g:queue(frame, available)
        local live = available and self.queue_frame ~= nil and frame == self.queue_frame + 1
        if not available or (self.queue_frame ~= nil and frame ~= self.queue_frame + 1) then
            self.kind, self.pending, self.pending_frame = nil, nil, nil
        end
        self.queue_frame = available and frame or nil
        return live
    end
    function g:command(command, wild, live)
        if command == 'CMD_BATTLE_END' then
            self.kind, self.pending, self.pending_frame = nil, nil, nil
        elseif command == 'CMD_BATTLE_START' and live then
            if self.active then self.kind, self.pending, self.pending_frame = wild, nil, nil
            else self.kind, self.pending, self.pending_frame = nil, wild, self.frame end
        end
    end
    function g:is_wild(frame) return self.frame == frame and self.active and self.kind == true end
    function g:reset() self.frame, self.queue_frame, self.active, self.kind, self.pending, self.pending_frame = nil, nil, false, nil, nil, nil end
    return g
end
battle_conditions.opponent_kind_guard = battle_conditions.new_opponent_kind_guard()
-- Independent closure: journal failures must never block game logic or reset.
do
    local create=(function()
-- RunHistoryJournal.lua: local append-only journal, independent of emulator RAM.
-- All inputs are supplied by the bridge and must already be verified.
-- API:
--   local create = (function() <this module> end)()
--   local history = create({path=PATH, rom='startab-20261205', clock=os.time, utc=os.date})
--   history:observe({rom_ok=true, frame=FRAME, seed=SEED})
--   history:starter({verified=true, name=NAME, speciesId=ID, position=0..2})
--   history:shiny({verified=true, source='enemy'/'player', name=NAME,
--                  speciesId=ID, personality='0123ABCD', level=OPTIONAL})
--   history:prepare_reset('ko') before a synchronous KO reset (nil clears)
--   history:reset('reset'/'ko'/'new_run') in the emulator reset callback
-- Returns false,error when a required write fails, never writes game state.
return function(config)
    assert(type(config)=='table' and type(config.path)=='string' and config.path~='', 'history path required')
    assert(type(config.rom)=='string' and config.rom:match('^[%w_.-]+$'), 'ROM fingerprint required')
    local clock=config.clock or os.time
    local utc=config.utc or os.date
    local ticks=config.ticks or os.clock
    local state={active=nil, seed=nil, lastframe=nil, starter_recorded=false, shinies={}, serial=0, last_error=nil, existing_ids={}, pending_reason=nil, pending_rollback=false}
    local function integer(x) return type(x)=='number' and x==math.floor(x) end
    local function validseed(x) return integer(x) and x>0 and x<4294967296 end
    local function validtext(s,maxlen) return type(s)=='string' and #s>0 and #s<=maxlen end
    local function quote(s)
        return '"'..tostring(s):gsub('[%z\1-\31\\"]',function(c)
            if c=='\\' then return '\\\\' end
            if c=='"' then return '\\"' end
            return string.format('\\u%04x',c:byte())
        end)..'"'
    end
    local function timestamp()
        local ok,result=pcall(utc,'!%Y-%m-%dT%H:%M:%SZ',clock())
        return ok and type(result)=='string' and result or ''
    end
    local function line(kind, id, fields)
        local data={'"version":1','"kind":'..quote(kind),'"runId":'..quote(id),'"ts":'..quote(timestamp())}
        for _,field in ipairs(fields or {}) do
            local name,val=field[1],field[2]
            if val~=nil then data[#data+1]=quote(name)..':'..(type(val)=='number' and tostring(val) or quote(val)) end
        end
        return '{'..table.concat(data,',')..'}'
    end
    local function append(text)
        local f,err=io.open(config.path,'a+b')
        if not f then state.last_error=tostring(err);return false,state.last_error end
        local ok,msg=pcall(function()
            local size=assert(f:seek('end'))
            if size>0 then
                assert(f:seek('set',size-1));local last=f:read(1)
                assert(f:seek('end'))
                if last~='\n' then assert(f:write('\n')) end
            end
            assert(f:write(text,'\n'));assert(f:flush())
        end)
        local closed,close_err=pcall(function() assert(f:close()) end)
        if not ok or not closed then state.last_error=tostring(msg or close_err);return false,state.last_error end
        state.last_error=nil;return true
    end
    local function readstr(line,key)
        return line:match('"'..key..'":"([%w_.%-]+)"')
    end
    local function readnum(line,key)
        return tonumber(line:match('"'..key..'":(%d+)'))
    end
    -- Replay only our constrained record identifiers. Malformed lines never
    -- overwrite user data; last active run is resumed only for matching seed.
    local function recover()
        local f=io.open(config.path,'rb');if not f then return end
        local previous=nil
        for row in f:lines() do
            local kind,id
            if row:match('^%{"version":1,') and row:sub(-1)=='}' then kind=readstr(row,'kind');id=readstr(row,'runId') end
            if kind=='run' and id then
                state.existing_ids[id]=true
                local seed=tonumber(readstr(row,'seed'));local rom=readstr(row,'rom')
                if validseed(seed) and rom==config.rom then previous={id=id,seed=seed,starter=false,shinies={}} else previous=nil end
            elseif previous and id==previous.id then
                if kind=='finish' then previous=nil
                elseif kind=='starter' then previous.starter=true
                elseif kind=='shiny' then
                    local source=readstr(row,'source');local pid=readstr(row,'personality');local species=readnum(row,'speciesId')
                    if (source=='enemy' or source=='player') and pid and species then previous.shinies[pid]=true end
                end
            end
        end
        f:close()
        if previous then state.active=previous.id;state.seed=previous.seed;state.starter_recorded=previous.starter;state.shinies=previous.shinies end
    end
    local ok,err=pcall(recover)
    if not ok then state.active=nil;state.seed=nil;state.starter_recorded=false;state.shinies={};state.last_error=tostring(err) end
    local function new_id(seed)
        local t=math.floor(clock());local c=math.floor((ticks()%1000000)*1000000)
        local id
        repeat state.serial=state.serial+1;id=string.format('%d-%d-%d-%u',t,c,state.serial,seed) until not state.existing_ids[id]
        return id
    end
    local function finish(reason)
        if not state.active then return true end
        local accepted={reset=true,ko=true,new_run=true,rom_changed=true,unknown=true}
        if not accepted[reason] then reason='unknown' end
        local saved,why=append(line('finish',state.active,{{'reason',reason}}))
        if not saved then return false,why end
        state.active=nil;state.seed=nil;state.starter_recorded=false;state.shinies={}
        return true
    end
    local history={}
    function history:observe(sample)
        if type(sample)~='table' then return false,'unverified state' end
        if sample.rom_ok~=true then
            -- The emulator may be temporarily without a ROM while loading.
            -- Suspend history; do not falsely close a resumable run.
            state.lastframe=nil;return false,'unverified ROM'
        end
        if not integer(sample.frame) or sample.frame<0 then return false,'unverified frame' end
        -- A frame rollback alone can be a loaded save state or rewind, not
        -- necessarily a new run. Only the emulator reset callback is certain.
        if state.lastframe and sample.frame<state.lastframe then state.pending_rollback=true end
        state.lastframe=sample.frame
        if not validseed(sample.seed) then return true end
        if state.active and state.seed~=sample.seed then
            -- A seed change without an observed reset can also be a loaded
            -- save state, so do not claim a known reset or KO.
            local saved,why=finish('unknown');if not saved then return false,why end
        end
        state.pending_rollback=false
        if not state.active then
            local id=new_id(sample.seed)
            local saved,why=append(line('run',id,{{'seed',tostring(sample.seed)},{'rom',config.rom}}))
            if not saved then return false,why end
            state.active=id;state.existing_ids[id]=true;state.seed=sample.seed;state.starter_recorded=false;state.shinies={}
        end
        return true
    end
    function history:starter(record)
        if not state.active or state.starter_recorded then return false,'no active run or already recorded' end
        if type(record)~='table' or record.verified~=true or not validtext(record.name,80)
            or not integer(record.speciesId) or record.speciesId<1 or record.speciesId>1572
            or not integer(record.position) or record.position<0 or record.position>2 then return false,'unverified starter' end
        local saved,why=append(line('starter',state.active,{{'name',record.name},{'speciesId',record.speciesId},{'position',record.position}}))
        if not saved then return false,why end
        state.starter_recorded=true;return true
    end
    function history:shiny(record)
        if not state.active then return false,'no active run' end
        if type(record)~='table' or record.verified~=true or (record.source~='enemy' and record.source~='player')
            or not validtext(record.name,80) or not integer(record.speciesId) or record.speciesId<1 or record.speciesId>1572
            or type(record.personality)~='string' or not record.personality:match('^%x%x%x%x%x%x%x%x$')
            or (record.level~=nil and (not integer(record.level) or record.level<1 or record.level>100)) then return false,'unverified shiny' end
        -- Solo la personalità: con la Mega Evoluzione o evolvendo cambia la specie, ma il Pokémon è lo stesso.
        local pid=record.personality:upper()
        if state.shinies[pid] then return true end
        local saved,why=append(line('shiny',state.active,{{'source',record.source},{'name',record.name},{'speciesId',record.speciesId},{'personality',pid},{'level',record.level}}))
        if not saved then return false,why end
        state.shinies[pid]=true;return true
    end
    function history:prepare_reset(reason)
        if reason~=nil and reason~='ko' and reason~='reset' and reason~='new_run' then return false end
        state.pending_reason=reason;return true
    end
    function history:reset(reason)
        local saved,why=finish(reason or state.pending_reason or 'reset');if not saved then return false,why end
        state.pending_reason=nil;state.pending_rollback=false;state.lastframe=nil;return true
    end
    function history:status()
        return {runId=state.active,seed=state.seed,starterRecorded=state.starter_recorded,error=state.last_error}
    end
    return history
end

    end)()
    battle_conditions.history=create({
        path=(os.getenv('LOCALAPPDATA') or '.')..'\\KaizoIronmonRunDesk\\run-history.jsonl',
        -- Nome della patch scritto dal launcher nella mappa: le run di patch diverse restano separate.
        rom=ROM_MAP.rom_label or 'rom-sconosciuta'
    })
    battle_conditions.history_wait_boot=false
    battle_conditions.history_screen=console:createBuffer('Storico run')
    battle_conditions.history_note=nil
    function battle_conditions.history_report(message)
        if message==battle_conditions.history_note then return end
        battle_conditions.history_note=message
        battle_conditions.history_screen:clear()
        battle_conditions.history_screen:print(message..'\n')
    end
    function battle_conditions.history_safe(method,...)
        local success,ok,err=pcall(method,battle_conditions.history,...)
        if not success or not ok then
            battle_conditions.history_report('Storico non aggiornato: '..tostring(success and err or ok))
        else
            battle_conditions.history_report('Storico run locale attivo.')
        end
        return success and ok
    end
end
do
    local function has_bit(value, bit)
        return math.floor(value / bit) % 2 == 1
    end

    -- La mappa e la lotta vengono inizializzate in momenti diversi. La
    -- traccia reale mostra fino a 501 frame con meteo lotta ancora a zero.
    -- Conserviamo una previsione esplicitamente provvisoria solo all'ingresso
    -- osservato, per massimo 600 frame; non la usiamo caricando a lotta avviata.
    local was_battle, last_frame, entered_frame, entry_weather = nil, nil, nil, nil
    local function map_weather()
        if not ROM_MAP.weather then return nil end
        local current, next_weather = u32(ROM_MAP.weather), u32(ROM_MAP.weather + 4)
        if type(current) ~= "number" or current ~= next_weather then return nil end
        if current == 0 then return "" end
        if current == 3 then return "rain" end
        if current == 4 then return "snow" end
        if current == 12 then return "sun" end
        return nil
    end

    battle_conditions.reset_weather = function()
        was_battle, last_frame, entered_frame, entry_weather = nil, nil, nil, nil
    end

    battle_conditions.weather = function()
        local now = emu:currentFrame()
        if last_frame and now < last_frame then battle_conditions.reset_weather() end
        last_frame = now
        local in_battle = game_reports_active_battle()
        if not in_battle then
            was_battle, entered_frame, entry_weather = false, nil, nil
            return map_weather()
        end
        if was_battle == false then entered_frame, entry_weather = now, map_weather() end
        was_battle = true
        local flags = u16(ROM_MAP.battle_flags)
        if type(flags) ~= "number" or flags < 0 or flags > 65535 then return nil end
        if flags == 0 and entered_frame and now - entered_frame < 600
            and entry_weather and entry_weather ~= "" and map_weather() == entry_weather then
            return entry_weather .. ":pending"
        end
        -- I flag meteo extra della hack non sono ancora identificati: non
        -- confonderli con una delle quattro condizioni richieste.
        if flags >= 0x400 or has_bit(flags, 0x100) or has_bit(flags, 0x04) then return nil end
        -- La tabella Poly a 0x083B3644 associa ad ogni maschera il suo
        -- identificativo di animazione meteo: 9 rain, 10 sun, 11 sand,
        -- 12 hail, 36 snow, 29 strong winds. Non sono le maschere FireRed retail.
        local names = {}
        if has_bit(flags, 0x01) or has_bit(flags, 0x02) then names[#names + 1] = "rain" end
        if has_bit(flags, 0x08) or has_bit(flags, 0x10) then names[#names + 1] = "sun" end
        if has_bit(flags, 0x20) then names[#names + 1] = "sandstorm" end
        if has_bit(flags, 0x40) then names[#names + 1] = "hail" end
        if has_bit(flags, 0x80) then names[#names + 1] = "snow" end
        if has_bit(flags, 0x200) then names[#names + 1] = "strongwinds" end
        if #names > 1 then return nil end
        if names[1] and entry_weather and names[1] ~= entry_weather then entry_weather = nil end
        return names[1] or ""
    end

    -- I tipi sono letti solo dal record live che corrisponde al Pokémon
    -- attuale: la copia compatta può restare in memoria dopo la battaglia.
    -- I valori osservati sono gli ID tipo FireRed aumentati di uno; 10 è
    -- il tipo misterioso/assenza e non è un tipo da mostrare come difesa.
    battle_conditions.live_types = function(mon, address)
        if mon == nil or not game_reports_active_battle() then return nil end
        local live = read_poly_battle_info(address, true)
        if live == nil or not (same_live_ability_identity(mon, live) or same_player_pid(mon, live)) then
            return nil
        end
        -- +0x22 vale 10 (nessun terzo tipo) in tutti i dump verificati.
        -- Un altro valore potrebbe indicare un terzo tipo non ancora validato.
        if u8(address + 0x22) ~= 10 then return nil end
        return battle_conditions.type_text(u8(address + 0x20), u8(address + 0x21))
    end
    battle_conditions.enemy_types = battle_conditions.live_types
    battle_conditions.type_text = function(a, b)
        local names = { [1]='Normal', [2]='Fighting', [3]='Flying', [4]='Poison',
            [5]='Ground', [6]='Rock', [7]='Bug', [8]='Ghost', [9]='Steel',
            [11]='Fire', [12]='Water', [13]='Grass', [14]='Electric',
            [15]='Psychic', [16]='Ice', [17]='Dragon', [18]='Dark', [19]='Fairy' }
        if not names[a] or not names[b] then return nil end
        if a == b then return names[a] end
        return names[a] .. '|' .. names[b]
    end
    -- Il tuo Pokémon ha i tipi anche fuori dalla lotta, quando il record live non c'è: sono quelli della sua specie
    -- nella tabella della ROM (+6 e +7). In lotta comandano quelli live, che seguono Mega Evoluzione e cambi di tipo.
    battle_conditions.player_types = function(mon, address)
        local live = battle_conditions.live_types(mon, address)
        local species = mon and mon.species
        if live or species == nil or species < 1 or species > POLY_SPECIES_COUNT then return live end
        local record = POLY_SPECIES_INFO_BASE + ((species - 1) * POLY_SPECIES_INFO_SIZE)
        return battle_conditions.type_text(u8(record + 6), u8(record + 7))
    end

    battle_conditions.status = function(mon, address)
        if mon == nil then return nil end
        local status1, status2
        if game_reports_active_battle() and battle_conditions.live_is_current() then
            local live = read_poly_battle_info(address, true)
            if live == nil or not (same_live_ability_identity(mon, live) or same_player_pid(mon, live)) then
                return nil
            end
            status1, status2 = unsigned32(u32(address + 0x4E)), unsigned32(u32(address + 0x52))
        else
            -- PartyPokemon conserva lo stato permanente non cifrato; la
            -- confusione è transitoria e non si usa fuori battaglia, né
            -- finché la copia live è quella della lotta prima.
            if mon.status1 == nil then return nil end
            status1, status2 = unsigned32(mon.status1), 0
        end
        local conditions = {}
        if status1 % 8 ~= 0 then conditions[#conditions + 1] = "sleeping" end
        if has_bit(status1, 0x08) or has_bit(status1, 0x80) then conditions[#conditions + 1] = "poison" end
        if has_bit(status1, 0x10) then conditions[#conditions + 1] = "burn" end
        if has_bit(status1, 0x20) then conditions[#conditions + 1] = "frozen" end
        if has_bit(status1, 0x40) then conditions[#conditions + 1] = "paralysis" end
        -- Stato permanente singolo: se la lettura è transitoria/corrotta
        -- non attribuire condizioni incompatibili al Pokémon.
        if #conditions > 1 then return nil end
        if status2 % 8 ~= 0 then conditions[#conditions + 1] = "confusion" end
        return table.concat(conditions, ":")
    end
end

-- Preview sperimentale: legge solo i campi della ROM Poly verificata.
-- Non si presenta come party e non scrive RAM. OAK viene emesso in un
-- pacchetto temporaneo: una volta verificato con i due seed e con la
-- struttura, la stessa identita' resta valida finche' tutti coincidono.
local starter_preview
do
    local verified_key, previous_frame = nil, nil
    local function clear() verified_key = nil end
    local function species_name(id)
        local addr = POLY_SPECIES_INFO_BASE + ((id - 1) * 0x110) + 0x38
        local chars = {}
        for i = 0, 12 do
            local c = u8(addr + i)
            if c == 0xFF then break end
            if c >= 0xBB and c <= 0xD4 then chars[#chars + 1] = string.char(65 + c - 0xBB)
            elseif c >= 0xD5 and c <= 0xEE then chars[#chars + 1] = string.char(97 + c - 0xD5)
            elseif c >= 0xA1 and c <= 0xAA then chars[#chars + 1] = string.char(48 + c - 0xA1)
            elseif c == 0x00 then chars[#chars + 1] = ' '
            elseif c == 0x06 then chars[#chars + 1] = 'É'
            elseif c == 0x1B then chars[#chars + 1] = 'é'
            elseif c == 0xB5 then chars[#chars + 1] = '♂'
            elseif c == 0xB6 then chars[#chars + 1] = '♀'
            elseif c == 0xAD then chars[#chars + 1] = '.'
            elseif c == 0xAE then chars[#chars + 1] = '-'
            elseif c == 0xB3 or c == 0xB4 then chars[#chars + 1] = "'"
            elseif c == 0xF0 then chars[#chars + 1] = ' '
            else return nil end
        end
        return table.concat(chars):gsub('^%s*(.-)%s*$', '%1')
    end
    battle_conditions.starter_species_name = species_name
    starter_preview = function(player, enemy)
        local frame = emu:currentFrame()
        if previous_frame and frame < previous_frame then clear() end
        previous_frame = frame
        if player ~= nil or enemy ~= nil or game_reports_active_battle() then clear(); return "" end
        -- Le due firme controllano il codice BPRE e la tabella specie della
        -- specifica patch, incluse le copie con livelli modificati.
        if u32(0x080000AC) ~= 0x45525042 or species_name(1) ~= "BULBASAUR"
            or (species_name(847) or ""):upper() ~= "BARRASKEWDA" then clear(); return "" end
        local ptr = unsigned32(u32(ROM_MAP.saveblock1_ptr))
        if ptr < EWRAM_BASE or ptr + 0x3B6C > EWRAM_BASE + EWRAM_SIZE then clear(); return "" end
        local seed = unsigned32(u32(ptr + 0x3B68))
        if seed == 0 or seed ~= poly_run_seed() then clear(); return "" end
        local species = {u16(ptr + 0x31F4), u16(ptr + 0x31F6), u16(ptr + 0x31F8)}
        local selected, rival, confirmed = u16(ptr + 0x31FC), u16(ptr + 0x31FE), u16(ptr + 0x3200)
        -- Il valore dell'altro starter non ha un massimo fisso: il 16/12 (Palkia, Rayquaza,
        -- Giratina) valeva 4. Serve solo a confrontare il salvataggio con il pacchetto OAK.
        if selected > 2 or confirmed ~= 255 then clear(); return "" end
        for i = 1, 3 do
            if species[i] < 1 or species[i] > 1572 then clear(); return "" end
        end
        local name = species_name(species[selected + 1])
        if not name or name == "" or name == "Pokémon" or name:find("?", 1, true) or name:find("[,;:\r\n]") then clear(); return "" end
        local key = table.concat({seed, species[1], species[2], species[3], selected, rival}, ":")
        if verified_key ~= key then
            clear()
            local raw = emu:readRange(POLY_TRACKER_LEAD_BASE, POLY_TRACKER_LEAD_SIZE)
            if type(raw) ~= "string" or #raw < POLY_TRACKER_LEAD_SIZE then return "" end
            for packet in raw:gmatch("[^%z]+") do
                local packet_seed = tonumber(packet:match("%$SEED;(%d+)%$") or packet:match("^SEED;(%d+)%$"))
                local active, other, pick, picked = packet:match("OAK;(%d+)|(%d+)|(%d+)|(%d+)%$")
                local group, map = packet:match("MAP;(%d+)|(%d+)%$")
                -- Camera (4,1), pianterreno (4,0), laboratorio (4,3) e
                -- Biancavilla (3,0): gli identificativi sono da confermare
                -- in gioco nella hack, come l'associazione degli indici.
                local area = (tonumber(group) == 4 and (tonumber(map) == 0 or tonumber(map) == 1 or tonumber(map) == 3))
                    or (tonumber(group) == 3 and tonumber(map) == 0)
                if area and packet_seed == seed and tonumber(active) == 1
                    and tonumber(other) == rival and tonumber(pick) == selected and tonumber(picked) == confirmed then
                    verified_key = key
                    break
                end
            end
        end
        if verified_key ~= key then return "" end
        return tostring(selected) .. ":" .. name
    end
end
-- Telemetria transient RIVAL: conservare solo dati coerenti con OAK/seed della run.
do
    local state = { seed=nil, selected=nil, species=nil, mine='', rival='', actual=false, prediction_key=nil, after_pick=false }
    battle_conditions.starter_recorder = {}
    state.predict = (function()
-- Predictor della scelta starter di Blu nella ROM StartAB 2026-12-05.
-- Non scrive memoria; verifica le routine coinvolte prima di prevedere.
return function(read32, bxor)
    local modulus, half = 4294967296, 65536
    -- Le routine di Poly copiate qui sotto: la mappa le contiene solo se le ha ritrovate uguali.
    local signatures = ROM_MAP.rival
    local function u32(address) return read32(address)%modulus end
    local function mul32(a,b)
        a,b=a%modulus,b%modulus
        local lo=(a%half)*(b%half)
        local middle=(math.floor(a/half)*(b%half)+(a%half)*math.floor(b/half))%half
        return (lo+middle*half)%modulus
    end
    local function mix(x)
        x=(x+0x9E3779B9)%modulus
        x=bxor(x,math.floor(x/half))
        x=mul32(x,0x85EBCA6B)
        x=bxor(x,math.floor(x/8192))
        x=mul32(x,0xC2B2AE35)
        return bxor(x,math.floor(x/half))
    end
    return function(ptr, selected)
        if type(ptr)~='number' or ptr<0x02000000 or ptr+0x3B90>0x02040000 or ptr%4~=0
            or type(selected)~='number' or selected%1~=0 or selected<0 or selected>2 or not signatures then return nil end
        for _,sig in ipairs(signatures) do
            local ok,value=pcall(u32,sig[1])
            if not ok or value~=sig[2] then return nil end
        end
        local seed=u32(ptr+0x3B68)
        if seed==0 then return nil end
        local key=bxor(0x0A4B0002,selected)
        local h=mix(bxor(seed,(key*half)%modulus,math.floor(key/2)))
        local a,b,c,d=u32(ptr+0x3B80),u32(ptr+0x3B84),u32(ptr+0x3B88),u32(ptr+0x3B8C)
        if a~=0 or b~=0 or c~=0 or d~=0 then
            h=mix(bxor(h,a,mul32(key,0x9E3779B9)))
            h=mix(bxor(h,b,(key*2048)%modulus))
            h=mix(bxor(h,c,math.floor(key/128)))
            h=mix(bxor(h,d,mul32(key,0x85EBCA6B)))
        end
        return (selected+1+(h%2))%3
    end
end

    end)()(u32,bxor)
    function battle_conditions.starter_recorder.clear()
        state.seed=nil; state.selected=nil; state.species=nil; state.mine=''; state.rival=''; state.actual=false; state.prediction_key=nil; state.after_pick=false
        state.mismatch_since=nil; state.mismatch_frame=nil
    end
    function battle_conditions.starter_recorder.mine() return state.mine end
    function battle_conditions.starter_recorder.rival() return state.rival end
    function battle_conditions.starter_recorder.verified()
        if not state.seed or not state.species then return nil end
        return {seed=state.seed,selected=state.selected,species=state.species[state.selected+1],name=state.mine}
    end
    -- Il gioco sposta il salvataggio in RAM a ogni cambio di mappa e uscita dai menu: un frame che cade
    -- a metà spostamento legge seme e starter sbagliati. Si dimentica tutto solo se la differenza dura un secondo.
    local function lasting_mismatch()
        local frame=emu:currentFrame()
        if state.mismatch_frame~=frame-1 then state.mismatch_since=frame end
        state.mismatch_frame=frame
        if frame-state.mismatch_since<60 then return false end
        battle_conditions.starter_recorder.clear()
        return true
    end
    function battle_conditions.starter_recorder.tick()
        local ptr=unsigned32(u32(ROM_MAP.saveblock1_ptr))
        if ptr < EWRAM_BASE or ptr + 0x3B6C > EWRAM_BASE + EWRAM_SIZE or ptr%4 ~= 0 then return end
        local seed=unsigned32(u32(ptr+0x3B68))
        if state.seed and state.seed~=seed and not lasting_mismatch() then return end
        if seed==0 or seed~=poly_run_seed() then return end
        local selected, other, confirmed=u16(ptr+0x31FC),u16(ptr+0x31FE),u16(ptr+0x3200)
        local species={u16(ptr+0x31F4),u16(ptr+0x31F6),u16(ptr+0x31F8)}
        -- Niente massimo per other (16/12: valeva 4): basta che coincida con il pacchetto OAK.
        if selected>2 then return end
        for i=1,3 do if species[i]<1 or species[i]>POLY_SPECIES_COUNT then return end end
        local raw=emu:readRange(POLY_TRACKER_LEAD_BASE,POLY_TRACKER_LEAD_SIZE)
        if type(raw)~='string' or #raw<POLY_TRACKER_LEAD_SIZE then return end
        if not state.seed and confirmed==255 then
            for packet in raw:gmatch('[^%z]+') do
                local packet_seed=tonumber(packet:match('%$SEED;(%d+)%$') or packet:match('^SEED;(%d+)%$'))
                local active,oak_other,pick,picked=packet:match('OAK;(%d+)|(%d+)|(%d+)|(%d+)%$')
                local group,map=packet:match('MAP;(%d+)|(%d+)%$')
                local area=(tonumber(group)==4 and (tonumber(map)==0 or tonumber(map)==1 or tonumber(map)==3)) or (tonumber(group)==3 and tonumber(map)==0)
                if area and packet_seed==seed and tonumber(active)==1 and tonumber(oak_other)==other and tonumber(pick)==selected and tonumber(picked)==255 then
                    local name=battle_conditions.starter_species_name(species[selected+1])
                    if name and name~='' and not name:find('[,;:\r\n?]') then
                        state.seed=seed; state.selected=selected; state.species=species
                        state.mine=tostring(selected)..':'..name
                    end
                    break
                end
            end
        end
        if not state.seed and confirmed==selected then
            -- A scelta fatta (bridge caricato dopo il laboratorio o mGBA riaperto a run iniziata) il salvataggio
            -- conserva i tre starter e quello preso: vale solo se il tuo primo Pokémon è proprio quella specie.
            local party=read_poly_capture_copy(POLY_HIGH_BUFFER)
            local name=battle_conditions.starter_species_name(species[selected+1])
            if party and party.species==species[selected+1] and name and name~='' and not name:find('[,;:\r\n?]') then
                state.seed=seed; state.selected=selected; state.species=species
                state.mine=tostring(selected)..':'..name; state.after_pick=true
            end
        end
        if not state.seed or state.seed~=seed or selected~=state.selected then return end
        for i=1,3 do if species[i]~=state.species[i] then lasting_mismatch(); return end end
        -- Ricalcola se le parole che influenzano il seed cambiano prima
        -- della scelta; la telemetria reale prevale sempre sulla previsione.
        -- Il pronostico usa parole che possono cambiare dopo la scelta: solo dal laboratorio.
        if not state.actual and not state.after_pick then
            local prediction_key=table.concat({seed,selected,unsigned32(u32(ptr+0x3B80)),unsigned32(u32(ptr+0x3B84)),unsigned32(u32(ptr+0x3B88)),unsigned32(u32(ptr+0x3B8C))},':')
            if prediction_key~=state.prediction_key then
                local index=state.predict(ptr,selected)
                state.prediction_key=index~=nil and prediction_key or nil
                state.rival=''
                if index~=nil and index~=selected then
                    local name=battle_conditions.starter_species_name(species[index+1])
                    if name and name~='' and not name:find('[,;:\r\n?]') then
                        state.rival=tostring(index)..':'..name
                    end
                end
            end
        end
        if confirmed~=state.selected or state.actual then return end
        for packet in raw:gmatch('[^%z]+') do
            local value=packet:match('RIVAL;(%d+)%$') or packet:match('RIVAL;(%d+)$')
            if value then
                local id=tonumber(value)
                local index=nil
                for i=1,3 do
                    if i~=state.selected+1 and state.species[i]==id then
                        if index~=nil then index=-1 else index=i-1 end
                    end
                end
                if index~=nil then
                    local name=battle_conditions.starter_species_name(id)
                    if name and name~='' and not name:find('[,;:\r\n?]') then state.rival=(index<0 and '?' or tostring(index))..':'..name; state.actual=true end
                end
            end
        end
        -- A scelta fatta il pacchetto RIVAL non c'è più: il rivale si riconosce alla sua lotta,
        -- un allenatore che manda in campo proprio uno degli altri due starter.
        -- shortcut: non controlla che l'allenatore sia il rivale; se servisse, leggere la sua classe dalla lotta.
        if not state.actual and state.after_pick and last_enemy and game_reports_active_battle()
            and battle_conditions.run_log and battle_conditions.run_log.wild == false then
            local index, rival_name=nil, nil
            for i=1,3 do
                local name=battle_conditions.starter_species_name(state.species[i])
                if i~=state.selected+1 and name and normalized_species_name(name)==normalized_species_name(last_enemy.name) then
                    if index~=nil then index=-1 else index, rival_name=i-1, name end
                end
            end
            if index~=nil and index>=0 and not rival_name:find('[,;:\r\n?]') then
                state.rival=tostring(index)..':'..rival_name; state.actual=true
            end
        end
    end
end
-- Diario Pokédex locale: righe append-only, senza modifiche alla RAM di gioco.
-- La riga inizia con un newline per isolare eventuali scritture interrotte.
do
    function battle_conditions.new_pokedex_recorder(config)
        local recorder, emitted, pending, owned, lastframe = {}, {}, nil, {}, nil
        local pending_writes = {}
        local function valid_id(mon)
            if not mon or type(mon.species) ~= 'number' or mon.species ~= math.floor(mon.species)
                or mon.species < 1 or mon.species > 1572 or mon.species == 1435 then return false end
            local name = config.species_name(mon.species)
            return type(name) == 'string' and name ~= ''
        end
        local function valid_enemy(mon)
            if not valid_id(mon) then return false end
            if mon.party_verified then return true end
            if type(mon.name) ~= 'string' then return false end
            local a, b = normalized_species_name(mon.name), normalized_species_name(config.species_name(mon.species))
            return a ~= '' and b ~= '' and (a == b or (a:len() >= 7 and (a:sub(1,b:len()) == b or b:sub(1,a:len()) == a)))
        end
        local function valid_owned(mon)
            return valid_id(mon) and type(mon.personality) == 'number' and mon.personality ~= 0
                and type(mon.level) == 'number' and mon.level >= 1 and mon.level <= 100
                and type(mon.max_hp) == 'number' and mon.max_hp >= 1 and mon.max_hp <= 999
                and type(mon.hp) == 'number' and mon.hp >= 0 and mon.hp <= mon.max_hp
        end
        local function write(kind, species, shiny)
            local key = kind .. ':' .. tostring(species) .. ':' .. (shiny and '1' or '0')
            if emitted[key] then return end
            local ok, saved = pcall(config.append, kind, species, shiny)
            if ok and saved then
                emitted[key], pending_writes[key] = true, nil
            else
                pending_writes[key] = { kind, species, shiny }
            end
        end
        local function history_shiny(source, mon)
            if config.record_shiny and type(mon.personality) == 'number' and mon.personality > 0 then
                pcall(config.record_shiny, source, mon)
            end
        end
        function recorder:observe(frame, player, enemy, in_battle, party, source)
            -- Anche una cattura inviata al PC va ritentata se il file era occupato.
            for key, entry in pairs(pending_writes) do
                local ok, saved = pcall(config.append, entry[1], entry[2], entry[3])
                if ok and saved then emitted[key], pending_writes[key] = true, nil end
            end
            local live = type(frame) == 'number' and lastframe and frame > lastframe and frame - lastframe <= 60
            if not live then pending, owned = nil, {} end
            lastframe = frame
            if in_battle and valid_enemy(enemy) then
                local key = tostring(enemy.species) .. ':' .. normalized_species_name(enemy.name)
                    .. ':' .. tostring(enemy.personality or 0) .. ':' .. tostring(enemy.level or 0)
                if not pending or pending.key ~= key then
                    pending = {key=key, species=enemy.species, personality=enemy.personality, count=0, shiny=0}
                end
                pending.count = pending.count + 1
                if enemy.shiny_verified and enemy.shiny == 1 then pending.shiny = pending.shiny + 1 else pending.shiny = 0 end
                if pending.count >= 2 then write('seen', enemy.species, false) end
                if pending.shiny >= 2 then
                    write('seen', enemy.species, true)
                    history_shiny('enemy', enemy)
                end
            else pending = nil end
            -- L'array alto è considerato nostro solo se contiene la copia
            -- Party con checksum valido del Pokémon attivo. Include anche i
            -- Pokémon ricevuti e quelli catturati in un altro slot.
            local anchor = false
            if source ~= 'cached_player' and player and type(player.personality) == 'number' and player.personality ~= 0 then
                for _, mon in ipairs(party or {}) do
                    if valid_owned(mon) and mon.personality == player.personality and mon.species == player.species then anchor = true; break end
                end
            end
            local next_owned = {}
            if anchor then
                for _, mon in ipairs(party or {}) do
                    if valid_owned(mon) then
                        local key = tostring(mon.species) .. ':' .. tostring(mon.personality)
                        local prior = owned[key] or {count=0, shiny=0}
                        local current = {count=prior.count + 1, shiny=0}
                        if mon.shiny_verified and mon.shiny == 1 then current.shiny = prior.shiny + 1 end
                        next_owned[key] = current
                        if current.count >= 2 then write('caught', mon.species, false) end
                        if current.shiny >= 2 then
                            write('caught', mon.species, true)
                            history_shiny('player', mon)
                        end
                    end
                end
            end
            owned = next_owned
        end
        function recorder:battle_start()
            -- Una cattura successiva non può riferirsi all'incontro precedente.
            pending = nil
        end
        function recorder:battle_end(frame, captured, enemy_party)
            -- L'esito di cattura non basta da solo: la PartyPokemon avversaria
            -- con checksum valido deve coincidere con quella vista di recente.
            if captured and pending and pending.count >= 2 and type(pending.personality) == 'number'
                and pending.personality ~= 0 and type(frame) == 'number' and lastframe
                and frame >= lastframe and frame - lastframe <= 60 then
                for _, mon in ipairs(enemy_party or {}) do
                    if mon.party_verified and valid_owned(mon) and mon.species == pending.species and mon.personality == pending.personality then
                        write('caught', mon.species, false)
                        if pending.shiny >= 2 and mon.shiny_verified and mon.shiny == 1 then write('caught', mon.species, true) end
                        break
                    end
                end
            end
            pending = nil
        end
        return recorder
    end
    local path = (os.getenv('LOCALAPPDATA') or '.') .. '\\KaizoIronmonRunDesk\\pokedex-events.jsonl'
    local recorder = battle_conditions.new_pokedex_recorder({
        species_name = function(id) return battle_conditions.starter_species_name(id) end,
        record_shiny = function(source, mon)
            -- L'ID di run deve corrispondere a entrambe le copie correnti del
            -- seed: non attribuire eventi al journal precedente dopo un reset.
            local status = battle_conditions.history:status()
            if not status.runId or not status.seed or battle_conditions.history_wait_boot then return end
            local ptr = unsigned32(u32(ROM_MAP.saveblock1_ptr))
            if ptr < 0x02000000 or ptr % 4 ~= 0 or ptr + 0x3B6C > 0x02040000 then return end
            if unsigned32(u32(ptr + 0x3B68)) ~= status.seed or poly_run_seed() ~= status.seed then return end
            local name = battle_conditions.starter_species_name(mon.species)
            local level = type(mon.level) == 'number' and mon.level >= 1 and mon.level <= 100 and mon.level or nil
            battle_conditions.history_safe(battle_conditions.history.shiny, {
                verified=true, source=source, name=name, speciesId=mon.species,
                personality=string.format('%08X', mon.personality), level=level
            })
        end,
        append = function(kind, species, shiny)
            local file = io.open(path, 'a')
            if not file then return false end
            local ok = file:write('\n{"version":1,"kind":"' .. kind .. '","speciesId":' .. tostring(species)
                .. ',"shiny":' .. (shiny and 'true' or 'false') .. '}\n')
            local closed = file:close()
            return ok and closed and true or false
        end
    })
    function battle_conditions.pokedex_tick(player, enemy, in_battle, source)
        local party = {}
        if player and source ~= 'cached_player' then
            for slot = 0, PARTY_SIZE - 1 do
                local mon = read_mon(POLY_HIGH_BUFFER + slot * MON_SIZE)
                if mon then party[#party + 1] = mon end
            end
        end
        recorder:observe(emu:currentFrame(), player, enemy, in_battle, party, source)
    end
    function battle_conditions.pokedex_battle_start()
        recorder:battle_start()
    end
    function battle_conditions.pokedex_battle_end(captured)
        local party = {}
        if captured then
            for slot = 0, PARTY_SIZE - 1 do
                local mon = read_mon(POLY_LOW_BUFFER + slot * MON_SIZE)
                if mon then party[#party + 1] = mon end
            end
        end
        recorder:battle_end(emu:currentFrame(), captured, party)
    end
end
function battle_conditions.history_tick()
    local frame=emu:currentFrame()
    local verified=battle_conditions.starter_recorder.verified()
    local seed=nil
    if verified then
        seed=verified.seed
        battle_conditions.history_wait_boot=false
    elseif not battle_conditions.history_wait_boot then
        -- Attaching mid-run is allowed only with two matching seed copies,
        -- a settled frame and an actual player. No starter is guessed.
        local ptr=unsigned32(u32(ROM_MAP.saveblock1_ptr))
        if frame>=180 and last_player and ptr>=0x02000000 and ptr%4==0 and ptr+0x3B6C<=0x02040000 then
            local value=unsigned32(u32(ptr+0x3B68))
            if value~=0 and value==poly_run_seed() then seed=value end
        end
    end
    if not seed then return end
    if not battle_conditions.history_safe(battle_conditions.history.observe,{rom_ok=true,frame=frame,seed=seed}) then return end
    if battle_conditions.history:status().starterRecorded then return end
    if not verified or not last_player or not last_player.personality or last_player.personality==0 then return end
    local ptr=unsigned32(u32(ROM_MAP.saveblock1_ptr))
    if ptr<0x02000000 or ptr%4~=0 or ptr+0x3202>0x02040000 then return end
    if unsigned32(u32(ptr+0x3B68))~=seed or u16(ptr+0x3200)~=verified.selected then return end
    local party=read_poly_capture_copy(POLY_HIGH_BUFFER)
    if not party or party.personality~=last_player.personality or party.species~=verified.species then return end
    local rom_name=battle_conditions.starter_species_name(verified.species)
    if not rom_name or normalized_species_name(party.name)~=normalized_species_name(rom_name) then return end
    -- Once recorded, the journal rejects another starter without an I/O write.
    local ok,err=battle_conditions.history:starter({verified=true,name=rom_name,speciesId=verified.species,position=verified.selected})
    if not ok and err~='no active run or already recorded' then battle_conditions.history_report('Storico non aggiornato: '..tostring(err)) end
end
local function write_snapshot()
    -- Fail closed before looking at party/battle RAM: blank incompatible data.
    if not rom_is_supported() then
        local output = io.open(OUTPUT_PATH, "w")
        if output then
            output:write("version=1\nbridge=mGBA\n")
            output:write("frame=" .. emu:currentFrame() .. "\n")
            output:write("status=read_error\nerror=ROM non riconosciuta: creala o avviala dal launcher, poi ricarica lo script.\n")
            output:write("starterpreview=\nplayer=\nenemy=\nnextmove=\nlearnlevels=\n")
            output:close()
        end
        SCRIPT_BUFFER:clear()
        SCRIPT_BUFFER:print("ROM non riconosciuta: dati live, scritture e reset bloccati.")
        return
    end
    -- Al posto dell'avversario c'è per un attimo un altro: non deve finire né nell'overlay né nel diario.
    if battle_conditions.enemy_swapped() then return end
    -- Risolvi prima la RAM: in questo modo l'overlay non può leggere un file
    -- troncato a tre righe mentre la hack aggiorna i suoi buffer.
    local ok, player, enemy, source = pcall(function()
        local resolved_player, resolved_enemy, resolved_source = resolve_live_parties()
        -- Questo merge è valido anche appena ricevuto il primo Pokémon: il
        -- pacchetto tracker viene già aggiornato nell'overworld, mentre il
        -- BattleMon non esiste ancora. Se la firma non coincide non modifica
        -- nulla e restano attivi i normali cache/fallback di battaglia.
        resolved_player = merge_tracker_lead_ability(resolved_player, not game_reports_active_battle())
        return resolved_player, resolved_enemy, resolved_source
    end)
    -- Lotta finita (flag spento, cattura, oppure squadra avversaria tutta a 0 PS
    -- mentre il gioco mostra ancora i testi finali): l'overlay toglie subito l'avversario.
    local in_battle = game_reports_active_battle()
    if ok then
        pcall(battle_conditions.run_log.tick, player, enemy, in_battle)
        pcall(battle_conditions.pokedex_tick, player, enemy, in_battle, source)
    end
    local battle_over = not in_battle or source == "poly_after_capture"
    if ok and enemy and enemy.hp == 0 and not battle_over then
        local all_fainted = true
        for slot = 0, PARTY_SIZE - 1 do
            local base = POLY_LOW_BUFFER + slot * MON_SIZE
            if unsigned32(u32(base)) ~= 0 and u16(base + 0x56) > 0 then all_fainted = false; break end
        end
        if all_fainted then enemy = nil; battle_over = true end
    end

    local output = io.open(OUTPUT_PATH, "w")
    if output == nil then return end
    output:write("version=1\n")
    output:write("bridge=mGBA\n")
    output:write("frame=" .. emu:currentFrame() .. "\n")

    -- Scrive sempre un segnale di stato. Se la hack sposta gli indirizzi
    -- RAM, l'overlay può quindi distinguere il bridge caricato dal team non trovato.
    if ok then
        -- Il level-up predictor non e' parte della lettura live. Se una
        -- specie o una tabella ROM inconsueta non puo' essere interpretata,
        -- non deve mai interrompere il bridge e lasciare vecchi dati di
        -- battaglia nell'overlay.
        local next_ok, next_value = pcall(serialize_next_level_move, player)
        local next_move_payload = ""
        if next_ok and type(next_value) == "string" then
            next_move_payload = next_value
        elseif not next_ok then
            scan_diagnostic = "Lettura live valida; previsione level-up non disponibile: "
                .. tostring(next_value):gsub("[\r\n]", " ")
        end
        local schedule_ok, schedule_value = pcall(serialize_level_up_schedule, player)
        local level_schedule_payload = ""
        if schedule_ok and type(schedule_value) == "string" then
            level_schedule_payload = schedule_value
        elseif not schedule_ok then
            scan_diagnostic = "Lettura live valida; tabella level-up non disponibile: "
                .. tostring(schedule_value):gsub("[\r\n]", " ")
        end
        output:write("status=" .. (player and (source == "scanned" and "active_scanned" or "active") or "active_no_player") .. "\n")
        output:write("diagnostic=" .. tracker_language.diagnostic(scan_diagnostic):gsub("[\r\n]", " ") .. "\n")
        local preview_ok, preview = pcall(starter_preview, player, enemy)
        local saved_preview = battle_conditions.starter_recorder.mine()
        output:write("starterpreview=" .. (saved_preview ~= "" and saved_preview or (preview_ok and preview or "")) .. "\n")
        output:write("rivalstarter=" .. battle_conditions.starter_recorder.rival() .. "\n")
        output:write("megashops=" .. (ROM_MAP.mega_shops or "") .. "\n")
        output:write("player=" .. serialize(player) .. "\n")
        output:write("enemy=" .. serialize(enemy) .. "\n")
        output:write("playeritem=" .. battle_conditions.held_item(player) .. "\n")
        output:write("enemyitem=" .. battle_conditions.held_item(enemy) .. "\n")
        local used_ok, used = pcall(battle_conditions.run_log.used_moves, enemy)
        output:write("enemyused=" .. (used_ok and used or "") .. "\n")
        output:write("battleover=" .. (battle_over and "1" or "0") .. "\n")
        -- Squadra avversaria per l'overlay: "wild", oppure "trainer:" e 1/0 per ogni Pokémon (0 = esausto).
        local party_line = ""
        if enemy and not battle_over then
            if battle_conditions.run_log.wild then
                party_line = "wild"
            else
                local slots = {}
                for slot = 0, PARTY_SIZE - 1 do
                    local base = POLY_LOW_BUFFER + slot * MON_SIZE
                    if unsigned32(u32(base)) ~= 0 and u16(base + 0x58) > 0 then slots[#slots + 1] = u16(base + 0x56) > 0 and "1" or "0" end
                end
                party_line = "trainer:" .. table.concat(slots, ",")
            end
        end
        output:write("enemyparty=" .. party_line .. "\n")
        -- Solo il segnale convalidato per questa lotta autorizza la Mega selvatico.
        output:write("wildconfirmed=" .. ((enemy and not battle_over and battle_conditions.opponent_kind_guard:is_wild(emu:currentFrame())) and "1" or "0") .. "\n")
        output:write("runover=" .. (battle_conditions.run_log.over and "1" or "0") .. "\n")
        -- 1 se c'è uno stato salvato all'inizio di questa lotta: "Riprova la lotta" è possibile.
        output:write("retry=" .. (battle_conditions.run_log.battle_state and "1" or "0") .. "\n")
        -- Borsa uova: eggmenu è l'id della richiesta dell'addetto ancora valida (vuoto se non sei lì), eggmenukind l'addetto
        -- ("egg" a destra, "fusion" a sinistra), eggnote l'ultimo avviso.
        local eggs = battle_conditions.eggs
        output:write("eggmenu=" .. (eggs and eggs.open and eggs.open.id or "") .. "\n")
        output:write("eggmenukind=" .. (eggs and eggs.open and eggs.open.menu or "") .. "\n")
        output:write("eggnote=" .. (eggs and eggs.note or ""):gsub("[\r\n]", " ") .. "\n")
        -- La presenza del campo vuoto distingue il tipo live sconosciuto da
        -- snapshot di vecchi bridge, senza indovinare i tipi dalla specie.
        local enemy_types_ok, enemy_types = pcall(battle_conditions.enemy_types, enemy, POLY_LIVE_BATTLE_ENEMY)
        output:write("enemytypes=" .. (enemy_types_ok and enemy_types or "") .. "\n")
        local player_types_ok, player_types = pcall(battle_conditions.player_types, player, POLY_LIVE_BATTLE_PLAYER)
        output:write("playertypes=" .. (player_types_ok and player_types or "") .. "\n")
        local player_stages_ok, player_stages = pcall(battle_stage_payload, player, POLY_LIVE_BATTLE_PLAYER)
        local enemy_stages_ok, enemy_stages = pcall(battle_stage_payload, enemy, POLY_LIVE_BATTLE_ENEMY)
        output:write("playerstages=" .. (player_stages_ok and player_stages or "") .. "\n")
        output:write("enemystages=" .. (enemy_stages_ok and enemy_stages or "") .. "\n")
        local weather_ok, weather = pcall(battle_conditions.weather)
        local player_status_ok, player_status = pcall(battle_conditions.status, player, POLY_LIVE_BATTLE_PLAYER)
        local enemy_status_ok, enemy_status = pcall(battle_conditions.status, enemy, POLY_LIVE_BATTLE_ENEMY)
        -- Campo assente = non verificabile; campo vuoto = nessuna condizione.
        if weather_ok and weather ~= nil then
            -- Il valore meteo mantiene il formato riconosciuto anche dagli
            -- overlay precedenti; la provvisorieta' viaggia separatamente.
            if weather:sub(-8) == ":pending" then
                output:write("weather=" .. weather:sub(1, -9) .. "\n")
                output:write("weatherpending=1\n")
            else
                output:write("weather=" .. weather .. "\n")
            end
        end
        if player_status_ok and player_status ~= nil then output:write("playerstatus=" .. player_status .. "\n") end
        if enemy_status_ok and enemy_status ~= nil then output:write("enemystatus=" .. enemy_status .. "\n") end
        output:write("nextmove=" .. next_move_payload .. "\n")
        output:write("learnlevels=" .. level_schedule_payload .. "\n")
        SCRIPT_BUFFER:clear()
        SCRIPT_BUFFER:print("Bridge " .. BRIDGE_REVISION .. " attivo\n")
        SCRIPT_BUFFER:print(scan_diagnostic .. "\n")
        SCRIPT_BUFFER:print(player and ("Tu: " .. player.name) or "Tu: nessun Pokémon")
        if tutorial_preference.note then
            SCRIPT_BUFFER:print("\n" .. tutorial_preference.note)
        end
    else
        local message = tostring(player):gsub("[\r\n]", " ")
        output:write("status=read_error\n")
        output:write("error=" .. message .. "\n")
        output:write("player=\n")
        output:write("enemy=\n")
        output:write("nextmove=\n")
        output:write("learnlevels=\n")
        SCRIPT_BUFFER:clear()
        SCRIPT_BUFFER:print("Errore bridge:\n" .. message)
    end
    output:close()
end

local function write_reset_snapshot()
    if not rom_is_supported() then write_snapshot(); return end
    local output = io.open(OUTPUT_PATH, "w")
    if output == nil then return end
    output:write("version=1\n")
    output:write("bridge=mGBA\n")
    output:write("frame=" .. emu:currentFrame() .. "\n")
    output:write("status=reset\n")
    output:write("diagnostic=" .. tracker_language.diagnostic("Run resettata: il bridge ha riavviato l'emulatore.") .. "\n")
    output:write("player=\n")
    output:write("enemy=\n")
    output:write("nextmove=\n")
    output:write("learnlevels=\n")
    output:close()
end

-- I callback frame di mGBA non devono mai terminare per un record RAM
-- transitorio o per un errore di filesystem. Pubblica un errore leggibile e
-- continua a provare dal frame seguente: in questo modo l'overlay non resta
-- bloccato sul vecchio Pokémon o su un avversario vuoto.
local function write_callback_error(message)
    local output = io.open(OUTPUT_PATH, "w")
    if output then
        output:write("version=1\n")
        output:write("bridge=mGBA\n")
        output:write("frame=" .. emu:currentFrame() .. "\n")
        output:write("status=read_error\n")
        output:write("error=" .. tostring(message):gsub("[\r\n]", " ") .. "\n")
        output:write("player=\n")
        output:write("enemy=\n")
        output:write("nextmove=\n")
        output:write("learnlevels=\n")
        output:close()
    end
    SCRIPT_BUFFER:clear()
    SCRIPT_BUFFER:print("Errore frame bridge (ritento):\n" .. tostring(message))
end

local function reset_run_state()
    discovered_player_base = nil
    player_scan_finished = false
    last_player, last_enemy, last_source = nil, nil, nil
    last_player_frame = -999999
    battle_was_active = false
    battle_end_empty_snapshots = 0
    fainted_enemy_snapshots = 0
    last_high_personality = nil
    next_name_probe_frame = 0
    next_transition_probe_frame = 0
    discovered_battle_base, discovered_battle_stride = nil, nil
    next_battle_probe_frame = 0
    automatic_reset_requested = false
    fainted_player_frames = 0
    captured_enemy_guard = nil
    battle_conditions.starter_recorder.clear()
    move_probe.player = { signature = nil, result = nil, next_frame = 0 }
    move_probe.enemy = { signature = nil, result = nil, next_frame = 0 }
    metadata_probe.player = { signature = nil, result = nil, next_frame = 0 }
    metadata_probe.enemy = { signature = nil, result = nil, next_frame = 0 }
    battle_metadata_probe.player = { signature = nil, result = nil, next_frame = 0 }
    battle_metadata_probe.enemy = { signature = nil, result = nil, next_frame = 0 }
    live_ability_cache.player = { signature = nil, ability = -1 }
    live_ability_cache.enemy = { signature = nil, ability = -1 }
    live_ability_cache.entered = {}
    enemy_nature_probe_signature = nil
    scan_diagnostic = "Nuova run: in attesa del primo Pokémon."
end

-- Il reset è gestito dall'emulatore, non dalla ROM: appena il BattleMon del
-- giocatore arriva a 0 PS, interrompiamo il frame successivo che nella hack
-- può saltare a un indirizzo invalido. emu:reset() equivale al reset manuale.
-- Policy separata, verificata sulla traccia reale del KO.
battle_conditions.ko_guard = (function()
-- Policy di sola decisione: non legge/scrive memoria e non effettua reset.
-- Il bridge fornisce ROM verificata e record vivi del giocatore / squadra.
return function()
    local state = {armed=false, fired=false, pid=nil, level=nil, maxhp=nil, lastframe=nil, zeros=0}
    function state:clear()
        self.armed=false; self.fired=false; self.pid=nil; self.level=nil
        self.maxhp=nil; self.lastframe=nil; self.zeros=0
    end
    local function integer(x) return type(x)=='number' and x==math.floor(x) end
    function state:update(sample)
        if type(sample)~='table' or sample.rom_ok~=true or sample.active~=true
           or not integer(sample.frame) or sample.frame<0 then self:clear(); return false end
        local live, party = sample.live, sample.party
        if type(live)~='table' or type(party)~='table'
           or not integer(live.personality) or live.personality<=0
           or live.personality~=party.personality
           or not integer(live.level) or live.level<1 or live.level>100
           or live.level~=party.level
           or not integer(live.max_hp) or live.max_hp<1 or live.max_hp>65535
           or live.max_hp~=party.max_hp
           or not integer(live.hp) or live.hp<0 or live.hp>live.max_hp then
            self:clear(); return false
        end
        local same = self.armed and self.pid==live.personality and self.level==live.level and self.maxhp==live.max_hp
        if live.hp>0 then
            self.armed=true; self.fired=false; self.pid=live.personality; self.level=live.level
            self.maxhp=live.max_hp; self.lastframe=sample.frame; self.zeros=0
            return false
        end
        if not same or self.fired then return false end
        if sample.frame==self.lastframe then return false end
        if self.lastframe==nil or sample.frame~=self.lastframe+1 then self:clear(); return false end
        self.lastframe=sample.frame; self.zeros=self.zeros+1
        if self.zeros<3 then return false end
        self.fired=true
        return true
    end
    return state
end

end)()()

local function reset_if_player_fainted()
    if automatic_reset_requested then return false end
    local live = POLY_LIVE_BATTLE_PLAYER
    local party = POLY_HIGH_BUFFER
    local matched = battle_conditions.ko_guard:update({
        rom_ok = rom_is_supported(), active = game_reports_active_battle(), frame = emu:currentFrame(),
        live = {personality=unsigned32(u32(live+0x4A)), level=u8(live+0x2A), max_hp=u16(live+0x2C), hp=u16(live+0x28)},
        party = {personality=unsigned32(u32(party)), level=u8(party+0x54), max_hp=u16(party+0x58), hp=u16(party+0x56)}
    })
    if not matched then return false end
    -- Niente reset automatico: l'avversario parla, poi il pannello FINE RUN dell'overlay
    -- offre di ricominciare la run o la lotta.
    pcall(battle_conditions.run_log.player_ko, last_player, last_enemy)
    SCRIPT_BUFFER:clear()
    SCRIPT_BUFFER:print("KO del giocatore: scegli nel pannello FINE RUN dell'overlay.\n")
    return false
end

-- L'overlay non controlla direttamente mGBA: scrive una richiesta locale
-- monouso, che questo bridge consuma e traduce nello stesso emu:reset()
-- associato alla scorciatoia Ctrl+R dell'emulatore.
local function reset_if_requested_from_overlay()
    local request = io.open(RESET_REQUEST_PATH, "r")
    if request == nil then return false end
    request:close()
    os.remove(RESET_REQUEST_PATH)
    SCRIPT_BUFFER:clear()
    local reason = battle_conditions.run_log.ko and 'ko' or 'new_run'
    pcall(function() battle_conditions.history:prepare_reset(reason) end)
    if not guarded_reset() then
        pcall(function() battle_conditions.history:prepare_reset(nil) end)
        return false
    end
    SCRIPT_BUFFER:print("New run richiesta dall'overlay: reset emulatore.\n")
    return true
end

-- Il buffer alto viene rimpiazzato dalla ROM con il Pokémon catturato per una
-- finestra brevissima. Osserviamo solo i cambi del suo personality value:
-- una lettura completa avviene quindi raramente, senza appesantire mGBA e
-- senza alcuna euristica che confonda una fuga con una cattura.
local function sample_high_party_transition()
    local personality = unsigned32(u32(POLY_HIGH_BUFFER))
    if personality == last_high_personality then return end
    last_high_personality = personality
    if personality == 0 then return end
    local high = read_mon(POLY_HIGH_BUFFER) or read_poly_capture_copy(POLY_HIGH_BUFFER)
    if high then
        -- Solo la sostituzione del Pokémon del giocatore con l'impronta
        -- completa dell'ultimo avversario è una cattura. Nome/livello non
        -- bastano: la guardia conserva anche personality, statistiche e
        -- l'abilità live effettivamente letta in battaglia.
        if last_enemy and same_captured_mon_identity(high, last_enemy)
            and (last_player == nil or not same_captured_mon_identity(high, last_player)) then
            captured_enemy_guard = captured_enemy_snapshot(last_enemy)
        end
        last_player = high
        last_player_frame = emu:currentFrame()
    end
end

-- Diario della run per il pannello FINE RUN: una riga JSON per evento in run-log.jsonl,
-- con il testo in italiano e i suoi pezzi in "args" (nomi come nella ROM), da cui l'overlay rifà
-- la frase nella lingua scelta. Solo letture: niente scritture nella RAM del gioco.
do
    local LOG_PATH = (os.getenv("LOCALAPPDATA") or ".") .. "\\KaizoIronmonRunDesk\\run-log.jsonl"
    local log = { last_producer = nil, wild = nil, prev = nil, battle = false, ko = nil, over = false,
        baseline = nil, battle_state = nil, was_active = false, autosave_at = 0 }
    battle_conditions.run_log = log

    local CHARS = { [0x00] = " ", [0x1B] = "é", [0xAB] = "!", [0xAC] = "?", [0xAD] = ".", [0xAE] = "-",
        [0xB3] = "'", [0xB4] = "'", [0xB8] = ",", [0xBA] = "/", [0xF0] = ":" }
    local function rom_text(address, length)
        local out = {}
        for i = 0, length - 1 do
            local c = u8(address + i)
            if c == 0xFF then break end
            if c >= 0xBB and c <= 0xD4 then out[#out + 1] = string.char(65 + c - 0xBB)
            elseif c >= 0xD5 and c <= 0xEE then out[#out + 1] = string.char(97 + c - 0xD5)
            elseif c >= 0xA1 and c <= 0xAA then out[#out + 1] = string.char(48 + c - 0xA1)
            elseif CHARS[c] then out[#out + 1] = CHARS[c]
            else return nil end
        end
        local text = table.concat(out):gsub("^%s+", ""):gsub("%s+$", "")
        return text ~= "" and text or nil
    end

    local function rom_pointer(address)
        local value = unsigned32(u32(address))
        if value < 0x08000000 or value >= 0x0A000000 then return nil end
        return value
    end

    -- Luogo corrente: gMapHeader.regionMapSectionId e la tabella dei nomi (8 byte per luogo, nome a +4).
    local function place()
        if not ROM_MAP.map_header or not ROM_MAP.mapsec_names then return nil end
        local pointer = rom_pointer(ROM_MAP.mapsec_names + u8(ROM_MAP.map_header + 0x14) * 8 + 4)
        return pointer and rom_text(pointer, 24)
    end
    local function where()
        local name = place()
        return name and (" a " .. name) or ""
    end

    -- Tabella oggetti: 0x30 byte per oggetto, puntatore al nome a +0x18.
    local function rom_item_name(id)
        local pointer = ROM_MAP.item_table and id >= 1 and id <= 4000 and rom_pointer(ROM_MAP.item_table + id * 0x30 + 0x18)
        return pointer and rom_text(pointer, 24)
    end
    local function item_name(id) return rom_item_name(id) or ("oggetto #" .. id) end
    -- Per l'overlay: il nome dell'oggetto tenuto, vuoto se non ne ha uno.
    function battle_conditions.held_item(mon) return mon and rom_item_name(mon.item) or "" end

    local function json_text(value)
        return (tostring(value):gsub('[%c"\\]', function(c) return string.format("\\u%04x", c:byte()) end))
    end
    -- args: i pezzi variabili della frase, sempre stringhe ("" per quelli che mancano, così la lista non ha buchi).
    local function s(value) return value == nil and "" or tostring(value) end
    local function append(kind, text, args)
        local status = battle_conditions.history and battle_conditions.history:status()
        local run_id = status and status.runId
        if not run_id then return end
        local file = io.open(LOG_PATH, "ab")
        if not file then return end
        local list = {}
        for i, value in ipairs(args or {}) do list[i] = '"' .. json_text(value) .. '"' end
        file:write(string.format('{"version":1,"runId":"%s","ts":"%s","frame":%d,"kind":"%s","text":"%s","args":[%s]}\n',
            json_text(run_id), os.date("!%Y-%m-%dT%H:%M:%SZ"), emu:currentFrame(), kind, json_text(text), table.concat(list, ",")))
        file:close()
    end
    log.append = append
    log.where = where

    -- Coda dei comandi di Poly (8 record da 0x40 byte): il nome a +0, gli argomenti da +0x1C.
    local OUTCOMES = { [1] = "Lotta vinta", [4] = "Sei fuggito dalla lotta", [6] = "Il Pokémon selvatico è fuggito" }
    local function command_at(record)
        local raw = emu:readRange(record, 0x1C)
        return type(raw) == "string" and raw:match("^[A-Z_]+") or nil
    end
    -- CMD_BATTLE_START: il primo argomento è 1 per un Pokémon selvatico, 0 per un allenatore.
    local function is_wild(record) return unsigned32(u32(record + 0x1C)) == 1 end
    function log.frame()
        -- Uova solo per comandi arrivati a frame consecutivi: dopo il caricamento di uno stato la coda contiene
        -- comandi vecchi, che non devono dare un uovo né aprire la borsa.
        local now = emu:currentFrame()
        local live = log.seen_frame ~= nil and now == log.seen_frame + 1
        local kind_live = battle_conditions.opponent_kind_guard:tick(now, game_reports_active_battle())
        log.seen_frame = now
        local vars = poly_command_vars()
        local kind_queue_live = battle_conditions.opponent_kind_guard:queue(now, vars ~= nil)
        if not vars then return end
        local producer = u8(vars.producer) % 8
        if log.last_producer == nil then
            log.last_producer = producer
            -- Script caricato a lotta iniziata: vale l'ultimo inizio lotta ancora nella coda.
            for back = 1, 8 do
                local record = vars.queue + ((producer - back) % 8) * 0x40
                if command_at(record) == "CMD_BATTLE_START" then log.wild = is_wild(record); break end
            end
            return
        end
        while log.last_producer ~= producer do
            local record = vars.queue + log.last_producer * 0x40
            local command = command_at(record)
            battle_conditions.opponent_kind_guard:command(command, command == "CMD_BATTLE_START" and is_wild(record), kind_live and kind_queue_live)
            if command == "CMD_BATTLE_START" then
                pcall(battle_conditions.pokedex_battle_start)
                log.wild = is_wild(record)
            elseif command == "CMD_ITEM_GET" then
                local id, count = unsigned32(u32(record + 0x1C)), unsigned32(u32(record + 0x20))
                append("item", "Oggetto trovato: " .. item_name(id) .. (count > 1 and (" x" .. count) or "") .. where(), { item_name(id), s(count), s(place()) })
            elseif command == "CMD_BATTLE_END" then
                local outcome = unsigned32(u32(record + 0x1C))
                -- Solo un comando nuovo può confermare una cattura nel Dex.
                pcall(battle_conditions.pokedex_battle_end, outcome == 7 and live)
                local last = log.last_enemy or {}
                if outcome == 7 then append("capture", "Catturato " .. (log.last_enemy_text or "il Pokémon avversario") .. where(), { s(last.name), s(last.level), s(place()) })
                elseif OUTCOMES[outcome] then append("battle_end", OUTCOMES[outcome], { s(outcome) }) end
                if outcome == 1 and live and battle_conditions.eggs then battle_conditions.eggs.on_win() end
            elseif command == "CMD_OPEN_MENU_EGG" and live and battle_conditions.eggs then
                battle_conditions.eggs.on_open("egg")
            elseif command == "CMD_OPEN_MENU_FUSION" and live and battle_conditions.eggs then
                battle_conditions.eggs.on_open("fusion")
            end
            log.last_producer = (log.last_producer + 1) % 8
        end
    end

    -- Auto-save: riaperta, la ROM comincia sempre una run nuova, quindi quella in corso si salva in un file a parte
    -- accanto alla ROM (mai negli slot di mGBA) e il launcher la riprende. Si spegne dal tracker.
    log.autosave_dir = (os.getenv("LOCALAPPDATA") or ".") .. "\\KaizoIronmonRunDesk\\"
    log.autosave_path = log.autosave_dir .. (ROM_MAP.rom_label or "rom"):gsub("^startab%-(%d%d%d%d)(%d%d)(%d%d)$", "KaizoOfflineITA-%1-%2-%3") .. "-autosave.ss0"
    -- La 0.10 non apre gli stati della 0.11 (la sola con «storage»): vanno in un file loro, così chi torna alla 0.10 ritrova quello di prima.
    log.autosave_old = storage and log.autosave_path
    if storage then log.autosave_path = log.autosave_path:gsub("%.ss0$", "-0.11.ss0") end
    function log.autosave(state)
        log.autosave_at = os.time() + 10
        local switch = io.open(log.autosave_dir .. "auto-save.txt", "r")
        local off = switch and (switch:read("*l") or ""):match("^%s*off")
        if switch then switch:close() end
        -- Senza un Pokémon la run non è ancora cominciata: lo stato della run di prima resta finché non ce n'è uno nuovo.
        if off or log.ko or not last_player then return end
        state = state or emu:saveStateBuffer()
        local file = state and io.open(log.autosave_path .. ".tmp", "wb")
        if not file then return end
        local written = file:write(state)
        if file:close() and written then
            os.remove(log.autosave_path)
            os.rename(log.autosave_path .. ".tmp", log.autosave_path)
        end
    end

    -- Stato salvato all'inizio di ogni lotta, per "Riprova la lotta" e per l'auto-save; fuori dalle lotte ogni 10 secondi.
    function log.battle_watch(active)
        local started = active and not log.was_active
        log.was_active = active
        if started then
            local ok, state = pcall(function() return emu:saveStateBuffer() end)
            log.battle_state = ok and state or nil
            log.autosave(log.battle_state)
        -- gMain.intrCheck: il gioco azzera il bit 0 quando aspetta il prossimo frame. Se resta acceso è bloccato, e quello stato
        -- non deve prendere il posto dell'ultimo buono.
        elseif not active and os.time() >= log.autosave_at and u8(ROM_MAP.gmain + 0x1C) % 2 == 0 then
            log.autosave()
        end
    end

    local function screen_light()
        local total = 0
        for i = 0, 255, 8 do
            local c = emu:read16(0x05000000 + i * 2)
            total = total + c % 32 + math.floor(c / 32) % 32 + math.floor(c / 1024) % 32
        end
        return total
    end
    -- Dopo il KO: l'avversario parla, poi la ROM scurisce lo schermo e, sul nero, scrive i soldi
    -- persi; offline lì va in crash (indirizzo non valido). Appena lo schermo inizia a scurirsi
    -- (o la lotta si chiude) il gioco resta fermo su quel frame finché l'overlay non sceglie.
    function log.ko_watch()
        if not log.ko or log.over then return end
        local light = screen_light()
        if emu:currentFrame() - log.ko < 30 then
            log.baseline = math.max(log.baseline or 0, light)
            return
        end
        if not game_reports_active_battle() or (log.baseline and log.baseline > 0 and light * 10 < log.baseline * 9) then
            log.over = true
            local ok, state = pcall(function() return emu:saveStateBuffer() end)
            log.frozen = ok and state or nil
            append("over", "Fine della run", {})
        end
    end
    function log.player_ko(player, enemy)
        log.ko, log.over, log.baseline = emu:currentFrame(), false, nil
        os.remove(log.autosave_path)
        if log.autosave_old then os.remove(log.autosave_old) end
        append("ko", (player and (player.name .. " Lv " .. player.level) or "Il tuo Pokémon") .. " è esausto"
            .. (enemy and (" contro " .. enemy.name .. " Lv " .. enemy.level) or "") .. where(),
            { s(player and player.name), s(player and player.level), s(enemy and enemy.name), s(enemy and enemy.level), s(place()) })
    end
    -- Gioco fermo: a ogni frame torna allo stato della fine della run, senza audio
    -- (altrimenti ripeterebbe lo stesso pezzetto di suono).
    function log.hold()
        if not log.frozen then return false end
        if not pcall(function() emu:loadStateBuffer(log.frozen) end) then
            log.frozen = nil
            return false
        end
        pcall(function() emu:write8(0x04000084, 0) end)
        return true
    end
    function log.clear_run()
        battle_conditions.opponent_kind_guard:reset()
        log.frozen = nil
        log.ko, log.over, log.baseline, log.prev, log.battle = nil, false, nil, nil, false
        log.last_producer, log.was_active, log.battle_state = nil, false, nil
    end
    local RETRY_PATH = (os.getenv("LOCALAPPDATA") or ".") .. "\\KaizoIronmonRunDesk\\retry-request.txt"
    function log.retry_if_requested()
        local request = io.open(RETRY_PATH, "r")
        if request == nil then return false end
        request:close()
        os.remove(RETRY_PATH)
        SCRIPT_BUFFER:clear()
        if log.retry() then
            battle_conditions.ko_guard:clear()
            SCRIPT_BUFFER:print("Lotta ripresa dall'inizio, richiesta dall'overlay.\n")
            return true
        end
        SCRIPT_BUFFER:print("Nessuno stato salvato di questa lotta: non posso riprenderla.\n")
        return false
    end
    function log.retry()
        if not log.battle_state then return false end
        local ok = pcall(function() emu:loadStateBuffer(log.battle_state) end)
        if not ok then return false end
        battle_conditions.opponent_kind_guard:reset()
        log.frozen = nil
        log.ko, log.over, log.baseline, log.prev, log.battle = nil, false, nil, nil, false
        log.last_producer, log.was_active = nil, true
        log.autosave(log.battle_state)
        append("retry", "Lotta ripresa dall'inizio", {})
        return true
    end

    local function moves_of(mon)
        local result = {}
        for entry in (mon.moves or ""):gmatch("[^;]+") do
            local id, pp, max, name = entry:match("^(%d+):(%d*):(%d*):([^:]*):")
            id = tonumber(id)
            if id and id > 0 then result[id] = { name = name ~= "" and name or ("#" .. id), pp = tonumber(pp), max = tonumber(max) } end
        end
        return result
    end
    local function pp_text(mon)
        local parts = {}
        for entry in (mon.moves or ""):gmatch("[^;]+") do
            local id, pp, max, name = entry:match("^(%d+):(%d*):(%d*):([^:]*):")
            if tonumber(id) and tonumber(id) > 0 then parts[#parts + 1] = (name ~= "" and name or ("#" .. id)) .. " " .. pp .. "/" .. max end
        end
        return table.concat(parts, ", ")
    end
    local function mon_text(mon) return mon.name .. " Lv " .. mon.level end
    function log.enemy_key(mon) return table.concat({ mon.name, mon.level, mon.max_hp, tostring(mon.personality or 0) }, "|") end
    -- Le mosse che questo avversario ha già usato, per l'overlay che nasconde le altre: "ID,ID".
    -- shortcut: una mossa scelta da Sonnolalia non spende PP e resta nascosta; se serve, leggere dal gioco l'ultima mossa usata.
    function log.used_moves(enemy)
        local ids = {}
        for id in pairs(enemy and log.prev and log.prev.used[log.enemy_key(enemy)] or {}) do ids[#ids + 1] = id end
        table.sort(ids)
        return table.concat(ids, ",")
    end
    -- PP per l'overlay: "NOME|pp|max;NOME|pp|max".
    local function pp_args(mon)
        local parts = {}
        for entry in (mon.moves or ""):gmatch("[^;]+") do
            local id, pp, max, name = entry:match("^(%d+):(%d*):(%d*):([^:]*):")
            if tonumber(id) and tonumber(id) > 0 then parts[#parts + 1] = (name ~= "" and name or ("#" .. id)) .. "|" .. pp .. "|" .. max end
        end
        return table.concat(parts, ";")
    end

    -- Ogni snapshot (15 frame): confronta con il precedente e scrive solo i cambiamenti.
    function log.tick(player, enemy, in_battle)
        -- Quando una lotta comincia, per circa mezzo secondo in RAM ci sono ancora l'avversario e i PP di quella prima: il primo
        -- secondo, che è l'animazione d'ingresso, non si guarda. Un frame più basso di prima è uno stato ricaricato.
        local frame = emu:currentFrame()
        if not in_battle then log.battle_from = nil
        elseif not log.battle_from or frame < log.battle_from then log.battle_from = frame end
        if log.battle_from and frame - log.battle_from < 60 then return end
        local prev = log.prev or { known = {}, used = {} }
        log.prev = prev
        if enemy and in_battle then
            local key = log.enemy_key(enemy)
            local used = prev.used[key] or {}
            prev.used[key] = used
            if key ~= prev.enemy_key then
                if not log.battle then
                    local who = log.wild == true and "Pokémon selvatico " or log.wild == false and "Lotta con un allenatore: " or "Lotta contro "
                    append("battle", who .. mon_text(enemy) .. where(),
                        { log.wild == true and "1" or log.wild == false and "0" or "", s(enemy.name), s(enemy.level), s(place()) })
                else
                    append("enemy", "L'avversario manda in campo " .. mon_text(enemy), { s(enemy.name), s(enemy.level) })
                end
                prev.enemy_key, prev.enemy_moves, prev.enemy_fainted = key, moves_of(enemy), false
                -- Bridge riaperto a lotta iniziata: le mosse con dei PP già spesi le ha usate prima.
                for id, move in pairs(prev.enemy_moves) do if move.pp and move.max and move.pp < move.max then used[id] = true end end
            else
                local now = moves_of(enemy)
                for id, move in pairs(now) do
                    local before = prev.enemy_moves[id]
                    if before and move.pp and before.pp and move.pp < before.pp then
                        used[id] = true
                        append("enemy_move", enemy.name .. " usa " .. move.name .. (player and (" contro " .. player.name) or ""),
                            { s(enemy.name), s(move.name), s(player and player.name) })
                    end
                end
                prev.enemy_moves = now
            end
            log.battle = true
            log.last_enemy_text = mon_text(enemy)
            log.last_enemy = { name = enemy.name, level = enemy.level }
            if enemy.hp == 0 and not prev.enemy_fainted then
                prev.enemy_fainted = true
                append("defeat", "Sconfitto " .. mon_text(enemy) .. where() .. (player and (". " .. player.name
                    .. ": PS " .. player.hp .. "/" .. player.max_hp .. ", PP " .. pp_text(player)) or ""),
                    { s(enemy.name), s(enemy.level), s(place()), s(player and player.name), s(player and player.hp),
                      s(player and player.max_hp), s(player and pp_args(player)) })
            end
        elseif not in_battle then
            log.battle, prev.enemy_key = false, nil
        end
        if player then
            local pid = player.personality or 0
            prev.known[pid] = prev.known[pid] or {}
            local known = prev.known[pid]
            local now = moves_of(player)
            if prev.pid and prev.pid ~= pid then
                append("mon", "In campo il tuo " .. mon_text(player), { s(player.name), s(player.level) })
            elseif prev.pid == pid then
                if prev.name ~= player.name then append("evolve", prev.name .. " si evolve in " .. player.name, { s(prev.name), s(player.name) }) end
                if player.level > prev.level then append("level", player.name .. " sale al livello " .. player.level, { s(player.name), s(player.level) }) end
                for id, move in pairs(now) do
                    local before = prev.moves and prev.moves[id]
                    if not known[id] and next(known) ~= nil then
                        local old
                        for old_id, old_move in pairs(prev.moves or {}) do if not now[old_id] then old = old_move.name end end
                        append("learn", player.name .. " impara " .. move.name .. (old and (" al posto di " .. old) or ""), { s(player.name), s(move.name), s(old) })
                    elseif in_battle and before and move.pp and before.pp and move.pp < before.pp then
                        append("move", player.name .. " usa " .. move.name .. (enemy and (" contro " .. enemy.name) or "")
                            .. " (PP " .. move.pp .. "/" .. (move.max or "?") .. ")", { s(player.name), s(move.name), s(enemy and enemy.name), s(move.pp), move.max and s(move.max) or "?" })
                    end
                end
            end
            for id in pairs(now) do known[id] = true end
            prev.pid, prev.name, prev.level, prev.moves = pid, player.name, player.level, now
        end
    end
end

-- Uova come sul sito, ma in locale (catalogo della Season 4 letto sul sito il 17/12/2026). Dopo ogni lotta vinta c'è il
-- 10% di trovare un uovo: una volta su dieci è un uovo extra (sul sito arrivano dalle missioni, che offline non ci sono),
-- altrimenti uno a caso, tutti con la stessa probabilità, fra le uova normali e speciali. Le fusioni non escono: come sul
-- sito si fanno nella macchina dell'addetto a sinistra con due uova normali di tipi che si fondono, che si consumano.
-- La borsa ha i tre scomparti del sito (16 normali, 6 speciali, 6 extra) e resta fra una run e l'altra:
-- egg-bag.txt, scritto solo da qui. Nel Centro Pokémon di Smeraldopoli l'addetto a destra manda CMD_OPEN_MENU_EGG (uova
-- normali, speciali ed extra) e quello a sinistra CMD_OPEN_MENU_FUSION (fusioni), solo se in questa run non hai ancora
-- schiuso. L'overlay apre la borsa e, scelte le uova, rispondiamo come il sito con "CMD_HATCH_EGG;<tipo>$" o
-- "CMD_HATCH_FUSION;<tipo>|<tipo>$" nella sua casella. La schiusa è riuscita quando il gioco segna l'uovo della run come
-- usato (VAR_4041 per le uova, VAR_4092 per le fusioni): Trick e Draft fanno scegliere nel gioco prima del Pokémon.
;(function()
    local DIR = (os.getenv("LOCALAPPDATA") or ".") .. "\\KaizoIronmonRunDesk\\"
    local BAG_PATH, REQUEST_PATH = DIR .. "egg-bag.txt", DIR .. "egg-request.txt"
    local DROP_PERCENT, EXTRA_PERCENT, MAGIC = 10, 10, 0xCD1234AB
    local SLOTS = { normal = 16, special = 6, extra = 6 }
    local BOX_NAMES = { normal = { "normali", "normal" }, special = { "speciali", "special" }, extra = { "extra", "extra" } }
    -- VarGet della ROM (uguale nelle tre settimane): salvataggio + (var − 0x272F) × 2.
    local VAR_EGG, VAR_FUSION = 0x3224, 0x32C6
    -- Il tipo dell'uovo normale è il tipo dei suoi Pokémon, nell'ordine della ROM (il 10 è il tipo ???, senza uovo).
    -- Sul sito l'uovo Folletto (19) non c'è più: non esce, ma quello già nella borsa si schiude.
    local NAMES = { [1] = "Normale", [2] = "Lotta", [3] = "Volante", [4] = "Veleno", [5] = "Terra", [6] = "Roccia",
        [7] = "Coleottero", [8] = "Spettro", [9] = "Acciaio", [11] = "Fuoco", [12] = "Acqua", [13] = "Erba",
        [14] = "Elettro", [15] = "Psico", [16] = "Ghiaccio", [17] = "Drago", [18] = "Buio", [19] = "Folletto" }
    local NAMES_EN = { [1] = "Normal", [2] = "Fighting", [3] = "Flying", [4] = "Poison", [5] = "Ground", [6] = "Rock",
        [7] = "Bug", [8] = "Ghost", [9] = "Steel", [11] = "Fire", [12] = "Water", [13] = "Grass",
        [14] = "Electric", [15] = "Psychic", [16] = "Ice", [17] = "Dragon", [18] = "Dark", [19] = "Fairy" }
    -- L'uovo Wonka (43) c'è dalla settimana del 15/12 (ROM_MAP.wonka_egg): nelle altre non esce e non si schiude.
    local SPECIAL = { [20] = "Ban", [21] = "Easy", [22] = "Tera", [23] = "Trick", [24] = "Zeta", [25] = "Sole",
        [26] = "Sketch", [27] = "Birthday", [28] = "Medagliere", [29] = "Future", [30] = "Mega", [31] = "Reroll",
        [38] = "Diglett", [39] = "Draft", [43] = "Wonka" }
    local EXTRA = { [32] = "Rotom", [33] = "Weather", [34] = "Archeo", [35] = "One", [36] = "Pil", [37] = "God", [40] = "Matrix" }
    -- Le fusioni del sito, con i tipi nell'ordine del nome ("Veleno Erba" = 4|13).
    -- shortcut: senza Lotta Volante (2|3), che il sito elenca ma la tabella delle fusioni della patch del 15/12 non ha:
    -- se una patch nuova la aggiunge, va rimessa qui.
    local FUSIONS = { {4,13},{3,11},{3,7},{4,7},{1,3},{4,5},{4,3},{13,7},{12,2},{12,4},{6,5},{12,15},{9,14},{12,16},
        {4,8},{15,13},{15,16},{12,3},{12,6},{6,3},{16,3},{3,14},{12,14},{15,3},{13,3},{12,5},{3,18},{15,1},{9,7},{5,3},
        {9,5},{6,7},{2,7},{16,18},{6,11},{16,5},{9,3},{11,18},{11,2},{12,13},{13,18},{12,7},{13,2},{5,7},{8,7},{8,18},
        {9,6},{15,2},{12,18},{5,11},{6,15},{15,5},{6,13},{9,15},{5,13},{12,9},{12,1},{8,3},{4,18},{9,2},{4,2},{16,13},
        {16,8},{8,14},{5,18},{2,18},{12,8},{14,7},{9,13},{8,11},{5,14},{5,8},{9,18},{11,7},{1,13},{17,5},{17,3},{17,12} }
    -- DROPS: le uova che escono in run; EXTRAS: le uova extra; ORDER: l'ordine delle righe nella borsa.
    local DROPS, EXTRAS, ORDER = {}, {}, {}
    for t = 1, 19 do if NAMES[t] then ORDER[#ORDER + 1] = tostring(t); if t ~= 19 then DROPS[#DROPS + 1] = tostring(t) end end end
    -- Le fusioni non escono più, ma quelle trovate prima della macchina restano nella borsa e si schiudono ancora.
    for _, f in ipairs(FUSIONS) do ORDER[#ORDER + 1] = f[1] .. "-" .. f[2] end
    for t = 20, 43 do
        if SPECIAL[t] then ORDER[#ORDER + 1] = tostring(t); if t ~= 43 or ROM_MAP.wonka_egg then DROPS[#DROPS + 1] = tostring(t) end end
        if EXTRA[t] then ORDER[#ORDER + 1] = tostring(t); EXTRAS[#EXTRAS + 1] = tostring(t) end
    end
    local eggs = { bag = {}, open = nil, pending = nil, note = "" }
    battle_conditions.eggs = eggs
    math.randomseed(os.time())

    local function T(it, en) return tracker_language.english() and en or it end
    -- Di un uovo nella borsa: scomparto, addetto che lo schiude, nome e comando per il gioco (nil se la chiave non vale).
    local function info(key)
        local a, b = key:match("^(%d+)%-(%d+)$")
        a, b = tonumber(a), tonumber(b)
        if a and NAMES[a] and NAMES[b] and a ~= b then
            return { box = "normal", menu = "fusion", it = NAMES[a] .. " " .. NAMES[b], en = NAMES_EN[a] .. " " .. NAMES_EN[b],
                command = "CMD_HATCH_FUSION;" .. a .. "|" .. b .. "$" }
        end
        local t = tonumber(key:match("^(%d+)$"))
        local name = t and (SPECIAL[t] or EXTRA[t])
        if name then return { box = SPECIAL[t] and "special" or "extra", menu = "egg", it = name, en = name, command = "CMD_HATCH_EGG;" .. t .. "$" } end
        if t and NAMES[t] then return { box = "normal", menu = "egg", it = NAMES[t], en = NAMES_EN[t], command = "CMD_HATCH_EGG;" .. t .. "$" } end
    end
    local function egg_name(key)
        local egg = info(key)
        return T("Uovo " .. egg.it, egg.en .. " Egg")
    end
    local function count(box)
        local total = 0
        for key, n in pairs(eggs.bag) do if info(key).box == box then total = total + n end end
        return total
    end
    -- La fusione di due uova singole, nell'ordine del sito ("4-13" anche per 13 e 4); nil se i due tipi non si fondono.
    local function fusion_of(a, b)
        for _, f in ipairs(FUSIONS) do
            if (f[1] == a and f[2] == b) or (f[1] == b and f[2] == a) then return f[1] .. "-" .. f[2] end
        end
    end
    -- Le uova che la schiusa consuma: l'uovo scelto o, nella macchina delle fusioni, le due uova singole.
    local function still_in_bag(parts)
        if #parts == 2 then
            return T("l'" .. egg_name(parts[1]) .. " e l'" .. egg_name(parts[2]) .. " sono ancora nella borsa.",
                "the " .. egg_name(parts[1]) .. " and the " .. egg_name(parts[2]) .. " are still in the bag.")
        end
        return T("l'" .. egg_name(parts[1]) .. " è ancora nella borsa.", "the " .. egg_name(parts[1]) .. " is still in the bag.")
    end
    -- Un .tmp rimasto senza il file vero: il salvataggio si è interrotto fra la cancellazione e il rinomina.
    -- La versione 1 aveva solo le uova normali, con le stesse righe "<tipo>=<quante>".
    local function load_bag()
        local file = io.open(BAG_PATH, "r") or io.open(BAG_PATH .. ".tmp", "r")
        if not file then return end
        for line in file:lines() do
            local key, n = line:match("^([%d%-]+)=(%d+)$")
            n = tonumber(n)
            if key and info(key) and n > 0 then eggs.bag[key] = n end
        end
        file:close()
    end
    local function save_bag()
        local lines = { "version=2" }
        for _, key in ipairs(ORDER) do
            if (eggs.bag[key] or 0) > 0 then lines[#lines + 1] = key .. "=" .. eggs.bag[key] end
        end
        local file = io.open(BAG_PATH .. ".tmp", "w")
        if not file then return end
        file:write(table.concat(lines, "\n") .. "\n")
        file:close()
        os.remove(BAG_PATH)
        os.rename(BAG_PATH .. ".tmp", BAG_PATH)
    end
    load_bag()
    -- Una chiave che non è in ORDER (una fusione scritta al contrario a mano) non andrebbe più salvata: la rimettiamo in fila.
    for key in pairs(eggs.bag) do
        local known = false
        for _, k in ipairs(ORDER) do if k == key then known = true end end
        if not known then ORDER[#ORDER + 1] = key end
    end

    -- La mappa in cui sei (i primi campi di gMapHeader): se cambia, sei uscito dal Centro Pokémon.
    local function place()
        return ROM_MAP.map_header and emu:readRange(ROM_MAP.map_header, 0x10)
    end
    local function still_there()
        local open = eggs.open
        return open ~= nil and not game_reports_active_battle() and place() == open.place
            and unsigned32(u32(POLY_HIGH_BUFFER)) == open.lead
    end
    local function var(offset) return u16(unsigned32(u32(ROM_MAP.saveblock1_ptr)) + offset) end

    -- Articolo inglese: solo i nomi in A, E e I vogliono "an" ("One Egg" si legge con la W).
    local function a_an(name) return (name:find("^[AEI]") and "an " or "a ") .. name end
    function eggs.on_win()
        if math.random(100) > DROP_PERCENT then return end
        local key = math.random(100) <= EXTRA_PERCENT and EXTRAS[math.random(#EXTRAS)] or DROPS[math.random(#DROPS)]
        local box = info(key).box
        if count(box) >= SLOTS[box] then
            eggs.note = T("Hai trovato un " .. egg_name(key) .. ", ma le uova " .. BOX_NAMES[box][1] .. " sono già " .. SLOTS[box] .. ": l'hai lasciato lì.",
                "You found " .. a_an(egg_name(key)) .. ", but you already have " .. SLOTS[box] .. " " .. BOX_NAMES[box][2] .. " eggs: you left it there.")
            battle_conditions.run_log.append("egg", eggs.note, { "full", key, tostring(SLOTS[box]) })
        else
            eggs.bag[key] = (eggs.bag[key] or 0) + 1
            save_bag()
            eggs.note = T("Hai trovato un " .. egg_name(key) .. "!", "You found " .. a_an(egg_name(key)) .. "!")
            battle_conditions.run_log.append("egg", eggs.note, { "found", key })
        end
    end

    -- menu: "egg" per l'addetto a destra, "fusion" per quello a sinistra.
    function eggs.on_open(menu)
        if not ROM_MAP.egg_mailbox then
            eggs.note = T("Non trovo la casella della schiusa in questa ROM: avviala dal launcher aggiornato.",
                "The hatching mailbox is not in this ROM: start it from the updated launcher.")
            return
        end
        eggs.open = { id = emu:currentFrame(), place = place(), lead = unsigned32(u32(POLY_HIGH_BUFFER)), menu = menu }
    end

    -- Testo e magic prima, contatore per ultimo: il gioco legge il comando solo quando il contatore cambia.
    local function send(command)
        local box = ROM_MAP.egg_mailbox
        local ack = u8(box + 5)
        if u8(box + 4) ~= ack then return nil end
        local text = command .. "\0"
        for i = 1, #text do w8(box + 7 + i, text:byte(i)) end
        w32(box, MAGIC)
        w8(box + 4, (ack + 1) % 256)
        return (ack + 1) % 256
    end

    -- parts: le uova della borsa da consumare (di solito l'uovo stesso; nella macchina delle fusioni le due singole).
    local function hatch(key, open_id, parts)
        local egg = info(key)
        parts = parts or { key }
        local missing
        for _, part in ipairs(parts) do if (eggs.bag[part] or 0) < 1 then missing = part end end
        if eggs.pending then return end
        if not (eggs.open and eggs.open.id == open_id and still_there()) then
            eggs.note = T("Per schiudere parla con un addetto del Centro Pokémon di Smeraldopoli: a destra uova normali, speciali ed extra, a sinistra le fusioni.",
                "To hatch, talk to an attendant in the Viridian City Pokémon Center: normal, special and extra eggs on the right, fusions on the left.")
        elseif egg.menu ~= eggs.open.menu then
            eggs.note = egg.menu == "fusion"
                and T("Le fusioni si schiudono dall'addetto a sinistra.", "Fusions hatch at the attendant on the left.")
                or T("Questo uovo si schiude dall'addetto a destra.", "This egg hatches at the attendant on the right.")
        elseif missing then
            eggs.note = T("Nella borsa non c'è un " .. egg_name(missing) .. ".", "There is no " .. egg_name(missing) .. " in the bag.")
        elseif key == "43" and not ROM_MAP.wonka_egg then
            eggs.note = T("Questa settimana della Kaizo non conosce l'Uovo Wonka, che c'è dal 15/12 in poi: ", "This week of the Kaizo does not know the Wonka Egg, which exists from 15/12 on: ") .. still_in_bag(parts)
        else
            local slot = egg.menu == "fusion" and VAR_FUSION or VAR_EGG
            local ok, before = pcall(var, slot)
            local sent
            if ok then ok, sent = pcall(send, egg.command) end
            if ok and sent then
                eggs.pending = { key = key, parts = parts, counter = sent, lead = eggs.open.lead, slot = slot, before = before, waited = 0 }
                eggs.open = nil
                eggs.note = #parts == 2
                    and T("Fusione dell'" .. egg_name(parts[1]) .. " e dell'" .. egg_name(parts[2]) .. " in corso...",
                        "Fusing the " .. egg_name(parts[1]) .. " and the " .. egg_name(parts[2]) .. "...")
                    or T("Schiusa dell'" .. egg_name(key) .. " in corso...", "Hatching the " .. egg_name(key) .. "...")
            else
                local why = ok and T("il gioco ha ancora un comando da leggere.", "the game still has a command to read.") or tostring(sent or before)
                eggs.note = T("Schiusa non riuscita: ", "Hatching failed: ") .. why
            end
        end
    end

    -- Richieste dell'overlay (egg-request.txt, monouso): "hatch=<uovo>" o "fuse=<tipo>-<tipo>" (le due uova singole della
    -- macchina delle fusioni) con "open=<id del menu>", oppure "delete=<uovo>".
    -- L'uovo è il tipo ("22") o, per le fusioni, i due tipi ("4-13").
    function eggs.service()
        local file = io.open(REQUEST_PATH, "r")
        if not file then return end
        local text = file:read("*a") or ""
        file:close()
        os.remove(REQUEST_PATH)
        local delete = text:match("delete=([%d%-]+)")
        local key, open_id = text:match("hatch=([%d%-]+)"), tonumber(text:match("open=(%d+)"))
        local fuse_a, fuse_b = text:match("fuse=(%d+)%-(%d+)")
        if delete and info(delete) and (eggs.bag[delete] or 0) > 0 then
            eggs.bag[delete] = eggs.bag[delete] - 1
            save_bag()
            eggs.note = T(egg_name(delete) .. " eliminato dalla borsa.", egg_name(delete) .. " deleted from the bag.")
        elseif key and info(key) then
            hatch(key, open_id)
        elseif fuse_a then
            local a, b = tonumber(fuse_a), tonumber(fuse_b)
            local fusion = fusion_of(a, b)
            if fusion then
                hatch(fusion, open_id, { tostring(a), tostring(b) })
            elseif NAMES[a] and NAMES[b] then
                eggs.note = T("L'" .. egg_name(tostring(a)) .. " e l'" .. egg_name(tostring(b)) .. " non si fondono.",
                    "The " .. egg_name(tostring(a)) .. " and the " .. egg_name(tostring(b)) .. " do not fuse.")
            end
        end
    end

    -- A ogni frame: il menu resta aperto solo finché sei lì; la schiusa si conferma quando il gioco ha letto il comando
    -- (contatore di risposta uguale al nostro) e ha segnato l'uovo della run come usato.
    function eggs.frame()
        if eggs.open and not still_there() then eggs.open = nil end
        local pending = eggs.pending
        if not pending then return end
        local box = ROM_MAP.egg_mailbox
        pending.waited = pending.waited + 1
        if u8(box + 5) ~= pending.counter then
            if pending.waited > 600 then
                -- Non letto in 10 secondi: lo ritiriamo, così non parte più tardi in un momento qualsiasi.
                pcall(w8, box + 4, u8(box + 5))
                eggs.pending = nil
                eggs.note = T("Il gioco non ha risposto: ", "The game did not answer: ") .. still_in_bag(pending.parts)
            end
            return
        end
        pending.acked = pending.acked or pending.waited
        if pending.waited - pending.acked < 30 then return end
        eggs.pending = nil
        local ok, now = pcall(var, pending.slot)
        if ok and now ~= pending.before then
            for _, part in ipairs(pending.parts) do eggs.bag[part] = math.max(0, (eggs.bag[part] or 0) - 1) end
            save_bag()
            local lead = read_mon(POLY_HIGH_BUFFER)
            if lead and lead.personality ~= pending.lead then
                eggs.note = T("Dall'" .. egg_name(pending.key) .. " è nato " .. lead.name .. " (Lv " .. lead.level .. ")!",
                    lead.name .. " (Lv " .. lead.level .. ") hatched from the " .. egg_name(pending.key) .. "!")
                battle_conditions.run_log.append("hatch", eggs.note, { pending.key, tostring(lead.name), tostring(lead.level) })
            else
                -- Trick e Draft: il Pokémon arriva dopo la scelta nel gioco.
                eggs.note = T("Hai schiuso l'" .. egg_name(pending.key) .. ": il resto si sceglie nel gioco.",
                    "You hatched the " .. egg_name(pending.key) .. ": the rest is chosen in the game.")
                battle_conditions.run_log.append("hatch", eggs.note, { pending.key })
            end
        elseif #pending.parts == 2 then
            eggs.note = T("Il gioco non ha fuso le uova: ", "The game did not fuse the eggs: ") .. still_in_bag(pending.parts)
        else
            eggs.note = T("Il gioco non ha schiuso l'" .. egg_name(pending.key) .. ": è ancora nella borsa.",
                "The game did not hatch the " .. egg_name(pending.key) .. ": it is still in the bag.")
        end
    end
end)()

local ticks = 0
local function on_frame()
    local ok, message = pcall(function()
        if reset_if_requested_from_overlay() then return end
        if battle_conditions.run_log.retry_if_requested() then return end
        if battle_conditions.run_log.hold() then
            -- Fermo a fine run: niente altro da leggere, solo lo snapshot per l'overlay.
            ticks = ticks + 1
            if ticks % 15 == 0 then write_snapshot() end
            return
        end
        ticks = ticks + 1
        if not rom_is_supported() then
            if battle_conditions.rom_supported ~= false then
                pcall(function() battle_conditions.history:observe({rom_ok=false}) end)
                battle_conditions.ko_guard:clear()
                reset_run_state()
                battle_conditions.reset_weather()
                battle_conditions.rom_supported = false
                write_snapshot()
            elseif ticks % 15 == 0 then
                write_snapshot()
            end
            return
        end
        if battle_conditions.rom_supported == false then
            reset_run_state()
            battle_conditions.reset_weather()
        end
        battle_conditions.rom_supported = true
        battle_conditions.starter_recorder.tick()
        if ticks%15==0 then
            local history_ok,history_err=pcall(battle_conditions.history_tick)
            if not history_ok then pcall(battle_conditions.history_report,'Storico non aggiornato: '..tostring(history_err)) end
        end
        pcall(battle_conditions.run_log.frame)
        pcall(battle_conditions.eggs.frame)
        if ticks % 15 == 0 then pcall(battle_conditions.eggs.service) end
        pcall(battle_conditions.run_log.battle_watch, game_reports_active_battle())
        if reset_if_player_fainted() then return end
        pcall(battle_conditions.run_log.ko_watch)
        sample_high_party_transition()
        -- La telemetria è un buffer transitorio: controllarla solo durante
        -- lo snapshot ogni 15 frame può perdere il messaggio. Campiona ogni
        -- frame fuori lotta, anche ad abilità nota: dopo una lotta va
        -- sostituita quella copiata (Trace) con quella vera.
        if last_player and not game_reports_active_battle() then
            merge_tracker_lead_ability(last_player, true)
        end
        if ticks % 15 == 0 then write_snapshot() end
    end)
    if not ok then pcall(write_callback_error, message) end
end

-- R86 candidate: the old tutorial locations are intentionally not used.
tutorial_preference.note = "Tutorial: dettagli nel pannello Tutorial NewROM."
local initial_ok, initial_error = pcall(write_snapshot)
if not initial_ok then pcall(write_callback_error, initial_error) end
callbacks:add("frame", on_frame)
callbacks:add("reset", function()
    -- A journal error must not prevent clearing the bridge or resetting.
    -- An unrelated ROM reset must not finish the last supported run.
    local history_rom_ok=rom_is_supported()
    if history_rom_ok then pcall(function() battle_conditions.history:reset() end) end
    battle_conditions.history_wait_boot=history_rom_ok
    reset_run_state()
    battle_conditions.reset_weather()
    battle_conditions.ko_guard:clear()
    battle_conditions.run_log.clear_run()
    -- Segna il frame così il controllo del rollback non ri-arma lo stato.
    -- L'invio avviene pochi frame dopo: il boot può ancora azzerare IWRAM
    -- durante questa callback, ma prima del seed Poly la coda resta vergine.
    tutorial_preference.last_frame = emu:currentFrame()
    ticks = 0
    write_reset_snapshot()
end)

-- Isolated closure avoids the 200-local Lua main-chunk limit.
;(function(guarded_write16)
-- Tutorial nuova ROM, prototipo isolato per test.
-- Nessun reset automatico, lettura squadra, scrittura di coda o file di gioco.
-- ATTENZIONE: da verificare in mGBA prima di distribuzione.
local OPTIONS_CACHE_PATH = (os.getenv("LOCALAPPDATA") or ".") .. "\\KaizoIronmonRunDesk\\poly-tutorial-preference.txt"
local POLY_COMMAND_RECORD_SIZE = 0x40
local POLY_COMMAND_SLOT_COUNT = 8
local POLY_COMMAND_PAYLOAD_OFFSET = 0x1C
local POLY_COMMAND_VALID_OFFSET = 0x3C
local POLY_COMMAND_TUTORIAL = "CMD_TUTORIAL_PREF"
local function u8(a) return emu:read8(a) end
local function u16(a) return emu:read16(a) end
local function u32(a) return emu:read32(a) end
local function w16(a,v) return guarded_write16(a,v) end
local function unsigned32(x) return x % 4294967296 end
local tutorial_screen = console:createBuffer("Tutorial NewROM")
local last_tutorial_note = nil
local function report_tutorial(note)
    if not note or note == last_tutorial_note then return end
    last_tutorial_note = note
    tutorial_screen:clear()
    tutorial_screen:print(note .. "\n")
end
local function supported_rom()
    return rom_is_supported() and poly_command_vars() ~= nil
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
    local old = false
    for line in input:lines() do
        -- Fino alla v1.67.3 il tutorial partiva acceso, e bastava uscire dalle opzioni per salvare «1»: di allora vale solo lo spento.
        if line:match("^version=1$") then old = true end
        local parsed = line:match("^tutorial=(%d+)$")
        if parsed then
            local value = tonumber(parsed)
            if valid_tutorial_preference(value) and not (old and value == 1) then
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
    output:write("version=2\n")
    output:write("tutorial=" .. value .. "\n")
    output:close()
end

local function command_record_base(index)
    return poly_command_vars().queue + (index * POLY_COMMAND_RECORD_SIZE)
end

local function poly_command_queue_state()
    local vars = poly_command_vars()
    if not vars then return nil end
    local producer, consumer = u8(vars.producer), u8(vars.consumer)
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
            return unsigned32(u32(ROM_MAP.saveblock1_ptr)), unsigned32(u32(ROM_MAP.gmain))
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
    if not supported_rom() then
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
    local ptr = unsigned32(u32(ROM_MAP.saveblock1_ptr))
    -- Il callback reset puo arrivare prima che mGBA azzeri la RAM: un
    -- puntatore e callback ancora validi non dimostrano che il nuovo boot
    -- sia iniziato. Nella traccia verificata entrambi sono nulli durante
    -- il boot. Se non osserviamo questa fase, non scriviamo nella RAM.
    if tutorial_preference.reset_observed and ptr == 0
        and unsigned32(u32(ROM_MAP.gmain)) == 0 then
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
        and stable >= 1 and supported_rom()
        and unsigned32(u32(ROM_MAP.gmain)) == ROM_MAP.cb_startup
        and unsigned32(u32(ROM_MAP.gmain + 4)) == ROM_MAP.cb_field
    if not early_boot_ready and (elapsed < 180 or stable < 30) then return end
    if unsigned32(u32(ROM_MAP.gmain)) ~= ROM_MAP.cb_startup
        or unsigned32(u32(ROM_MAP.gmain + 4)) ~= ROM_MAP.cb_field then return end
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

-- mGBA 0.11 carica il bridge insieme alla ROM, quando la coda dei comandi non c'è ancora: si comincia al primo fotogramma in cui c'è.
-- In quel caso l'avvio del gioco l'abbiamo visto (booting) e la scelta si rimette subito, come dopo un reset.
local started = false
local function start_tutorial(booting)
    if started or not supported_rom() then return end
    started = true
    load_tutorial_preference_cache()
    if valid_tutorial_preference(tutorial_preference.value) then
        local found, value, index = pcall(latest_tutorial_command)
        if found then tutorial_preference.last_command_index, tutorial_preference.last_command_value = index, value end
        arm_tutorial_restore("avvio bridge")
        tutorial_preference.reset_observed, tutorial_preference.boot_seen = booting, booting
    else
        capture_tutorial_preference()
    end
    tutorial_preference.last_frame = emu:currentFrame()
end
pcall(start_tutorial)
callbacks:add("frame", function()
    local ok, err = pcall(function()
        if not supported_rom() then
            report_tutorial("ROM non riconosciuta: ripristino tutorial disattivato.")
            return
        end
        start_tutorial(true)
        detect_manual_reset_for_tutorial()
        capture_tutorial_preference()
        service_tutorial_variable_restore()
        report_tutorial(tutorial_preference.note or "Tutorial: nessuna preferenza salvata.")
    end)
    if not ok then report_tutorial("Errore tutorial: " .. tostring(err)) end
end)
callbacks:add("reset", function()
    local ok, err = pcall(function()
        if not supported_rom() then return end
        arm_tutorial_restore("callback mGBA")
        tutorial_preference.last_frame = emu:currentFrame()
        report_tutorial(tutorial_preference.note)
    end)
    if not ok then report_tutorial("Errore tutorial: " .. tostring(err)) end
end)

end)(w16)
