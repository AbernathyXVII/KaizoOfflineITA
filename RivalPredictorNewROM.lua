-- Predictor della scelta starter di Blu nella ROM StartAB 2026-12-05.
-- Non scrive memoria; verifica le routine coinvolte prima di prevedere.
return function(read32, bxor)
    local modulus, half = 4294967296, 65536
    local signatures = {
        {0x081D7528,0x482DB530},{0x081D7540,0x21034700},{0x081D7544,0xF6291C60},{0x081D7558,0x21024822},{0x081D75E4,0x0A4B0002},
        {0x081B6678,0x681B4B0E},{0x081B5D30,0x040BB510},{0x081B5DA4,0x9E3779B9},
        {0x081B4E14,0x681A4B52},{0x081B4F68,0xC2B2AE35}
    }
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
            or type(selected)~='number' or selected%1~=0 or selected<0 or selected>2 then return nil end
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
