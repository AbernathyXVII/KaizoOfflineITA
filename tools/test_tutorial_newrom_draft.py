"""Exercise R84's real callbacks with the observed Poly startup timeline.

This is a mocked emulator regression test; it does not claim to reproduce
the ROM's complete instruction-level execution or mutate real game state.
"""
import ctypes
import os
from pathlib import Path

root = Path(__file__).resolve().parent.parent
source = (root / 'tutorial-newrom-draft-testonly.lua').read_text(encoding='utf-8')
source = source.replace('error(\"BOZZA NON ESEGUIBILE: indirizzo tutorial non ancora verificato dal confronto ON/OFF\")\n', '')
needle = 'local initial_ok, initial_error = pcall(write_snapshot)'
assert source.count(needle) == 1
source = source.replace(needle, 'local initial_ok, initial_error = true, nil')

prelude = r'''
frame, ram, saved, writes, registered = CASE == 2 and 1000 or 0, {}, '', {}, {}
other_writes, callback_errors = 0, {}
save_ptr = CASE == 2 and 0x02006DC8 or 0
rom_code = CASE == 4 and 0 or 0x45525042
console = {createBuffer=function() return {print=function() end, clear=function() end} end}
callbacks = {add=function(_, event, fn) registered[event]=fn end}
local function rd16(addr) return (ram[addr] or 0) + 256*(ram[addr+1] or 0) end
function wr16(addr, val) ram[addr],ram[addr+1] = val%256,math.floor(val/256)%256 end
function wr32(addr, val)
    for i=0,3 do ram[addr+i]=val%256; val=math.floor(val/256) end
end
function insert_command(index, value)
    local base = 0x03002D88 + index * 0x40
    local name = 'CMD_TUTORIAL_PREF'
    for i=1,#name do ram[base+i-1]=name:byte(i) end
    ram[base+#name]=0
    wr32(base+0x1C,value); wr32(base+0x3C,1)
end
emu = {
    currentFrame=function() return frame end,
    read8=function(_, addr) return ram[addr] or 0 end,
    read16=function(_, addr) return rd16(addr) end,
    read32=function(_, addr)
        if addr==0x030055EC then return save_ptr end
        if addr==0x080000AC then return rom_code end
        if addr==0x08165A18 then return CASE==11 and 0 or 0x4C4AB530 end
        if addr==0x081683FC then return 0x7C5B4B08 end
        if addr==0x08164238 then return 0x409D end
        local n=0; for i=0,3 do n=n+(ram[addr+i] or 0)*256^i end; return n
    end,
    write16=function(_, addr, value)
        assert(save_ptr>=0x02006000 and save_ptr<=0x02008000 and addr==save_ptr+0x32DC, 'invalid write')
        wr16(addr,value); writes[#writes+1]={frame,addr,value}
    end,
    write8=function() other_writes=other_writes+1 end,
    write32=function() other_writes=other_writes+1 end,
    readRange=function(_, addr, count)
        local b={}; for i=0,count-1 do b[#b+1]=string.char(ram[addr+i] or 0) end
        return table.concat(b)
    end,
}
if CASE==2 then
    wr32(0x03006AEC,0x08165A19); wr32(0x03006AF0,0x081683FD)
    wr16(save_ptr+0x32DC,1)
end
io.open=function(path, mode)
    if path:find('poly%-tutorial%-preference%.txt') then
        if mode=='r' and CASE~=5 then
            return {lines=function() local done=false; return function() if done then return nil end; done=true; return CASE==12 and 'tutorial=1' or 'tutorial=0' end end, close=function() end}
        end
        if mode=='w' then return {write=function(_, s) saved=saved..s end, close=function() end} end
    end
    return nil
end
'''

