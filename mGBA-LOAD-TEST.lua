-- Test minimale per verificare che mGBA 0.10.x stia effettivamente caricando Lua.
-- Non legge né modifica la memoria di gioco.
local output_path = (os.getenv("LOCALAPPDATA") or ".") .. "\\KaizoIronmonRunDesk\\vbam-live.txt"
local buffer = console:createBuffer("TEST Lua")
buffer:print("Lua caricato correttamente.\n")

local function publish()
    local file = io.open(output_path, "w")
    if file == nil then return end
    file:write("version=1\n")
    file:write("bridge=mGBA\n")
    file:write("frame=" .. emu:currentFrame() .. "\n")
    file:write("status=active_no_player\n")
    file:write("diagnostic=TEST LUA CARICATO CORRETTAMENTE in mGBA.\n")
    file:write("player=\n")
    file:write("enemy=\n")
    file:close()
    buffer:clear()
    buffer:print("TEST Lua attivo\nFrame: " .. emu:currentFrame() .. "\n")
end

local tick = 0
local function on_frame()
    tick = tick + 1
    if tick % 60 == 0 then publish() end
end

publish()
callbacks:add("frame", on_frame)
