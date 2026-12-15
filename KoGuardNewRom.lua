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
