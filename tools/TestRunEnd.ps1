# Poké Ball dell'avversario al posto della scritta del bridge, pannello FINE RUN che si apre da solo, e i suoi quattro pulsanti.
$ErrorActionPreference = 'Stop'
$temp = Join-Path ([IO.Path]::GetTempPath()) ("kaizo-runend-" + [Guid]::NewGuid())
New-Item -ItemType Directory -Path $temp | Out-Null
$env:LOCALAPPDATA = $temp
try {
    $source = [IO.File]::ReadAllText((Join-Path $PSScriptRoot '..\LiveOverlay.ps1')).Replace('$PSScriptRoot', "'$(Join-Path $PSScriptRoot '..')'")
    $source = $source.Substring(0, $source.IndexOf('$timer = New-Object Windows.Threading.DispatcherTimer'))
    $copy = Join-Path $temp 'overlay.ps1'
    [IO.File]::WriteAllText($copy, $source, (New-Object Text.UTF8Encoding($true)))
    . $copy
    function Set-PokemonSprite { }   # niente download nella prova
    # Una Poké Ball finta già in cache: niente rete.
    $dot = [Windows.Shapes.Ellipse]::new(); $dot.Width = 30; $dot.Height = 30; $dot.Fill = 'Red'
    $dot.Measure([Windows.Size]::new(30, 30)); $dot.Arrange([Windows.Rect]::new(0, 0, 30, 30))
    $render = [Windows.Media.Imaging.RenderTargetBitmap]::new(30, 30, 96, 96, [Windows.Media.PixelFormats]::Pbgra32); $render.Render($dot)
    $encoder = [Windows.Media.Imaging.PngBitmapEncoder]::new(); $encoder.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($render))
    $file = [IO.File]::Create((Join-Path $spriteCachePath 'item-poke-ball.png')); $encoder.Save($file); $file.Dispose()

    $appData = Join-Path $temp 'KaizoIronmonRunDesk'
    $runId = '1797353250-373000-1-1581840332'
    [IO.File]::WriteAllLines((Join-Path $appData 'run-history.jsonl'), @(
        '{"version":1,"kind":"run","runId":"old-run","ts":"2026-12-14T10:00:00Z","seed":"1"}',
        "{`"version`":1,`"kind`":`"run`",`"runId`":`"$runId`",`"ts`":`"2026-12-15T16:47:30Z`",`"seed`":`"2`"}"))
    [IO.File]::WriteAllLines((Join-Path $appData 'run-log.jsonl'), @(
        '{"version":1,"runId":"old-run","ts":"2026-12-14T10:01:00Z","frame":1,"kind":"item","text":"Oggetto della run vecchia"}',
        "{`"version`":1,`"runId`":`"$runId`",`"ts`":`"2026-12-15T16:47:31Z`",`"frame`":2,`"kind`":`"defeat`",`"text`":`"Sconfitto GASTRODON Lv 11 a PATTERN BUSH`"}",
        "{`"version`":1,`"runId`":`"$runId`",`"ts`":`"2026-12-15T16:47:32Z`",`"frame`":3,`"kind`":`"ko`",`"text`":`"SCEPTILE Lv 16 è esausto`"}"))

    function Write-Live($party, $over, $retry = '1') {
        $text = "version=1`nbridge=mGBA`nframe=1`nstatus=active`ndiagnostic=`nstarterpreview=`nrivalstarter=`nplayer=CLOYSTER,91,8,48,48,16,20,11,21,13,14,0,0,36,`nenemy=ARCHEOPS,567,8,51,51,15,21,22,9,19,3,0,0,94,`nbattleover=0`nenemyparty=$party`nrunover=$over`nretry=$retry`n"
        [IO.File]::WriteAllText($livePath, $text)
        Update-Overlay
    }

    # Barra senza messaggi diagnostici anche quando non c'è ancora un Pokémon giocatore.
    [IO.File]::WriteAllText($livePath, "version=1`nbridge=mGBA`nframe=1`nstatus=active_no_player`nplayer=`nenemy=`nenemyparty=`nrunover=0`n")
    Update-Overlay
    if ($controls.BridgeHint.Visibility -ne 'Collapsed' -or $controls.OpponentParty.Visibility -ne 'Visible' -or $controls.OpponentNone.Visibility -ne 'Visible') { throw 'No player should show a neutral opponent bar' }
    [IO.File]::WriteAllText($livePath, "version=1`nbridge=mGBA`nframe=1`nstatus=active_no_player`nplayer=`nenemy=x`nenemyparty=wild`nrunover=0`n")
    Update-Overlay
    if ($controls.OpponentWild.Visibility -ne 'Visible' -or $controls.OpponentNone.Visibility -ne 'Collapsed') { throw 'Wild opponent should show without player' }
    [IO.File]::WriteAllText($livePath, "version=1`nbridge=mGBA`nframe=1`nstatus=active_no_player`nplayer=`nenemy=x`nenemyparty=trainer:1,0`nrunover=0`n")
    Update-Overlay
    if (@($controls.OpponentBalls.Children).Count -ne 2 -or $controls.OpponentNone.Visibility -ne 'Collapsed') { throw 'Trainer balls should show without player' }
    [IO.File]::WriteAllText($livePath, "version=1`nbridge=mGBA`nframe=1`nstatus=active_no_player`nplayer=`nenemy=`nenemyparty=`nrunover=0`n")
    Update-Overlay
    if ($controls.OpponentNone.Visibility -ne 'Visible' -or @($controls.OpponentBalls.Children).Count -ne 0) { throw 'Opponent should be cleared after battle' }

    [IO.File]::WriteAllText($livePath, "version=1`nbridge=mGBA`nframe=1`nstatus=read_error`nerror=memoria non leggibile`nplayer=`nenemy=`nenemyparty=trainer:1`nrunover=0`n")
    Update-Overlay
    if ($controls.OpponentNone.Visibility -ne 'Visible' -or $controls.LastUpdate.Text -notlike '*memoria non leggibile*' -or $controls.BridgeHint.Visibility -ne 'Collapsed') { throw 'Read errors should remain visible below, with a neutral bar' }

    Write-Live 'trainer:1,0,1' 0
    if ($controls.OpponentParty.Visibility -ne 'Visible' -or $controls.BridgeHint.Visibility -ne 'Collapsed') { throw 'Opponent row not shown in place of the bridge text' }
    $balls = @($controls.OpponentBalls.Children)
    if ($balls.Count -ne 3 -or $balls[0] -isnot [Windows.Controls.Image]) { throw "Expected 3 Poké Ball images, got $($balls.Count)" }
    if ($null -ne $balls[0].OpacityMask -or $null -eq $balls[1].OpacityMask -or $balls[1].Source -isnot [Windows.Media.Imaging.FormatConvertedBitmap]) { throw 'The fainted ball is not the gray one' }
    if ($controls.OpponentWild.Visibility -ne 'Collapsed') { throw 'Wild text shown in a trainer battle' }
    # File letto mentre il bridge lo riscrive (solo le prime righe): resta tutto com'era, niente scritta del bridge per un attimo.
    [IO.File]::WriteAllText($livePath, "version=1`nbridge=mGBA`nframe=2`n")
    Update-Overlay
    if ($controls.OpponentParty.Visibility -ne 'Visible' -or $controls.BridgeHint.Visibility -ne 'Collapsed') { throw 'A half-written live file showed the bridge text for a moment' }
    # Troncato subito dopo enemy=: le tre Poké Ball restano.
    [IO.File]::WriteAllText($livePath, "version=1`nbridge=mGBA`nframe=3`nstatus=active`ndiagnostic=`nstarterpreview=`nrivalstarter=`nplayer=CLOYSTER,91,8,48,48,16,20,11,21,13,14,0,0,36,`nenemy=ARCHEOPS,567,8,51,51,15,21,22,9,19,3,0,0,94,`n")
    Update-Overlay
    if (@($controls.OpponentBalls.Children).Count -ne 3) { throw 'The balls vanished on a file cut before enemyparty' }
    Write-Live 'trainer:1' 0
    if (@($controls.OpponentBalls.Children).Count -ne 1) { throw 'A single opponent needs one ball' }
    Write-Live 'wild' 0
    if (@($controls.OpponentBalls.Children).Count -ne 0 -or $controls.OpponentWild.Visibility -ne 'Visible') { throw 'Wild battle should show Wild Pokémon instead of balls' }
    if ($script:trackerExtras.ActiveView -ne 'tracker') { throw 'FINE RUN opened before the run was over' }

    # Default ON: one request for the KO even when the file is read repeatedly.
    if (-not $runEndState.AutoStartOver) { throw 'Automatic restart must default to ON' }
    Write-Live 'wild' 1
    if (-not (Test-Path -LiteralPath $resetRequestPath)) { throw 'KO did not request automatic restart' }
    Remove-Item -LiteralPath $resetRequestPath
    Write-Live 'wild' 1
    if (Test-Path -LiteralPath $resetRequestPath) { throw 'Repeated runover sent a second reset' }
    [IO.File]::WriteAllText($livePath, "version=1`nstatus=active`nplayer=x`nenemy=x`n")
    Update-Overlay
    Write-Live 'wild' 1
    if (Test-Path -LiteralPath $resetRequestPath) { throw 'Truncated frame rearmed automatic reset' }
    Write-Live 'wild' 0
    Write-Live 'wild' 1
    if (-not (Test-Path -LiteralPath $resetRequestPath)) { throw 'A later KO did not request restart' }
    Remove-Item -LiteralPath $resetRequestPath
    Write-Live 'wild' 0
    Show-TrackerExtrasView -State $script:trackerExtras -Key 'runEnd'
    $auto = $script:trackerExtras.Content.Child.Children[1].Children[0].Children[1]
    if (-not $auto.IsChecked) { throw 'Automatic restart checkbox is not on' }
    $auto.IsChecked = $false
    $auto.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
    if ($runEndState.AutoStartOver -or (Read-TrackerAutoStartOver $autoStartOverPath)) { throw 'Disabled preference did not persist' }
    # Reload preference as a fresh tracker process would, including ON again.
    if (Read-TrackerAutoStartOver $autoStartOverPath) { throw 'OFF lost after reload' }
    Save-TrackerAutoStartOver $autoStartOverPath $true
    if (-not (Read-TrackerAutoStartOver $autoStartOverPath)) { throw 'ON lost after reload' }
    Save-TrackerAutoStartOver $autoStartOverPath $false
    Show-TrackerExtrasView -State $script:trackerExtras -Key 'tracker'

    Write-Live 'wild' 1
    if (Test-Path -LiteralPath $resetRequestPath) { throw 'Disabled automatic restart sent a request' }
    if ($script:trackerExtras.ActiveView -ne 'runEnd') { throw 'FINE RUN did not open by itself at the end of the run' }
    $root = $script:trackerExtras.Content.Child
    $menu = $root.Children[1].Children[0]
    $logPanel = $root.Children[1].Children[0 + 1]
    if ($menu.Children[0].Text -ne 'Run totali: 2') { throw "Wrong run count: $($menu.Children[0].Text)" }
    $restart, $retry, $save, $viewLog, $status = $menu.Children[2], $menu.Children[3], $menu.Children[4], $menu.Children[5], $menu.Children[6]
    if (-not $retry.IsEnabled) { throw 'Retry disabled although the bridge has a saved battle' }
    $click = { param($button) $button.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent)) }

    & $click $viewLog
    if ($logPanel.Visibility -ne 'Visible' -or $menu.Visibility -ne 'Collapsed') { throw 'View log did not open' }
    $logLines = @($logPanel.Children[1].Content.Children | ForEach-Object { $_.Text })
    if ($logLines.Count -ne 2 -or $logLines[0] -notlike '*Sconfitto GASTRODON*' -or $logLines[1] -notlike '*SCEPTILE Lv 16 è esausto') { throw "Wrong log lines: $($logLines -join ' | ')" }
    & $click $logPanel.Children[0].Children[0]
    if ($menu.Visibility -ne 'Visible') { throw 'The back button did not return to the menu' }
    $learned = Format-TrackerRunEvent 'learn' @('SCEPTILE', 'TACKLE', 'POUND') 'testo vecchio'
    if ($learned -ne 'SCEPTILE impara AZIONE al posto di BOTTA') { throw "Log line not in Italian: $learned" }
    $global:TrackerLanguage = 'en'
    $defeat = Format-TrackerRunEvent 'defeat' @('GASTRODON', '15', 'ROUTE 3', 'SCEPTILE', '30', '41', 'TACKLE|20|35;POUND|5|35') ''
    $global:TrackerLanguage = 'it'
    if ($defeat -ne 'Defeated GASTRODON Lv 15 at ROUTE 3. SCEPTILE: HP 30/41, PP TACKLE 20/35, POUND 5/35') { throw "Log line not in English: $defeat" }

    & $click $save
    $saved = @(Get-ChildItem -LiteralPath (Join-Path $appData 'tentativi-salvati') -Filter 'tentativo-2-*.txt')
    if ($saved.Count -ne 1) { throw "Attempt not saved: $($status.Text)" }
    $savedText = [IO.File]::ReadAllText($saved[0].FullName)
    if ($savedText -notlike '*Pokémon sconfitti: 1*' -or $savedText -notlike '*Sconfitto GASTRODON*' -or $savedText -like '*run vecchia*') { throw "Wrong saved file: $savedText" }

    # Chiuso a mano, poi una lettura a metà e di nuovo runover=1: il pannello non deve riaprirsi da solo.
    Show-TrackerExtrasView -State $script:trackerExtras -Key 'tracker'
    [IO.File]::WriteAllText($livePath, "version=1`nbridge=mGBA`nframe=2`n")
    Update-Overlay
    Write-Live 'wild' 1
    if ($script:trackerExtras.ActiveView -ne 'tracker') { throw 'FINE RUN reopened after a half-written live file' }
    Show-TrackerExtrasView -State $script:trackerExtras -Key 'runEnd'
    $menu = $script:trackerExtras.Content.Child.Children[1].Children[0]
    $retry = $menu.Children[3]
    & $click $retry
    if (-not (Test-Path -LiteralPath (Join-Path $appData 'retry-request.txt')) -or $script:trackerExtras.ActiveView -ne 'tracker') { throw 'Retry did not send the request and close the panel' }
    # Riaperto a mano con la run ancora finita ma senza stato salvato: Riprova spento.
    Write-Live 'wild' 1 0
    Show-TrackerExtrasView -State $script:trackerExtras -Key 'runEnd'
    if ($script:trackerExtras.Content.Child.Children[1].Children[0].Children[3].IsEnabled) { throw 'Retry enabled without a saved battle' }
    & $click $script:trackerExtras.Content.Child.Children[1].Children[0].Children[2]
    if (-not (Test-Path -LiteralPath $resetRequestPath)) { throw 'Restart did not send the reset request' }
    # A failed write must expose RUN END with an explanation and not loop.
    Remove-Item -LiteralPath $resetRequestPath -ErrorAction SilentlyContinue
    Write-Live 'wild' 0
    $runEndState.AutoStartOver = $true
    $correctPath = $resetRequestPath
    $resetRequestPath = Join-Path $temp 'missing-directory\reset-request.txt'
    Show-TrackerExtrasView -State $script:trackerExtras -Key 'tracker'
    Write-Live 'wild' 1
    if ($script:trackerExtras.ActiveView -ne 'runEnd') { throw 'Failed reset did not expose RUN END' }
    if ($script:trackerExtras.Content.Child.Children[1].Children[0].Children[6].Text -notlike '*non riuscito*') { throw 'Failed reset was not explained' }
    $resetRequestPath = $correctPath
    Write-Live 'wild' 1
    if (Test-Path -LiteralPath $resetRequestPath) { throw 'A failed write retried on the same KO' }
    Write-Output 'Opponent Poké Balls, FINE RUN opening by itself, run count, View log, save, retry and restart OK'
} finally {
    Remove-Item -LiteralPath $temp -Recurse -Force -ErrorAction SilentlyContinue
}
