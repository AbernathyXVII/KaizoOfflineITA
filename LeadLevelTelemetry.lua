-- Traccia dei livelli realmente pubblicata per il Pokémon del giocatore.
-- Nessuna lettura/scrittura diversa dal pacchetto in memoria fornito dal bridge.
return function(read_packet, normalize)
    local state={key=nil, levels=nil}
    local function identity(mon)
        if type(mon)~='table' or type(mon.personality)~='number' or mon.personality<=0 then return nil end
        local name=normalize(mon.name)
        if not name or name=='' then return nil end
        for _,k in ipairs({'level','max_hp','atk','def','spa','spd','spe','nature'}) do
            if type(mon[k])~='number' then return nil end
        end
        return table.concat({name,mon.personality,mon.level,mon.max_hp,mon.atk,mon.def,mon.spa,mon.spd,mon.spe,mon.nature},':')
    end
    local function parsed_levels(raw)
        if type(raw)~='string' or not raw:match('^%d+[|%d]*$') then return nil end
        local all, levels, previous={}, {}, 0
        for number in raw:gmatch('%d+') do
            local value=tonumber(number)
            if not value or value<1 or value>100 or value<previous or #all>=80 then return nil end
            previous=value;all[#all+1]=tostring(value)
            if value>1 then levels[#levels+1]=value end
        end
        if #all==0 or table.concat(all,'|')~=raw then return nil end
        return table.concat(levels,':')
    end
    local function matches(packet,mon)
        local count,consistency=0,true
        for hp,atk,def,spa,spd,spe in packet:gmatch('LEAD_STATS;(%d+)|(%d+)|(%d+)|(%d+)|(%d+)|(%d+)%$') do
            count=count+1
            if tonumber(hp)~=mon.max_hp or tonumber(atk)~=mon.atk or tonumber(def)~=mon.def or tonumber(spa)~=mon.spa or tonumber(spd)~=mon.spd or tonumber(spe)~=mon.spe then consistency=false end
        end
        if count==0 or not consistency then return false end
        count=0
        for hp,maxhp in packet:gmatch('LEAD_HP;(%d+)|(%d+)%$') do
            count=count+1
            if tonumber(hp)~=mon.hp or tonumber(maxhp)~=mon.max_hp then consistency=false end
        end
        if count==0 or not consistency then return false end
        count=0
        for value in packet:gmatch('LEAD_NATURE;(%d+)|[^$]*%$') do
            count=count+1; if tonumber(value)~=mon.nature then consistency=false end
        end
        if count==0 or not consistency then return false end
        count=0
        for value in packet:gmatch('LEAD_LEVEL;(%d+)%$') do
            count=count+1; if tonumber(value)~=mon.level then consistency=false end
        end
        return count>0 and consistency
    end
    function state.clear() state.key=nil;state.levels=nil end
    function state.capture(mon)
        local key=identity(mon)
        if not key then return end
        local raw=read_packet()
        if type(raw)~='string' then return end
        local result=nil
        for packet in raw:gmatch('[^%z]+') do
            if matches(packet,mon) then
                local found,valid=false,true
                local packet_result=nil
                for data in packet:gmatch('LEAD_MOVE_LVLS;([^$]*)%$') do
                    local value=parsed_levels(data)
                    if value==nil or (packet_result~=nil and packet_result~=value) then valid=false end
                    packet_result=value;found=true
                end
                if found then
                    if not valid or (result~=nil and result~=packet_result) then return end
                    result=packet_result
                end
            end
        end
        if result~=nil then state.key=key;state.levels=result end
    end
    function state.get(mon)
        local key=identity(mon)
        if key and key==state.key then return state.levels end
        return nil
    end
    return state
end