tests = r'''
-- Exercise the registered frame/reset callbacks, keeping unrelated tracker
-- scans/overlay/reset requests out of this isolated RAM model.
reset_if_requested_from_overlay=function() return false end
reset_if_player_fainted=function() return false end
sample_high_party_transition=function() end
write_snapshot=function() end
write_callback_error=function(message) callback_errors[#callback_errors+1]=message end
function run_tutorial_tests()
local function tick(n) frame=n; registered.frame() end
local function stage_boot()
    frame=0; registered.reset()
    tick(1)
    save_ptr=0x02006D94; wr16(save_ptr+0x32DC,0); tick(63)
    wr16(save_ptr+0x32DC,1); tick(77)
    save_ptr=0x02006DC8; wr16(save_ptr+0x32DC,1); tick(78)
end
local function ready()
    wr32(0x03006AEC,0x08165A19); wr32(0x03006AF0,0x081683FD)
end
if CASE==1 then
    stage_boot()
    assert(#writes==0, 'wrote while save block still initializing')
    ready(); tick(85)
    assert(#writes==1 and rd16(save_ptr+0x32DC)==0, 'OFF not restored when overworld became ready')
    -- Simulate game reading the option before the following frame callback.
    assert(rd16(save_ptr+0x32DC)==0, 'first-step tutorial could open')
    tick(86); tick(180)
    assert(#writes==1, 'repeated write after verified restore')
    -- A new explicit menu choice must remain ON.
    wr16(save_ptr+0x32DC,1); insert_command(0,1)
    ram[0x03001D5D],ram[0x03001D5E]=1,1
    tick(181); tick(182)
    assert(rd16(save_ptr+0x32DC)==1 and tutorial_preference.value==1, 'explicit ON was overridden')
elseif CASE==2 then
    -- The same callbacks occur inside Options. On a mid-run bridge load,
    -- don't overwrite a choice before the menu has published it.
    assert(tutorial_preference.pending_restore)
    tick(1001); tick(1002)
    assert(rd16(save_ptr+0x32DC)==1 and #writes==0, 'mid-run fast path overrode menu')
    insert_command(0,1); ram[0x03001D5D],ram[0x03001D5E]=1,1
    tick(1003); tick(1200)
    assert(rd16(save_ptr+0x32DC)==1 and tutorial_preference.value==1 and #writes==0, 'mid-run ON was lost')
elseif CASE==3 then
    stage_boot(); ready()
    -- User switches tutorial ON before restore completes; the newer command
    -- is authoritative and must cancel pending restoration.
    insert_command(0,1); ram[0x03001D5D],ram[0x03001D5E]=1,1
    tick(79); tick(85); tick(181)
    assert(#writes==0 and rd16(save_ptr+0x32DC)==1 and tutorial_preference.value==1, 'new choice lost')
elseif CASE==4 then
    stage_boot(); ready(); tick(85); tick(86)
    assert(#writes==0, 'fast path ran for unknown ROM')
    -- The preexisting fallback is deliberately retained for compatibility.
    tick(180)
    assert(#writes==0 and rd16(save_ptr+0x32DC)==1, 'unknown ROM accepted')
elseif CASE==5 then
    -- No saved preference means the bridge must not invent an OFF choice.
    stage_boot(); ready(); tick(85); tick(180)
    assert(#writes==0 and rd16(save_ptr+0x32DC)==1, 'missing cache was treated as OFF')
elseif CASE==6 then
    stage_boot(); ready(); save_ptr=0x02001000; tick(85); tick(180); tick(1801)
    assert(#writes==0 and not tutorial_preference.pending_restore, 'invalid pointer or timeout mishandled')
elseif CASE==7 then
    stage_boot(); ready(); wr16(save_ptr+0x32DC,0xBEEF); tick(85)
    assert(#writes==0, 'invalid variable state overwritten')
    wr16(save_ptr+0x32DC,1); tick(86)
    assert(#writes==1 and rd16(save_ptr+0x32DC)==0, 'valid state not restored')
elseif CASE==8 then
    -- mGBA's reset callback may run while the old game's EWRAM and callback
    -- pointers are still intact. They must never authorize an early write.
    save_ptr=0x02006D88; wr16(save_ptr+0x32DC,1); ready()
    frame=0; registered.reset()
    for n=1,3 do tick(n) end
    assert(#writes==0, 'reset with stale RAM overwrote prior SaveBlock')
    -- Actual boot phase (both signals null) then the observed initialization.
    save_ptr=0; wr32(0x03006AEC,0); wr32(0x03006AF0,0); tick(4)
    wr32(0x03006AF0,0x0813BDFD); tick(5)
    save_ptr=0x02006D94; wr16(save_ptr+0x32DC,0); tick(63)
    wr16(save_ptr+0x32DC,1); tick(77)
    save_ptr=0x02006DC8; wr16(save_ptr+0x32DC,1); tick(78)
    ready(); tick(85)
    assert(#writes==1 and writes[1][2]==0x02006DC8+0x32DC and rd16(save_ptr+0x32DC)==0,
        'verified new boot failed to restore OFF in the new SaveBlock')
elseif CASE==9 then
    -- The fallback must also reject the stale prior SaveBlock if boot is
    -- never observed, even after 180 frames; eventually the attempt times out.
    save_ptr=0x02006D88; wr16(save_ptr+0x32DC,1); ready()
    frame=0; registered.reset()
    tick(1); tick(30); tick(179); tick(180); tick(181); tick(1801)
    assert(#writes==0 and rd16(save_ptr+0x32DC)==1, 'fallback wrote prior SaveBlock before boot')
    assert(not tutorial_preference.pending_restore, 'missing boot did not time out')
elseif CASE==10 then
    -- In other resets the null boot state is visible in the reset callback
    -- itself and can be gone before the next frame callback.
    save_ptr=0; wr32(0x03006AEC,0); wr32(0x03006AF0,0)
    frame=0; registered.reset()
    save_ptr=0x02006DC8; wr16(save_ptr+0x32DC,1); ready()
    tick(1); tick(2)
    assert(#writes==1 and rd16(save_ptr+0x32DC)==0, 'boot observed in reset callback was forgotten')
elseif CASE==11 then
    -- Same retail header but a different ROM's code at the expected callback
    -- must not be enough to authorize the accelerated path.
    stage_boot(); ready(); tick(85); tick(86)
    assert(#writes==0, 'fast path ran with mismatched ROM code')
    tick(180)
    assert(#writes==0 and rd16(save_ptr+0x32DC)==1, 'unknown ROM accepted')
elseif CASE==12 then
    -- Fast startup must preserve a saved ON preference just as it preserves
    -- OFF; it must never force tutorial OFF unconditionally.
    stage_boot(); wr16(save_ptr+0x32DC,0); ready(); tick(85)
    assert(#writes==1 and rd16(save_ptr+0x32DC)==1, 'saved ON preference was not restored')
elseif CASE==13 then
    -- Some resets are detected by the frame counter rolling backwards,
    -- without an emulator reset callback. A null boot sampled on that frame
    -- must still authorize the subsequent fast path.
    tick(500)
    save_ptr=0; wr32(0x03006AEC,0); wr32(0x03006AF0,0); tick(0)
    save_ptr=0x02006DC8; wr16(save_ptr+0x32DC,1); ready(); tick(1); tick(2)
    assert(#writes==1 and rd16(save_ptr+0x32DC)==0, 'frame rollback boot was not restored')
end
assert(other_writes==0, 'unexpected byte/word write, including command queue')
assert(#callback_errors==0, 'frame callback raised an error: '..tostring(callback_errors[1]))
end
run_tutorial_tests()
'''

