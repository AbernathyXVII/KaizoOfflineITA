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
                    if (source=='enemy' or source=='player') and pid and species then previous.shinies[pid..':'..species]=true end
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
        local pid=record.personality:upper();local key=pid..':'..record.speciesId
        if state.shinies[key] then return true end
        local saved,why=append(line('shiny',state.active,{{'source',record.source},{'name',record.name},{'speciesId',record.speciesId},{'personality',pid},{'level',record.level}}))
        if not saved then return false,why end
        state.shinies[key]=true;return true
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
