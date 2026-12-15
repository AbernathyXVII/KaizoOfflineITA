"""Exercise the actual bridge startup/reset preference logic in Lua 5.1.

Uses synthetic RAM and an in-memory file system; no emulator state is written.
"""
import ctypes
import os
from pathlib import Path

root = Path(__file__).resolve().parent.parent
source = (root / "mGBA-KaizoBridge.lua").read_text(encoding="utf-8")
# Avoid unrelated ROM scanning and filesystem writes in the initial snapshot.
needle = "local initial_ok, initial_error = pcall(write_snapshot)"
assert source.count(needle) == 1
source = source.replace(needle, "local initial_ok, initial_error = true, nil")
prelude = r'''
frame, ram, saved, writes, cache_value, registered = 0, {}, '', 0, CACHE_VALUE, {}
save_ptr = CASE == 7 and 0 or 0x02006DF8
local queue, record_size, producer = 0x03002D8C, 0x40, 0x03001D61
function insert_command(index, value)
    local base = queue + index * record_size
    local name = 'CMD_TUTORIAL_PREF'
    for i=1,#name do ram[base+i-1]=name:byte(i) end
    ram[base+#name]=0
    ram[base+0x1C]=value
    ram[base+0x3C]=1
end
if INITIAL_COMMAND ~= nil then insert_command(0,INITIAL_COMMAND); ram[producer]=1; ram[0x03001D62]=1 end
if START_MIDRUN then frame=10000 end
console = {createBuffer=function() return {print=function() end, clear=function() end} end}
callbacks = {add=function(_, event, fn) registered[event]=fn end}
emu = {
    currentFrame=function() return frame end,
    read8=function(_, addr) return ram[addr] or 0 end,
    read16=function(_, addr) return (ram[addr] or 0) + 256*(ram[addr+1] or 0) end,
    read32=function(_, addr)
        if addr==0x030055F0 then return save_ptr end
        local n=0; for i=0,3 do n=n+(ram[addr+i] or 0)*256^i end; return n
    end,
    write16=function(_, addr, value)
        assert(addr==0x02006DF8+0x32DC)
        ram[addr],ram[addr+1]=value%256, math.floor(value/256)%256
        writes=writes+1
    end,
    readRange=function(_, addr, count)
        local b={}; for i=0,count-1 do b[#b+1]=string.char(ram[addr+i] or 0) end
        return table.concat(b)
    end
}
ram[0x02006DF8+0x32DC]=1
io.open=function(path, mode)
    if path:find('poly%-tutorial%-preference%.txt') then
        if mode=='r' then
            if cache_value==nil then return nil end
            return {lines=function() local done=false; return function() if done then return nil end; done=true; return 'tutorial='..cache_value end end, close=function() end}
        end
        if mode=='w' then return {write=function(_, s) saved=saved..s end, close=function() end} end
    end
    return nil
end
'''
tests = r'''
local function run_tutorial_test()
    if CASE == 1 or CASE == 2 then
        assert(tutorial_preference.value == 0 and tutorial_preference.pending_restore)
        assert(writes==0)
        frame=frame+1; capture_tutorial_preference(); service_tutorial_variable_restore()
        frame=frame+200; capture_tutorial_preference(); service_tutorial_variable_restore()
        assert(writes==1 and ram[0x02006DF8+0x32DC]==0)
        assert(not tutorial_preference.pending_restore and tutorial_preference.value==0)
        capture_tutorial_preference() -- old ON notification is not a new choice
        assert(tutorial_preference.value==0)
        insert_command(1,1); ram[0x03001D61]=2; ram[0x03001D62]=2
        capture_tutorial_preference() -- explicit new ON after restore
        assert(tutorial_preference.value==1 and saved:find('tutorial=1',1,true))
        assert(writes==1)
    elseif CASE == 3 then
        assert(tutorial_preference.pending_restore and tutorial_preference.value==0)
        insert_command(1,1); ram[0x03001D61]=2; ram[0x03001D62]=2
        capture_tutorial_preference() -- user's choice while startup is pending
        assert(not tutorial_preference.pending_restore and tutorial_preference.value==1)
        frame=500; service_tutorial_variable_restore()
        assert(writes==0 and saved:find('tutorial=1',1,true))
    elseif CASE == 4 then
        assert(not tutorial_preference.pending_restore and tutorial_preference.value==1)
        assert(writes==0 and saved:find('tutorial=1',1,true))
    elseif CASE == 5 or CASE == 6 then
        frame=0; registered.reset()
        assert(tutorial_preference.pending_restore and tutorial_preference.value==0)
        -- La nuova coda può essere azzerata solo dopo il callback reset.
        ram[0x03001D61], ram[0x03001D62] = 0, 0
        -- La fase di boot azzera il puntatore prima di allocare il SaveBlock.
        save_ptr=0
        frame=1; capture_tutorial_preference(); service_tutorial_variable_restore()
        save_ptr=0x02006DF8
        frame=170; capture_tutorial_preference(); service_tutorial_variable_restore()
        if CASE == 5 then
            frame=201; capture_tutorial_preference(); service_tutorial_variable_restore()
            assert(writes==1 and ram[0x02006DF8+0x32DC]==0)
        else
            insert_command(0,1); ram[0x03001D61],ram[0x03001D62]=1,1
            capture_tutorial_preference()
            assert(not tutorial_preference.pending_restore and tutorial_preference.value==1 and writes==0)
        end
    elseif CASE == 7 then
        assert(tutorial_preference.pending_restore and tutorial_preference.value==0)
        frame=1; capture_tutorial_preference(); service_tutorial_variable_restore()
        frame=100; capture_tutorial_preference(); service_tutorial_variable_restore()
        assert(writes==0 and tutorial_preference.pending_restore)
        save_ptr=0x02006DF8; ram[0x03001D61],ram[0x03001D62]=1,1
        frame=140; capture_tutorial_preference(); service_tutorial_variable_restore()
        frame=179; capture_tutorial_preference(); service_tutorial_variable_restore()
        assert(writes==0 and tutorial_preference.pending_restore)
        frame=181; capture_tutorial_preference(); service_tutorial_variable_restore()
        assert(writes==1 and ram[0x02006DF8+0x32DC]==0 and not tutorial_preference.pending_restore)
    end
end
run_tutorial_test()
'''
with os.add_dll_directory(r"C:\Program Files\VideoLAN\VLC"):
    lua = ctypes.CDLL(r"C:\Program Files\VideoLAN\VLC\plugins\lua\liblua_plugin.dll")
    lua.luaL_newstate.restype = ctypes.c_void_p
    lua.luaL_openlibs.argtypes = [ctypes.c_void_p]
    lua.luaL_loadbuffer.argtypes = [ctypes.c_void_p, ctypes.c_char_p, ctypes.c_size_t, ctypes.c_char_p]
    lua.luaL_loadbuffer.restype = ctypes.c_int
    lua.lua_pcall.argtypes = [ctypes.c_void_p, ctypes.c_int, ctypes.c_int, ctypes.c_int]
    lua.lua_pcall.restype = ctypes.c_int
    lua.lua_tolstring.argtypes = [ctypes.c_void_p, ctypes.c_int, ctypes.c_void_p]
    lua.lua_tolstring.restype = ctypes.c_char_p
    lua.lua_close.argtypes = [ctypes.c_void_p]
    # Fresh boot; reload mid-run; selection during restore; no cached choice.
    for case, cache, command, midrun in [(1, "0", "1", "false"), (2, "0", "1", "true"), (3, "0", "1", "false"), (4, "nil", "1", "false"), (5, "0", "1", "false"), (6, "0", "1", "false"), (7, "0", "nil", "false")]:
        prefix = f"CASE={case}; CACHE_VALUE={cache}; INITIAL_COMMAND={command}; START_MIDRUN={midrun}\n"
        payload = (prefix + prelude + source + tests).encode("utf-8")
        state = lua.luaL_newstate()
        try:
            lua.luaL_openlibs(state)
            code = lua.luaL_loadbuffer(state, payload, len(payload), b"tutorial-startup")
            if code == 0:
                code = lua.lua_pcall(state, 0, 0, 0)
            if code:
                raise RuntimeError(f"case {case}: " + lua.lua_tolstring(state, -1, None).decode("utf-8", "replace"))
        finally:
            lua.lua_close(state)
print("Lua tutorial startup/reset: fresh boot, mid-run, pending user choice and no cache OK")
