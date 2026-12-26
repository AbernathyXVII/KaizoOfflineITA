# Prova le settimane della cartella settimane con la Rossofuoco vera: ROM di ogni settimana, salvataggio della vecchia
# ROM unica copiato, e la lista del launcher. Niente viene scritto fuori da una cartella temporanea.
#   .\tools\TestKaizoWeeks.ps1 <Rossofuoco.gba>
param([Parameter(Mandatory)][string]$FireRed)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\KaizoRomBuilder.ps1')
$weeks = Join-Path $PSScriptRoot '..\settimane'
$temp = Join-Path ([IO.Path]::GetTempPath()) ("kaizo-weeks-" + [Guid]::NewGuid())
$map = Join-Path $temp 'map.lua'
New-Item -ItemType Directory -Path $temp | Out-Null
# ROM da giocare già note, provate in partite vere: se una cambia, qualcosa nelle nostre modifiche è cambiato.
$known = @{ '2026-11-03' = '1b7203f95004d514763c894fd2ac9c10ca54668e385d5f9f1074317306d36966'; '2026-12-05' = '84ae6af7a3026b533c36b5cc8e9b816f2e498b9d609e6f37c7a763d2579be556'; '2026-12-15' = '83530cdafe5130047b0dd15870641358a06ae9d6437f891cbf28fe2a3eda8833' }
# Megapietre in vendita, città per città, contate nelle tre settimane di partenza. Una settimana nuova deve vendere le stesse del catalogo del tracker.
$december5 = 'Pewter 6, Cerulean 24, Vermilion 28, Lavender 21, Saffron 8'
$shops = @{ '2026-11-03' = $december5; '2026-12-05' = $december5; '2026-12-15' = 'Viridian 6, Pewter 17, Cerulean 28, Vermilion 21, Lavender 13, Saffron 8' }
$catalog = ([IO.File]::ReadAllText((Join-Path $PSScriptRoot '..\TrackerExtrasData.json')) | ConvertFrom-Json).mega
function Assert-Throws($Block, [string]$Like, [string]$What) {
    try { & $Block } catch { if ($_.Exception.Message -notlike $Like) { throw "$What`: errore inatteso «$($_.Exception.Message)»" }; "OK: $What ($($_.Exception.Message))"; return }
    throw "$What`: accettata"
}
try {
    $list = Get-KaizoWeeks -WeeksDir $weeks
    # Settimane nuove si aggiungono in cima: le tre di partenza devono esserci sempre, in fondo.
    if (($list -join ',') -ne (($list | Sort-Object -Descending) -join ',') -or (($list | Select-Object -Last 3) -join ',') -ne '2026-12-15,2026-12-05,2026-11-03') { throw "Lista settimane: $($list -join ',')" }
    foreach ($week in $list) {
        $out = Join-Path $temp "KaizoOfflineITA-$week.gba"
        $null = New-KaizoWeekRom -FireRedPath $FireRed -WeeksDir $weeks -Week $week -OutputPath $out -MapPath $map
        $sha = Get-KaizoSha256 ([IO.File]::ReadAllBytes($out))
        if ($known[$week] -and $sha -ne $known[$week]) { throw "ROM del $week diversa da quella nota" }
        $text = Get-Content $map -Raw
        if ($text -notmatch "rom_label = 'startab-$($week -replace '-', '')'" -or $text -notmatch 'egg_mailbox' -or $text -notmatch 'shiny = \{') { throw "Mappa del $week senza nome, uova o shiny" }
        if (($text -match 'wonka_egg = true') -ne ($week -ge '2026-12-15')) { throw "Uovo Wonka del $week" }
        if ($text -notmatch "mega_shops = '([^']+)'") { throw "Mappa del $week senza i negozi delle megapietre" }
        $sold = @($Matches[1] -split ';' | ForEach-Object { $city, $stones = $_ -split ':'; [pscustomobject]@{ City = $city; Stones = $stones -split ',' } })
        $count = ($sold | ForEach-Object { "$($_.City) $($_.Stones.Count)" }) -join ', '
        if ($shops[$week] -and $count -ne $shops[$week]) { throw "Negozi del ${week}: $count" }
        $different = Compare-Object @($sold.Stones | Sort-Object -Unique) @($catalog.items.name | Sort-Object)
        if ($different) { throw "Megapietre del $week diverse da quelle di TrackerExtrasData.json: $($different.InputObject -join ', ')" }
        # Il catalogo è della settimana del 5/12: lì ogni pietra si compra almeno nella sua città.
        if ($week -eq '2026-12-05') { foreach ($city in $catalog) { $wrong = @($city.items.name | Where-Object { $_ -notin ($sold | Where-Object City -eq $city.name).Stones }); if ($wrong) { throw "Non in vendita a $($city.name): $($wrong -join ', ')" } } }
        "OK: $week, megapietre: $count"
        "OK: $week, tutti gli indirizzi$(if ($known[$week]) { ', ROM identica a quella nota' })"
    }

    # Senza la tabella delle mappe la mappa per il bridge si scrive lo stesso, senza i negozi: il tracker usa il suo catalogo.
    $broken = [IO.File]::ReadAllBytes("$temp\KaizoOfflineITA-2026-12-05.gba"); [Array]::Clear($broken, 0xDAF664, 4)
    $noShops = Write-KaizoBridgeMap -Rom $broken -Path $map -Label 'prova'
    if ($noShops.mega_shops -or (Get-Content $map -Raw) -match 'mega_shops' -or -not $noShops.party_high) { throw 'Mappa senza negozi non scritta bene' }
    'OK: senza la tabella delle mappe mancano solo i negozi'

    # Vecchia ROM unica uguale al 15/12: la prima volta salvataggio e stato vengono copiati, poi non più.
    # Com'era allora: quella di oggi con la routine degli script dei personaggi (36 byte), il tutorial acceso (3 byte) e Volo nella Zona Safari (1 byte) ancora come li ha fatti Poly.
    $legacy = Join-Path $temp 'KaizoOfflineITA.gba'; $old = [IO.File]::ReadAllBytes("$temp\KaizoOfflineITA-2026-12-15.gba")
    $poly = Read-KaizoMxp -FireRedPath $FireRed -MxpPath "$weeks\2026-12-15.mxp"; [Array]::Copy($poly, 0x106120, $old, 0x106120, 36)
    foreach ($o in 0x161590, 0x161594, 0x161634, 0xDAF3F9) { $old[$o] = $poly[$o] }
    if ((Get-KaizoSha256 $old) -ne '1cef915d05c755481df4d3ee1353c93201e48f4bdb8663f116959679f0625579') { throw 'Le correzioni degli script, del tutorial e di Volo cambiano anche altro nella ROM del 15/12' }
    [IO.File]::WriteAllBytes($legacy, $old)
    [IO.File]::WriteAllText("$temp\KaizoOfflineITA.sav", 'salvataggio'); [IO.File]::WriteAllText("$temp\KaizoOfflineITA.ss1", 'stato')
    Remove-Item "$temp\KaizoOfflineITA-2026-12-15.gba", "$temp\KaizoOfflineITA-2026-11-03.gba"
    $out = "$temp\KaizoOfflineITA-2026-12-15.gba"
    $null = New-KaizoWeekRom -FireRedPath $FireRed -WeeksDir $weeks -Week '2026-12-15' -OutputPath $out -MapPath $map -LegacyRomPath $legacy
    if ([IO.File]::ReadAllText("$temp\KaizoOfflineITA-2026-12-15.sav") -ne 'salvataggio' -or [IO.File]::ReadAllText("$temp\KaizoOfflineITA-2026-12-15.ss1") -ne 'stato') { throw 'Salvataggio della vecchia ROM non copiato' }
    [IO.File]::WriteAllText("$temp\KaizoOfflineITA-2026-12-15.sav", 'partita nuova'); $stamp = (Get-Item $out).LastWriteTimeUtc
    Start-Sleep -Milliseconds 50
    $null = New-KaizoWeekRom -FireRedPath $FireRed -WeeksDir $weeks -Week '2026-12-15' -OutputPath $out -MapPath $map -LegacyRomPath $legacy
    if ((Get-Item $out).LastWriteTimeUtc -ne $stamp -or [IO.File]::ReadAllText("$temp\KaizoOfflineITA-2026-12-15.sav") -ne 'partita nuova') { throw 'ROM riscritta o salvataggio sovrascritto' }
    $null = New-KaizoWeekRom -FireRedPath $FireRed -WeeksDir $weeks -Week '2026-11-03' -OutputPath "$temp\KaizoOfflineITA-2026-11-03.gba" -MapPath $map -LegacyRomPath $legacy
    if (Test-Path "$temp\KaizoOfflineITA-2026-11-03.sav") { throw 'Salvataggio copiato su una settimana diversa' }
    'OK: salvataggio e stato della vecchia ROM copiati solo sul 15/12 e solo la prima volta; ROM uguale non riscritta'

    Assert-Throws { New-KaizoWeekRom -FireRedPath $FireRed -WeeksDir $weeks -Week '2026-01-01' -OutputPath "$temp\x.gba" -MapPath $map } '*Manca la patch*' 'Settimana senza patch'
    Assert-Throws { New-KaizoWeekRom -FireRedPath $out -WeeksDir $weeks -Week '2026-12-15' -OutputPath "$temp\x.gba" -MapPath $map } '*non è Pokémon Rossofuoco*' 'ROM diversa dalla Rossofuoco'

    # Il launcher senza impostazioni: lista delle settimane, la più recente scelta da sola, la scelta resta salvata.
    $env:LOCALAPPDATA = $temp
    $appData = Join-Path $temp 'KaizoIronmonRunDesk'
    $source = [IO.File]::ReadAllText((Join-Path $PSScriptRoot '..\KaizoIronmonLauncher.ps1')).Replace('$PSScriptRoot', "'$(Join-Path $PSScriptRoot '..')'").Replace('$window.ShowDialog() | Out-Null', '')
    [IO.File]::WriteAllText("$temp\launcher.ps1", $source, (New-Object Text.UTF8Encoding($true)))
    . "$temp\launcher.ps1"
    $saved = Get-Content (Join-Path $appData 'settings.json') -Raw | ConvertFrom-Json
    if (@($controls.WeekBox.Items).Count -ne $list.Count -or $controls.WeekBox.SelectedItem.Week -ne $list[0] -or $saved.Week -ne $list[0]) { throw 'Lista del launcher o settimana di partenza sbagliata' }
    $controls.WeekBox.SelectedIndex = $list.Count - 1
    $saved = Get-Content (Join-Path $appData 'settings.json') -Raw | ConvertFrom-Json
    if ($saved.Week -ne '2026-11-03') { throw "Scelta della settimana: $($saved.Week)" }
    "OK: il launcher mostra le $($list.Count) settimane, parte dalla più recente e salva la scelta"
} finally { Remove-Item -LiteralPath $temp -Recurse -Force -ErrorAction SilentlyContinue }
