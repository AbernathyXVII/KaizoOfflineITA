-- Preview sperimentale: legge solo i campi della ROM Poly verificata.
-- Non si presenta come party e non scrive RAM. OAK viene emesso in un
-- pacchetto temporaneo: una volta verificato con i due seed e con la
-- struttura, la stessa identita' resta valida finche' tutti coincidono.
local starter_preview
do
    local verified_key, previous_frame = nil, nil
    local function clear() verified_key = nil end
    local function species_name(id)
        local addr = 0x0864E8A4 + ((id - 1) * 0x110) + 0x38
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
    starter_preview = function(player, enemy)
        local frame = emu:currentFrame()
        if previous_frame and frame < previous_frame then clear() end
        previous_frame = frame
        if player ~= nil or enemy ~= nil or game_reports_active_battle() then clear(); return "" end
        -- Le due firme controllano il codice BPRE e la tabella specie della
        -- specifica patch, incluse le copie con livelli modificati.
        if u32(0x080000AC) ~= 0x45525042 or species_name(1) ~= "BULBASAUR"
            or (species_name(847) or ""):upper() ~= "BARRASKEWDA" then clear(); return "" end
        local ptr = unsigned32(u32(0x030055EC))
        if ptr < EWRAM_BASE or ptr + 0x3B6C > EWRAM_BASE + EWRAM_SIZE then clear(); return "" end
        local seed = unsigned32(u32(ptr + 0x3B68))
        if seed == 0 or seed ~= unsigned32(u32(0x03001D4C)) then clear(); return "" end
        local species = {u16(ptr + 0x31F4), u16(ptr + 0x31F6), u16(ptr + 0x31F8)}
        local selected, rival, confirmed = u16(ptr + 0x31FC), u16(ptr + 0x31FE), u16(ptr + 0x3200)
        if selected > 2 or rival > 3 or confirmed ~= 255 then clear(); return "" end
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

