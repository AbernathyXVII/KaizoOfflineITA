# Crea la ROM di KaizoOfflineITA dai file dell'utente:
# Pokémon Rossofuoco USA 1.0 + patch .mxp di StartAB (Poly) + le nostre modifiche.
# Nessun contenuto di Nintendo o di Poly è incluso qui: arriva solo dai file scelti dall'utente.

$KaizoFireRedSha256 = '3d0c79f1627022e18765766f6cb5ea067f6b5bf7dca115552189ad65a5c3a8ac'
$KaizoStartAbSha256 = '21ade3ddc630c6af931423bbb8185a1c33c323e67da64052a276281491425815' # patch-startab-2026-12-05.mxp applicata
$KaizoFinalSha256 = '7458c3e79bc4c1a123ab434d2f3e2919f1c5ab6807b589beaa8979e925d7c57e'
# Offset, byte della ROM StartAB, nostro byte: scouting a 8/8/8, 11/11/11, 42/42/42 e i due saggi spostati fuori mappa (-1024,-1024).
$KaizoChanges = @(
    @(0xBE6757, 0x03, 0x08), @(0xBE6758, 0x05, 0x08), @(0xBE675F, 0x03, 0x08), @(0xBE6760, 0x05, 0x08),
    @(0xBE6767, 0x03, 0x08), @(0xBE6768, 0x05, 0x08), @(0xBE676F, 0x05, 0x0B), @(0xBE6770, 0x08, 0x0B),
    @(0xBE6777, 0x26, 0x2A), @(0xBE6778, 0x28, 0x2A),
    @(0xD23C30, 0x17, 0x00), @(0xD23C31, 0x00, 0xFC), @(0xD23C32, 0x13, 0x00), @(0xD23C33, 0x00, 0xFC),
    @(0xD255B4, 0x09, 0x00), @(0xD255B5, 0x00, 0xFC), @(0xD255B6, 0x1B, 0x00), @(0xD255B7, 0x00, 0xFC)
)

function Get-KaizoSha256 {
    param([byte[]]$Bytes)
    return -join ([Security.Cryptography.SHA256]::Create().ComputeHash($Bytes) | ForEach-Object { $_.ToString('x2') })
}

# Formato MXP1 (lettore ufficiale di StartAB): intestazione di 32 byte, poi blocchi offset/lunghezza/dati;
# la ROM risultante parte dall'originale e lo spazio in più è riempito di 0xFF.
function New-KaizoRom {
    param([string]$FireRedPath, [string]$MxpPath, [string]$OutputPath)
    $base = [IO.File]::ReadAllBytes($FireRedPath)
    if ((Get-KaizoSha256 $base) -ne $KaizoFireRedSha256) { throw 'La ROM scelta non è Pokémon Rossofuoco USA 1.0 (BPRE) originale e non modificata.' }
    $patch = [IO.File]::ReadAllBytes($MxpPath)
    if ($patch.Length -lt 32 -or [Text.Encoding]::ASCII.GetString($patch, 0, 4) -ne 'MXP1' -or [BitConverter]::ToUInt32($patch, 4) -ne 1) {
        throw 'Il file scelto non è una patch .mxp di StartAB.'
    }
    $sourceSize = [BitConverter]::ToUInt32($patch, 12); $targetSize = [BitConverter]::ToUInt32($patch, 16); $count = [BitConverter]::ToUInt32($patch, 20)
    if ($sourceSize -ne $base.Length -or $targetSize -eq 0 -or $targetSize -gt 32MB) { throw 'La patch .mxp non è fatta per questa ROM.' }

    $rom = New-Object byte[] $targetSize
    [Array]::Copy($base, $rom, [Math]::Min($base.Length, [int]$targetSize))
    if ($targetSize -gt $base.Length) {
        # Riempie di 0xFF raddoppiando il pezzo già riempito: un ciclo byte per byte su 16 MB è lentissimo in PowerShell.
        $start = $base.Length; $rest = $targetSize - $start; $rom[$start] = 0xFF; $filled = 1
        while ($filled -lt $rest) { $n = [Math]::Min($filled, $rest - $filled); [Array]::Copy($rom, $start, $rom, $start + $filled, $n); $filled += $n }
    }
    $cursor = 32
    for ($h = 0; $h -lt $count; $h++) {
        if ($cursor + 8 -gt $patch.Length) { throw 'La patch .mxp è incompleta.' }
        $offset = [BitConverter]::ToUInt32($patch, $cursor); $size = [BitConverter]::ToUInt32($patch, $cursor + 4); $cursor += 8
        if ($size -gt $patch.Length - $cursor -or $offset -gt $targetSize -or $size -gt $targetSize - $offset) { throw 'La patch .mxp è danneggiata.' }
        [Array]::Copy($patch, $cursor, $rom, [int]$offset, [int]$size); $cursor += $size
    }
    if ($cursor -ne $patch.Length) { throw 'La patch .mxp contiene dati in più.' }
    if ((Get-KaizoSha256 $rom) -ne $KaizoStartAbSha256) { throw 'Questa patch .mxp non è la versione del 5/12/2026 supportata: forse Poly l''ha aggiornata.' }

    foreach ($c in $KaizoChanges) {
        if ($rom[$c[0]] -ne $c[1]) { throw 'La ROM di StartAB non è quella attesa.' }
        $rom[$c[0]] = [byte]$c[2]
    }
    if ((Get-KaizoSha256 $rom) -ne $KaizoFinalSha256) { throw 'La ROM finale non è quella attesa: nessun file scritto.' }
    [IO.File]::WriteAllBytes($OutputPath, $rom)
}
