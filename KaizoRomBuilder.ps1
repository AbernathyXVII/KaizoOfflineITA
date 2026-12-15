# Crea la ROM di KaizoOfflineITA dai file dell'utente:
# Pokémon Rossofuoco USA 1.0 + patch .mxp di StartAB (Poly) + le nostre modifiche.
# Nessun contenuto di Nintendo o di Poly è incluso qui: arriva solo dai file scelti dall'utente.
# Poly aggiorna la patch ogni settimana: le nostre modifiche e gli indirizzi per il bridge
# si ritrovano nella ROM nuova cercandoli, non a offset fissi.

. (Join-Path $PSScriptRoot 'KaizoMap.ps1')

$KaizoFireRedSha256 = '3d0c79f1627022e18765766f6cb5ea067f6b5bf7dca115552189ad65a5c3a8ac'
$KaizoFireRedCrc32 = [Convert]::ToUInt32('DD88761C', 16)
# Scouting: nei cinque record della tabella (layout 0x2A, 0x3F, 0x2B, 0x105, 0x4D) i tre livelli diventano il più alto.
$KaizoScoutingLayouts = 0x2A, 0x3F, 0x2B, 0x105, 0x4D
# I due saggi delle funzioni per gli abbonati Twitch: id locale, x, y. Finiscono fuori mappa (-1024, -1024).
$KaizoSages = @(@(3, 9, 27), @(10, 23, 19))
$KaizoSageScript = [byte[]](0x6A, 0x5A, 0x25, 0x50, 0x01, 0x21, 0x0D, 0x80, 0x00, 0x00, 0x06, 0x01)

function Set-KaizoChanges {
    param([byte[]]$Rom)
    $tables = [KaizoMapEngine]::FindLayoutRecords($Rom, [int[]]$KaizoScoutingLayouts)
    if ($tables.Count -ne 1) { throw 'Non trovo la tabella dei livelli dello scouting nella patch: forse Poly l''ha cambiata.' }
    for ($k = 0; $k -lt $KaizoScoutingLayouts.Count; $k++) {
        $o = $tables[0] + 8 * $k; $top = $Rom[$o + 5]
        if ($top -lt 1 -or $top -gt 100 -or $Rom[$o + 3] -gt $top -or $Rom[$o + 4] -gt $top) { throw 'La tabella dei livelli dello scouting non è quella attesa.' }
        $Rom[$o + 3] = $top; $Rom[$o + 4] = $top
    }
    foreach ($sage in $KaizoSages) {
        $found = [KaizoMapEngine]::FindObjectEvents($Rom, $sage[0], $sage[1], $sage[2], $KaizoSageScript)
        if ($found.Count -ne 1) { throw 'Non trovo i due saggi nella patch: forse Poly li ha spostati.' }
        $Rom[$found[0] + 4] = 0x00; $Rom[$found[0] + 5] = 0xFC; $Rom[$found[0] + 6] = 0x00; $Rom[$found[0] + 7] = 0xFC
    }
    # La schermata «Save failed» parte solo quando qualcosa scrive per sbaglio sul suo segnale: un vero salvataggio fallito
    # non la apre, perché la patch ha svuotato la funzione che lo faceva. Uscendo lascia la grafica della mappa rovinata.
    # Al posto della lettura del segnale (LDR r0,[r3]) mettiamo MOVS r0,#0: la schermata non parte mai.
    $check = [KaizoMapEngine]::FindSaveFailedCheck($Rom)
    if ($check.Count -ne 1) { throw 'Non trovo la schermata Save failed nella patch: forse Poly l''ha cambiata.' }
    $Rom[$check[0]] = 0x00; $Rom[$check[0] + 1] = 0x20
}

# Formato MXP1 (lettore ufficiale di StartAB): intestazione di 32 byte, poi blocchi offset/lunghezza/dati;
# la ROM risultante parte dall'originale e lo spazio in più è riempito di 0xFF.
# Scrive la ROM e, per il bridge, la mappa degli indirizzi; in caso di errore non scrive niente.
function New-KaizoRom {
    param([string]$FireRedPath, [string]$MxpPath, [string]$OutputPath, [string]$MapPath)
    $base = [IO.File]::ReadAllBytes($FireRedPath)
    if ((Get-KaizoSha256 $base) -ne $KaizoFireRedSha256) { throw 'La ROM scelta non è Pokémon Rossofuoco USA 1.0 (BPRE) originale e non modificata.' }
    $patch = [IO.File]::ReadAllBytes($MxpPath)
    if ($patch.Length -lt 32 -or [Text.Encoding]::ASCII.GetString($patch, 0, 4) -ne 'MXP1' -or [BitConverter]::ToUInt32($patch, 4) -ne 1) {
        throw 'Il file scelto non è una patch .mxp di StartAB.'
    }
    $sourceSize = [BitConverter]::ToUInt32($patch, 12); $targetSize = [BitConverter]::ToUInt32($patch, 16); $count = [BitConverter]::ToUInt32($patch, 20)
    if ([BitConverter]::ToUInt32($patch, 8) -ne $KaizoFireRedCrc32 -or $sourceSize -ne $base.Length -or $targetSize -eq 0 -or $targetSize -gt 32MB) {
        throw 'La patch .mxp non è fatta per Rossofuoco USA 1.0.'
    }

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

    Set-KaizoChanges $rom
    $tempMap = "$MapPath.tmp"
    try {
        # Nome nello storico: la data nel nome della patch di StartAB (patch-startab-2026-12-15.mxp).
        $label = if ([IO.Path]::GetFileName($MxpPath) -match '(\d{4})-(\d{2})-(\d{2})') { "startab-$($Matches[1])$($Matches[2])$($Matches[3])" } else { '' }
        $map = Write-KaizoBridgeMap -Rom $rom -Path $tempMap -Label $label
        [IO.File]::WriteAllBytes($OutputPath, $rom)
        Move-Item -LiteralPath $tempMap -Destination $MapPath -Force
        return $map
    } finally { Remove-Item -LiteralPath $tempMap -ErrorAction SilentlyContinue }
}
