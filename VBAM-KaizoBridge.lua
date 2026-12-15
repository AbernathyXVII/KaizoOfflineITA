-- Kaizo / Ironmon Run Desk — bridge locale per VisualBoyAdvance-M.
-- Legge solo la RAM dell'emulatore e scrive un file locale per l'overlay.
-- Nessuna ROM, salvataggio o dato viene inviato in rete.

local OUTPUT_PATH = (os.getenv("LOCALAPPDATA") or ".") .. "\\KaizoIronmonRunDesk\\vbam-live.txt"
local PARTY_SIZE = 6
local MON_SIZE = 100

-- La ROM Poly fornita conserva due blocchi party distanti 0x258. Il test
-- in battaglia conferma: gPlayerParty = 0x0202924C (Delphox del giocatore)
-- e gEnemyParty = 0x02028FF4 (Coalossal avversario).
-- Seguono gli indirizzi BPRE retail come fallback per altre hack.
local PLAYER_PARTY_BASES = { 0x0202924C, 0x02024284, 0x02024280 }
local ENEMY_PARTY_BASES = { 0x02028FF4, 0x0202402C, 0x02024028 }

local orders = {
    {0,1,2,3},{0,1,3,2},{0,2,1,3},{0,3,1,2},{0,2,3,1},{0,3,2,1},
    {1,0,2,3},{1,0,3,2},{2,0,1,3},{3,0,1,2},{2,0,3,1},{3,0,2,1},
    {1,2,0,3},{1,3,0,2},{2,1,0,3},{3,1,0,2},{2,3,0,1},{3,2,0,1},
    {1,2,3,0},{1,3,2,0},{2,1,3,0},{3,1,2,0},{2,3,1,0},{3,2,1,0}
}

local function u8(address) return memory.readbyte(address) end
local function u16(address) return memory.readword(address) end
local function u32(address) return memory.readdword(address) end

local function decoded_name(address)
    local value = {}
    for i = 0, 9 do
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
        else
            value[#value + 1] = "?"
        end
    end
    local name = table.concat(value):gsub("^%s*(.-)%s*$", "%1")
    return name ~= "" and name or "Pokémon"
end

local function substruct_position(personality, wanted)
    local order = orders[(personality % 24) + 1]
    for i = 1, 4 do
        if order[i] == wanted then return i - 1 end
    end
    return 0
end

local function decrypted_word(address, offset, key)
    return bit.bxor(u32(address + 0x20 + offset), key)
end

local function decrypted_u16(address, offset, key)
    local word_offset = math.floor(offset / 4) * 4
    local word = decrypted_word(address, word_offset, key)
    if (offset % 4) == 0 then return bit.band(word, 0xFFFF) end
    return bit.band(bit.rshift(word, 16), 0xFFFF)
end

local function read_mon(address)
    local personality = u32(address)
    local ot_id = u32(address + 4)
    if personality == 0 then return nil end
    local key = bit.bxor(personality, ot_id)
    local checksum = 0
    for offset = 0, 44, 2 do
        checksum = (checksum + decrypted_u16(address, offset, key)) % 65536
    end
    if checksum ~= u16(address + 0x1C) then return nil end

    local growth = substruct_position(personality, 0) * 12
    local attacks = substruct_position(personality, 1) * 12
    local species = decrypted_u16(address, growth, key)
    if species == 0 then return nil end

    local moves = {}
    for i = 0, 3 do
        local move = decrypted_u16(address, attacks + (i * 2), key)
        local pp_word = decrypted_word(address, attacks + 8, key)
        local pp = bit.band(bit.rshift(pp_word, i * 8), 0xFF)
        if move ~= 0 then moves[#moves + 1] = move .. ":" .. pp end
    end

    local shiny_value = bit.bxor(bit.band(ot_id, 0xFFFF), bit.rshift(ot_id, 16), bit.band(personality, 0xFFFF), bit.rshift(personality, 16))
    return {
        name = decoded_name(address + 8), species = species, level = u8(address + 0x54),
        hp = u16(address + 0x56), max_hp = u16(address + 0x58),
        atk = u16(address + 0x5A), def = u16(address + 0x5C), spe = u16(address + 0x5E),
        spa = u16(address + 0x60), spd = u16(address + 0x62), nature = personality % 25,
        shiny = shiny_value < 8 and 1 or 0, item = decrypted_u16(address, growth + 2, key),
        moves = table.concat(moves, ";")
    }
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

local function serialize(mon)
    if mon == nil then return "" end
    return table.concat({ mon.name, mon.species, mon.level, mon.hp, mon.max_hp, mon.atk, mon.def, mon.spa, mon.spd, mon.spe, mon.nature, mon.shiny, mon.item, mon.moves }, ",")
end

local frame = 0

local function frame_count()
    if emu and type(emu.framecount) == "function" then return emu.framecount() end
    return frame
end

local function write_snapshot()
    local player = first_valid_party(PLAYER_PARTY_BASES)
    local enemy = first_valid_party(ENEMY_PARTY_BASES)
    local output = io.open(OUTPUT_PATH, "w")
    if output == nil then return end
    output:write("version=1\n")
    output:write("frame=" .. frame_count() .. "\n")
    output:write("player=" .. serialize(player) .. "\n")
    output:write("enemy=" .. serialize(enemy) .. "\n")
    output:close()
end

-- Nessuna notifica iniziale: alcuni host Lua espongono API grafiche
-- incompatibili. L'avvio viene segnalato dalla creazione del file live.
while true do
    frame = frame + 1
    if frame % 15 == 0 then write_snapshot() end
    emu.frameadvance()
end
