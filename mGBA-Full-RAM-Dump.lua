-- Dump diagnostico one-shot di EWRAM e IWRAM per Poly.
-- Caricare da mGBA: Tools > Scripting > File > Load script.
-- Non richiede Run e non modifica la ROM né il salvataggio.

local OUTPUT_DIR = (os.getenv("LOCALAPPDATA") or ".") .. "\\KaizoIronmonRunDesk\\"
local buffer = console:createBuffer("Full RAM dump")

local function save_file(name, data)
    local output = io.open(OUTPUT_DIR .. name, "wb")
    if output == nil then return false end
    output:write(data)
    output:close()
    return true
end

local ewram = emu:readRange(0x02000000, 0x40000)
local iwram = emu:readRange(0x03000000, 0x8000)
local ewram_ok = type(ewram) == "string" and #ewram == 0x40000 and save_file("poly-current-ewram.bin", ewram)
local iwram_ok = type(iwram) == "string" and #iwram == 0x8000 and save_file("poly-current-iwram.bin", iwram)

buffer:clear()
if ewram_ok and iwram_ok then
    buffer:print("Dump completo salvato correttamente.\n")
    buffer:print("EWRAM: 262144 byte; IWRAM: 32768 byte.\n")
    buffer:print("Non premere Run. Puoi lasciare questa finestra aperta.\n")
else
    buffer:print("Errore durante il dump completo della RAM.\n")
end
