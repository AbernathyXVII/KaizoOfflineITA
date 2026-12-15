-- Read-only identification and fail-closed write helpers for the verified
-- StartAB 2026-12-05 ROM and its level/sage customization. Not a full hash.
-- No RAM writes occur while this module is loaded or the guard is created.
-- Usage: local guard = factory(function(a) return emu:read32(a) end)
--        local ok = guard:run(function() emu:write8(address, value) end)
-- Every side effect, including a reset or queued write, must go through run.
return function(read32)
    assert(type(read32) == 'function', 'read32 required')
    local signatures = {
        {0x080000AC, 0x45525042}, -- BPRE alone is never sufficient
        {0x0862B8CC, 0x0832ABB6}, -- move table
        {0x0864E8A4, 0x2D31312D}, -- species table
        {0x0864E8A8, 0x040D4141},
        {0x081E7158, 0x03001C94}, -- queue routine literals
        {0x081E715C, 0x03002D88},
        {0x08165A18, 0x4C4AB530}, -- startup callback
        {0x081683FC, 0x7C5B4B08}, -- field callback
    }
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
