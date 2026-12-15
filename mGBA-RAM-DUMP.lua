-- Acquisizione diagnostica in sola lettura della EWRAM GBA.
-- Non modifica ROM, salvataggio né memoria emulata.
local root = (os.getenv("LOCALAPPDATA") or ".") .. "\\KaizoIronmonRunDesk\\"
local path = root .. "ewram-battle-dump.bin"
local buffer = console:createBuffer("RAM dump")

local data = emu:readRange(0x02000000, 0x40000)
local file = io.open(path, "wb")
if file == nil then
    buffer:print("ERRORE: impossibile scrivere il dump.\nApri prima il tracker e ricarica.")
else
    file:write(data)
    file:close()
    buffer:print("Dump RAM salvato correttamente.\n")
    buffer:print("Dimensione: " .. #data .. " byte\n")
    buffer:print("Non premere Run.")
end
