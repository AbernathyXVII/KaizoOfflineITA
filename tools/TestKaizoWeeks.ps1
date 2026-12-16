# Prova le settimane con i file veri: aggiunta da .mxp e da ROM patchata, ROM modificate rifiutate, salvataggio della
# vecchia ROM unica copiato, e la lista del launcher. Niente viene scritto fuori da una cartella temporanea.
#   .\tools\TestKaizoWeeks.ps1 <Rossofuoco.gba> <patch del 5/12.mxp> <ROM di Poly pulita.gba> <ROM già modificata.gba>
param([Parameter(Mandatory)][string]$FireRed, [Parameter(Mandatory)][string]$Mxp1205, [Parameter(Mandatory)][string]$PureRom, [Parameter(Mandatory)][string]$ModdedRom)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\KaizoRomBuilder.ps1')
$temp = Join-Path ([IO.Path]::GetTempPath()) ("kaizo-weeks-" + [Guid]::NewGuid())
$weeks = Join-Path $temp 'settimane'; $map = Join-Path $temp 'map.lua'
New-Item -ItemType Directory -Path $temp | Out-Null
function Assert-Throws($Block, [string]$Like, [string]$What) {
    try { & $Block } catch { if ($_.Exception.Message -notlike $Like) { throw "$What`: errore inatteso «$($_.Exception.Message)»" }; "OK: $What ($($_.Exception.Message))"; return }
    throw "$What`: accettata"
}
try {
    # Dalla patch del 5/12: la ROM da giocare è identica a quella che dà il vecchio pulsante (SHA-256 noto).
    $week = Add-KaizoWeek -SourcePath $Mxp1205 -FireRedPath $FireRed -WeeksDir $weeks
    if ($week -ne '2026-12-05') { throw "Data sbagliata: $week" }
    $legacy = Join-Path $temp 'KaizoOfflineITA.gba'
    $null = New-KaizoRom -FireRedPath $FireRed -MxpPath $Mxp1205 -OutputPath $legacy -MapPath $map
    [IO.File]::WriteAllText("$temp\KaizoOfflineITA.sav", 'salvataggio'); [IO.File]::WriteAllText("$temp\KaizoOfflineITA.ss1", 'stato')
    $out = Join-Path $temp 'KaizoOfflineITA-2026-12-05.gba'
    $null = New-KaizoWeekRom -WeeksDir $weeks -Week $week -OutputPath $out -MapPath $map -LegacyRomPath $legacy
    if ((Get-KaizoSha256 ([IO.File]::ReadAllBytes($out))) -ne '6c9c564f033b292e85f8e10e461909679e87ed727bfaf6af5959aa641fc57dfa') { throw 'ROM del 5/12 diversa da quella del vecchio pulsante' }
    if ((Get-Content $map -Raw) -notmatch "rom_label = 'startab-20261205'") { throw 'Nome della settimana non nella mappa' }
    if ([IO.File]::ReadAllText("$temp\KaizoOfflineITA-2026-12-05.sav") -ne 'salvataggio' -or [IO.File]::ReadAllText("$temp\KaizoOfflineITA-2026-12-05.ss1") -ne 'stato') { throw 'Salvataggio della vecchia ROM non copiato' }
    'OK: 5/12 dalla patch, ROM identica, salvataggio e stato della vecchia ROM copiati'
    # Ricreata: la ROM uguale non si riscrive e il salvataggio nuovo non viene toccato.
    [IO.File]::WriteAllText("$temp\KaizoOfflineITA-2026-12-05.sav", 'partita nuova'); $stamp = (Get-Item $out).LastWriteTimeUtc
    Start-Sleep -Milliseconds 50
    $null = New-KaizoWeekRom -WeeksDir $weeks -Week $week -OutputPath $out -MapPath $map -LegacyRomPath $legacy
    if ((Get-Item $out).LastWriteTimeUtc -ne $stamp -or [IO.File]::ReadAllText("$temp\KaizoOfflineITA-2026-12-05.sav") -ne 'partita nuova') { throw 'ROM riscritta o salvataggio sovrascritto' }
    'OK: avvio successivo senza riscrivere ROM né salvataggio'

    # Dalla ROM già patchata (senza data nel nome: data del file). La stessa settimana aggiunta due volte non dà errore.
    $nov = Add-KaizoWeek -SourcePath $PureRom -WeeksDir $weeks
    if ($nov -ne (Get-Item $PureRom).LastWriteTime.ToString('yyyy-MM-dd')) { throw "Data della ROM patchata sbagliata: $nov" }
    if ((Add-KaizoWeek -SourcePath $PureRom -WeeksDir $weeks) -ne $nov) { throw 'Seconda aggiunta diversa' }
    $outNov = Join-Path $temp "KaizoOfflineITA-$nov.gba"
    $null = New-KaizoWeekRom -WeeksDir $weeks -Week $nov -OutputPath $outNov -MapPath $map -LegacyRomPath $legacy
    if (Test-Path "$temp\KaizoOfflineITA-$nov.sav") { throw 'Salvataggio copiato su una settimana diversa' }
    "OK: settimana del $nov dalla ROM patchata, tracker: $(((Get-Content $map) -match 'egg_mailbox').Trim())"

    Assert-Throws { Add-KaizoWeek -SourcePath $ModdedRom -WeeksDir $weeks } '*non si può usare come settimana*' 'ROM già modificata rifiutata'
    Assert-Throws { Add-KaizoWeek -SourcePath $FireRed -WeeksDir $weeks } '*non è una ROM della Kaizo*' 'Rossofuoco senza patch rifiutata'
    $clash = Join-Path $temp 'altra-2026-12-05.gba'; [IO.File]::Copy($PureRom, $clash)
    Assert-Throws { Add-KaizoWeek -SourcePath $clash -WeeksDir $weeks } "*già una settimana del 2026-12-05 diversa*" 'Due settimane diverse con la stessa data'
    $list = Get-KaizoWeeks -WeeksDir $weeks
    if (($list -join ',') -ne "2026-12-05,$nov") { throw "Lista settimane: $($list -join ',')" }
    if (@(Get-ChildItem $weeks -Force).Count -ne 2) { throw "File in più nella cartella delle settimane: $((Get-ChildItem $weeks -Force).Name -join ', ')" }
    "OK: lista $($list -join ', '), nessun file di prova rimasto"

    # Il launcher: la lista si riempie, la scelta imposta ROM e salvataggio della settimana e resta nelle impostazioni.
    $env:LOCALAPPDATA = $temp
    $appData = Join-Path $temp 'KaizoIronmonRunDesk'; New-Item -ItemType Directory -Path $appData | Out-Null
    Copy-Item -Recurse $weeks (Join-Path $appData 'settimane')
    $source = [IO.File]::ReadAllText((Join-Path $PSScriptRoot '..\KaizoIronmonLauncher.ps1')).Replace('$PSScriptRoot', "'$(Join-Path $PSScriptRoot '..')'").Replace('$window.ShowDialog() | Out-Null', '')
    [IO.File]::WriteAllText("$temp\launcher.ps1", $source, (New-Object Text.UTF8Encoding($true)))
    . "$temp\launcher.ps1"
    if (@($controls.WeekBox.Items).Count -ne 2 -or $controls.WeekBox.Items[0].Label -ne '05/12/2026') { throw 'Lista del launcher sbagliata' }
    $controls.WeekBox.SelectedIndex = 1
    $expected = Join-Path $appData "KaizoOfflineITA-$nov.gba"
    $saved = Get-Content (Join-Path $appData 'settings.json') -Raw | ConvertFrom-Json
    if ($controls.RomPath.Text -ne $expected -or $saved.Week -ne $nov -or $saved.SavePath -ne [IO.Path]::ChangeExtension($expected, '.sav')) { throw "Scelta della settimana: $($controls.RomPath.Text) · $($saved.Week) · $($saved.SavePath)" }
    'OK: il launcher mostra le settimane e la scelta imposta ROM e salvataggio'
} finally { Remove-Item -LiteralPath $temp -Recurse -Force -ErrorAction SilentlyContinue }
