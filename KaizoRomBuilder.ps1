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
# Restituisce la ROM di Poly così com'è, senza le nostre modifiche.
function Read-KaizoMxp {
    param([string]$FireRedPath, [string]$MxpPath)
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
    return ,$rom
}

# Aggiunge le nostre modifiche e scrive la ROM e, per il bridge, la mappa degli indirizzi; in caso di errore non scrive niente.
# Una ROM già uguale non viene riscritta: mGBA può averla aperta.
function Write-KaizoRom {
    param([byte[]]$Rom, [string]$OutputPath, [string]$MapPath, [string]$Label)
    Set-KaizoChanges $Rom
    $tempMap = "$MapPath.tmp"
    try {
        $map = Write-KaizoBridgeMap -Rom $Rom -Path $tempMap -Label $Label
        if (-not ([IO.File]::Exists($OutputPath) -and (Get-KaizoSha256 ([IO.File]::ReadAllBytes($OutputPath))) -eq (Get-KaizoSha256 $Rom))) {
            [IO.File]::WriteAllBytes($OutputPath, $Rom)
        }
        Move-Item -LiteralPath $tempMap -Destination $MapPath -Force
        return $map
    } finally { Remove-Item -LiteralPath $tempMap -ErrorAction SilentlyContinue }
}

function New-KaizoRom {
    param([string]$FireRedPath, [string]$MxpPath, [string]$OutputPath, [string]$MapPath)
    $rom = Read-KaizoMxp -FireRedPath $FireRedPath -MxpPath $MxpPath
    # Nome nello storico: la data nel nome della patch di StartAB (patch-startab-2026-12-15.mxp).
    $label = if ([IO.Path]::GetFileName($MxpPath) -match '(\d{4})-(\d{2})-(\d{2})') { "startab-$($Matches[1])$($Matches[2])$($Matches[3])" } else { '' }
    return Write-KaizoRom -Rom $rom -OutputPath $OutputPath -MapPath $MapPath -Label $label
}

# Settimane: in $WeeksDir una ROM di Poly per settimana, senza le nostre modifiche, chiamata con la data (2026-12-15.gba).
# Si aggiunge da una patch .mxp (con la Rossofuoco) o da una ROM già patchata, che deve essere quella di Poly e basta.
# La data è quella nel nome del file, altrimenti la data del file. Restituisce la data.
function Add-KaizoWeek {
    param([Parameter(Mandatory)][string]$SourcePath, [string]$FireRedPath, [Parameter(Mandatory)][string]$WeeksDir)
    if ([IO.Path]::GetExtension($SourcePath) -eq '.mxp') { $rom = Read-KaizoMxp -FireRedPath $FireRedPath -MxpPath $SourcePath }
    else {
        $rom = [IO.File]::ReadAllBytes($SourcePath)
        if ($rom.Length -le 16MB -or $rom.Length -gt 32MB -or [Text.Encoding]::ASCII.GetString($rom, 0xAC, 4) -ne 'BPRE') { throw 'Il file scelto non è una ROM della Kaizo di Poly.' }
    }
    # Prova completa su una copia: una ROM con già le nostre modifiche (o quelle di ChatGPT) non ha più i saggi e si ferma qui.
    $probe = "$WeeksDir\.prova-$PID"
    New-Item -ItemType Directory -Force -Path $WeeksDir | Out-Null
    try { $null = Write-KaizoRom -Rom ([byte[]]$rom.Clone()) -OutputPath "$probe.gba" -MapPath "$probe.lua" -Label 'prova' }
    catch { throw "Questa ROM non si può usare come settimana: $($_.Exception.Message)" }
    finally { Remove-Item -LiteralPath "$probe.gba", "$probe.lua" -ErrorAction SilentlyContinue }
    $week = if ([IO.Path]::GetFileName($SourcePath) -match '(\d{4})-(\d{2})-(\d{2})') { "$($Matches[1])-$($Matches[2])-$($Matches[3])" }
        else { (Get-Item -LiteralPath $SourcePath).LastWriteTime.ToString('yyyy-MM-dd') }
    $path = Join-Path $WeeksDir "$week.gba"
    if ([IO.File]::Exists($path)) {
        if ((Get-KaizoSha256 ([IO.File]::ReadAllBytes($path))) -ne (Get-KaizoSha256 $rom)) { throw "C'è già una settimana del $week diversa da questa." }
        return $week
    }
    [IO.File]::WriteAllBytes("$path.tmp", $rom)
    Move-Item -LiteralPath "$path.tmp" -Destination $path
    return $week
}

function Get-KaizoWeeks {
    param([Parameter(Mandatory)][string]$WeeksDir)
    if (-not (Test-Path -LiteralPath $WeeksDir)) { return @() }
    return @(Get-ChildItem -LiteralPath $WeeksDir -Filter '*.gba' | Where-Object { $_.BaseName -match '^\d{4}-\d{2}-\d{2}$' } | ForEach-Object { $_.BaseName } | Sort-Object -Descending)
}

# La ROM da giocare di una settimana, rifatta dalla ROM di Poly a ogni avvio: così ha sempre le nostre modifiche più recenti.
# Ognuna ha il suo nome, quindi il suo salvataggio e i suoi stati di mGBA. La prima volta, se la vecchia ROM unica
# (KaizoOfflineITA.gba) è proprio questa settimana, copiamo accanto il suo salvataggio e i suoi stati.
function New-KaizoWeekRom {
    param([Parameter(Mandatory)][string]$WeeksDir, [Parameter(Mandatory)][string]$Week, [Parameter(Mandatory)][string]$OutputPath,
        [Parameter(Mandatory)][string]$MapPath, [string]$LegacyRomPath)
    $source = Join-Path $WeeksDir "$Week.gba"
    if (-not [IO.File]::Exists($source)) { throw "Manca la settimana del $Week." }
    $rom = [IO.File]::ReadAllBytes($source)
    $firstTime = -not [IO.File]::Exists($OutputPath)
    $map = Write-KaizoRom -Rom $rom -OutputPath $OutputPath -MapPath $MapPath -Label "startab-$($Week -replace '-', '')"
    if ($firstTime -and $LegacyRomPath -and [IO.File]::Exists($LegacyRomPath) -and
        (Get-KaizoSha256 ([IO.File]::ReadAllBytes($LegacyRomPath))) -eq (Get-KaizoSha256 $rom)) {
        foreach ($ext in @('sav') + @(1..9 | ForEach-Object { "ss$_" })) {
            $from = [IO.Path]::ChangeExtension($LegacyRomPath, $ext); $to = [IO.Path]::ChangeExtension($OutputPath, $ext)
            if ([IO.File]::Exists($from) -and -not [IO.File]::Exists($to)) { [IO.File]::Copy($from, $to) }
        }
    }
    return $map
}
