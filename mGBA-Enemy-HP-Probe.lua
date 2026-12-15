-- Acquisizione diagnostica per i PS dell'avversario in Poly.
-- Legge soltanto RAM emulata: non scrive nella ROM né nel salvataggio.
-- Caricare una volta a PS pieni e una seconda volta dopo aver inflitto danno.

local root = (os.getenv("LOCALAPPDATA") or ".") .. "\\KaizoIronmonRunDesk\\"
local buffer = console:createBuffer("Enemy HP probe")
local frame = emu:currentFrame()
local suffix = string.format("%d-%d", os.time(), frame)

local function save(address, size, filename)
    local data = emu:readRange(address, size)
    local file = io.open(root .. filename, "wb")
    if file == nil then return false end
    file:write(data)
    file:close()
    return true
end

local ewram_ok = save(0x02000000, 0x40000, "enemy-hp-probe-" .. suffix .. "-ewram.bin")
local iwram_ok = save(0x03000000, 0x8000, "enemy-hp-probe-" .. suffix .. "-iwram.bin")
local log = io.open(root .. "enemy-hp-probe.txt", "a")
if log ~= nil then
    log:write(string.format("frame=%d; file=%s; EWRAM=%s; IWRAM=%s\n", frame, suffix,
        ewram_ok and "ok" or "errore", iwram_ok and "ok" or "errore"))
    log:close()
end

buffer:print(ewram_ok and iwram_ok
    and "Dump PS avversario salvato.\nInfliggi danno e ricarica lo stesso file una seconda volta.\nNon premere Run."
    or "ERRORE: non riesco a salvare il dump.\nApri prima l'overlay e riprova.")
