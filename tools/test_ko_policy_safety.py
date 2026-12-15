"""Independent safety regression tests for the new-ROM KO decision policy.

This executes the policy in a simulated Lua host and never loads mGBA, writes
emulator RAM, resets an emulator, or opens a user save. A passing result cannot
establish that a new-ROM address corresponds to the actual in-game battler.
"""
from pathlib import Path
import ctypes
import os
import sys

root = Path(__file__).resolve().parents[1]
module = Path(sys.argv[1]) if len(sys.argv) > 1 else root / 'KoGuardNewRom.lua'
policy = module.read_text(encoding='utf-8-sig')
tests = r'''
local create = (function()
__POLICY__
end)()
assert(type(create)=='function', 'policy must return a factory')
local function p(pid,hp,level,maxhp)
  return {personality=pid, hp=hp, level=level or 8, max_hp=maxhp or 30}
end
local function sample(g, frame, opts)
  opts=opts or {}
  local live, party
  if not opts.no_live then live=p(opts.live_pid or 1234, opts.hp==nil and 20 or opts.hp, opts.live_level, opts.live_max) end
  if not opts.no_party then party=p(opts.party_pid or 1234, opts.party_hp==nil and 20 or opts.party_hp, opts.party_level, opts.party_max) end
  return g:update({frame=frame, rom_ok=opts.rom_ok~=false,
    active=opts.active~=false, live=live, party=party})
end
local function yes(x,msg) assert(x==true,msg..' (expected trigger)') end
local function no(x,msg) assert(x~=true,msg..' (unexpected trigger)') end
local function arm(g,n) no(sample(g,n,{hp=20}),'alive must arm only') end
local function ko(g,n)
 no(sample(g,n,{hp=0}),'KO first frame')
 no(sample(g,n+1,{hp=0}),'KO second frame')
 yes(sample(g,n+2,{hp=0}),'KO third frame')
end
-- Normal KO; zero is allowed even if party HP lags the live record.
do local g=create(); arm(g,1); ko(g,2); no(sample(g,5,{hp=0}),'reset must be one-shot') end
-- A zero record at load or an already fainted stale buffer is insufficient.
do local g=create(); for n=1,8 do no(sample(g,n,{hp=0}),'zero without live-positive observation') end end
-- Leaving battle clears accumulated identity and zero streak.
do local g=create(); arm(g,1); no(sample(g,2,{hp=0}),'zero'); no(sample(g,3,{active=false,hp=0}),'end battle');
 for n=4,7 do no(sample(g,n,{hp=0}),'stale zero after battle') end; arm(g,8); ko(g,9) end
-- Switching player requires rearming with new matched identity at positive HP.
do local g=create(); arm(g,1); no(sample(g,2,{hp=0}),'old player faint frame');
 no(sample(g,3,{hp=0,live_pid=5678,party_pid=5678}),'new player zero without prior alive');
 no(sample(g,4,{hp=0,live_pid=5678,party_pid=5678}),'new player stale zero');
 no(sample(g,5,{hp=0,live_pid=5678,party_pid=5678}),'new player stale zero');
 no(sample(g,6,{hp=10,live_pid=5678,party_pid=5678}),'new player alive');
 no(sample(g,7,{hp=0,live_pid=5678,party_pid=5678}),'new player KO1');
 no(sample(g,8,{hp=0,live_pid=5678,party_pid=5678}),'new player KO2');
 yes(sample(g,9,{hp=0,live_pid=5678,party_pid=5678}),'new player KO3') end
-- An opponent copy, missing party, nil/zero PID or incompatible metadata cannot arm.
do local g=create(); for n=1,5 do no(sample(g,n,{hp=0,live_pid=444,party_pid=1234}),'unmatched PID') end end
do local g=create(); for n=1,5 do no(sample(g,n,{hp=0,no_party=true}),'missing party') end end
do local g=create(); for n=1,5 do no(g:update({frame=n,rom_ok=true,active=true,live=p(0,0),party=p(0,0)}),'zero PID') end end
do local g=create(); arm(g,1); for n=2,6 do no(sample(g,n,{hp=0,live_level=9,party_level=8}),'mismatched levels') end end
do local g=create(); arm(g,1); for n=2,6 do no(sample(g,n,{hp=0,live_max=31,party_max=30}),'mismatched max HP') end end
-- Missing/invalid samples break a zero streak; a new positive observation
-- may be required before resuming, so only verify that no early KO fires.
do local g=create(); arm(g,1); no(sample(g,2,{hp=0}),'first zero'); no(sample(g,3,{no_live=true}),'missing live');
 no(sample(g,4,{hp=0}),'zero after missing live'); no(sample(g,5,{hp=0}),'second zero after missing live') end
-- ROM change resets the entire policy, not just its zero counter.
do local g=create(); arm(g,1); no(sample(g,2,{hp=0}),'zero'); no(sample(g,3,{hp=0,rom_ok=false}),'wrong ROM');
 for n=4,7 do no(sample(g,n,{hp=0}),'cannot reuse identity after ROM change') end; arm(g,8); ko(g,9) end
-- Gaps, duplicate frames and rollbacks must not masquerade as 3 frames.
do local g=create(); arm(g,1); no(sample(g,2,{hp=0}),'zero'); no(sample(g,2,{hp=0}),'same frame'); no(sample(g,2,{hp=0}),'same frame again'); no(sample(g,3,{hp=0}),'same frame not consecutive') end
do local g=create(); arm(g,1); no(sample(g,2,{hp=0}),'zero'); no(sample(g,4,{hp=0}),'missing frame'); no(sample(g,4,{hp=0}),'same frame'); end
do local g=create(); arm(g,10); no(sample(g,11,{hp=0}),'zero'); no(sample(g,1,{hp=0}),'rollback'); no(sample(g,2,{hp=0}),'rollback follow'); no(sample(g,3,{hp=0}),'no previous live after rollback') end
print('KO policy safety: KO confirmation, stale data, switches, identity, ROM changes, timing and one-shot OK')
'''.replace('__POLICY__', policy)
payload=tests.encode('utf-8')
with os.add_dll_directory(r'C:\Program Files\VideoLAN\VLC'):
    lua=ctypes.CDLL(r'C:\Program Files\VideoLAN\VLC\plugins\lua\liblua_plugin.dll')
    lua.luaL_newstate.restype=ctypes.c_void_p
    lua.luaL_openlibs.argtypes=[ctypes.c_void_p]
    lua.luaL_loadbuffer.argtypes=[ctypes.c_void_p,ctypes.c_char_p,ctypes.c_size_t,ctypes.c_char_p]
    lua.luaL_loadbuffer.restype=ctypes.c_int
    lua.lua_pcall.argtypes=[ctypes.c_void_p,ctypes.c_int,ctypes.c_int,ctypes.c_int]
    lua.lua_pcall.restype=ctypes.c_int
    lua.lua_tolstring.argtypes=[ctypes.c_void_p,ctypes.c_int,ctypes.c_void_p]
    lua.lua_tolstring.restype=ctypes.c_char_p
    lua.lua_close.argtypes=[ctypes.c_void_p]
    state=lua.luaL_newstate()
    lua.luaL_openlibs(state)
    try:
        status=lua.luaL_loadbuffer(state,payload,len(payload),b'ko-policy-safety')
        if status==0:
            status=lua.lua_pcall(state,0,0,0)
        if status:
            raise RuntimeError(lua.lua_tolstring(state,-1,None).decode('utf-8','replace'))
    finally:
        lua.lua_close(state)