with os.add_dll_directory(r'C:\Program Files\VideoLAN\VLC'):
    lua = ctypes.CDLL(r'C:\Program Files\VideoLAN\VLC\plugins\lua\liblua_plugin.dll')
    lua.luaL_newstate.restype = ctypes.c_void_p
    lua.luaL_openlibs.argtypes = [ctypes.c_void_p]
    lua.luaL_loadbuffer.argtypes = [ctypes.c_void_p, ctypes.c_char_p, ctypes.c_size_t, ctypes.c_char_p]
    lua.luaL_loadbuffer.restype = ctypes.c_int
    lua.lua_pcall.argtypes = [ctypes.c_void_p, ctypes.c_int, ctypes.c_int, ctypes.c_int]
    lua.lua_pcall.restype = ctypes.c_int
    lua.lua_tolstring.argtypes = [ctypes.c_void_p, ctypes.c_int, ctypes.c_void_p]
    lua.lua_tolstring.restype = ctypes.c_char_p
    lua.lua_close.argtypes = [ctypes.c_void_p]
    for case in range(1,14):
        payload = (f'CASE={case}\n' + prelude + source + tests).encode('utf-8')
        state = lua.luaL_newstate()
        try:
            lua.luaL_openlibs(state)
            code = lua.luaL_loadbuffer(state,payload,len(payload),b'tutorial-r84')
            if code == 0: code = lua.lua_pcall(state,0,0,0)
            if code: raise RuntimeError(f'case {case}: '+lua.lua_tolstring(state,-1,None).decode('utf-8','replace'))
        finally:
            lua.lua_close(state)
print('New-ROM candidate tutorial: startup, stale RAM, early first step, mid-run, ON choice, invalids and timeout OK')
