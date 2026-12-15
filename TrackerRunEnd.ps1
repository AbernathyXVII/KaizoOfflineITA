# Pannello FINE RUN: run totali, ricomincia da capo, riprova la lotta, salva il tentativo e View log.
# Il diario è run-log.jsonl, scritto dal bridge: una riga {version:1,runId,ts,frame,kind,text} per evento.

function Read-TrackerRunLog {
    param([Parameter(Mandatory)][string]$Path, [string]$RunId)
    if ([string]::IsNullOrWhiteSpace($RunId) -or -not [IO.File]::Exists($Path)) { return @() }
    $events = [Collections.Generic.List[object]]::new()
    $stream = [IO.File]::Open($Path, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
    try {
        $reader = [IO.StreamReader]::new($stream, [Text.Encoding]::UTF8, $true)
        while ($null -ne ($line = $reader.ReadLine())) {
            # Filtro veloce prima del JSON: il file contiene tutte le run.
            if (-not $line.Contains($RunId)) { continue }
            try { $event = $line | ConvertFrom-Json -ErrorAction Stop } catch { continue }
            if ([int]$event.version -ne 1 -or [string]$event.runId -ne $RunId) { continue }
            $date = [DateTimeOffset]::MinValue
            $when = if ([DateTimeOffset]::TryParse([string]$event.ts, [ref]$date)) { $date.ToLocalTime().ToString('HH:mm:ss') } else { '' }
            $events.Add([pscustomobject]@{ When = $when; Kind = [string]$event.kind; Text = [string]$event.text })
        }
    } finally { $stream.Dispose() }
    return $events.ToArray()
}

function Get-TrackerRunStats([object[]]$Events) {
    $stats = [ordered]@{}
    foreach ($pair in @(@('battle','Lotte'),@('defeat','Pokémon sconfitti'),@('move','Mosse usate'),@('enemy_move','Mosse subite'),
        @('level','Livelli saliti'),@('learn','Mosse imparate'),@('evolve','Evoluzioni'),@('capture','Catture'),@('item','Oggetti trovati'),@('retry','Lotte riprovate'))) {
        $stats[$pair[1]] = @($Events | Where-Object { $_.Kind -eq $pair[0] }).Count
    }
    return $stats
}

function Save-TrackerRunAttempt {
    param([Parameter(Mandatory)][string]$Directory, [int]$Attempt, $Run, [object[]]$Events)
    New-Item -ItemType Directory -Force -Path $Directory | Out-Null
    $lines = [Collections.Generic.List[string]]::new()
    $lines.Add("Tentativo $Attempt")
    if ($Run) { $lines.Add("Iniziato: $($Run.Started) · Starter: $($Run.Starter) · Esito: $($Run.Outcome)") }
    $lines.Add('')
    $lines.Add('STATISTICHE')
    foreach ($entry in (Get-TrackerRunStats $Events).GetEnumerator()) { $lines.Add("$($entry.Key): $($entry.Value)") }
    $lines.Add('')
    $lines.Add('LOG')
    foreach ($event in $Events) { $lines.Add("$($event.When)  $($event.Text)") }
    $path = Join-Path $Directory ("tentativo-$Attempt-" + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.txt')
    [IO.File]::WriteAllLines($path, $lines, [Text.UTF8Encoding]::new($true))
    return $path
}

function New-TrackerRunEndView {
    param([Parameter(Mandatory)]$State, [Parameter(Mandatory)][string]$HistoryPath, [Parameter(Mandatory)][string]$LogPath,
        [Parameter(Mandatory)][string]$SaveDirectory, [Parameter(Mandatory)][string]$ResetRequestPath, [Parameter(Mandatory)][string]$RetryRequestPath,
        [bool]$RunOver, [bool]$CanRetry)
    $runs = @((Read-TrackerHistoryViewData -Path $HistoryPath).Runs)
    $run = if ($runs.Count) { $runs[0] } else { $null }
    $events = if ($run) { @(Read-TrackerRunLog -Path $LogPath -RunId $run.RunId) } else { @() }
    $root = New-TrackerExtrasRoot 'FINE RUN' $(if ($RunOver) { 'Il tuo Pokémon è esausto.' } else { 'La run è ancora in corso.' })
    $body = [Windows.Controls.Grid]::new()
    [void]$root.Children.Add($body)

    $menu = [Windows.Controls.StackPanel]::new()
    $count = New-TrackerExtrasText "Run totali: $($runs.Count)" 18 '#D8F46B'
    $count.FontWeight = [Windows.FontWeights]::Bold
    $count.Margin = [Windows.Thickness]::new(0,0,0,12)
    [void]$menu.Children.Add($count)
    $status = New-TrackerExtrasText '' 11 '#FFCF4A'
    $newButton = {
        param([string]$Text, [string]$Tip)
        $button = [Windows.Controls.Button]::new()
        $button.Content = $Text
        $button.ToolTip = $Tip
        $button.Width = 240
        $button.HorizontalAlignment = [Windows.HorizontalAlignment]::Left
        $button.HorizontalContentAlignment = [Windows.HorizontalAlignment]::Left
        $button.Padding = [Windows.Thickness]::new(12,6,12,6)
        $button.Margin = [Windows.Thickness]::new(0,0,0,6)
        [void]$menu.Children.Add($button)
        $button
    }
    $restart = & $newButton 'Ricomincia da capo' 'Nuova run: resetta il gioco'
    $retry = & $newButton 'Riprova la lotta' 'Torna all''inizio della lotta persa, nella stessa run'
    $save = & $newButton 'Salva questo tentativo' "Statistiche e log in un file di testo in $SaveDirectory"
    $viewLog = & $newButton 'View log' 'Tutto quello che è successo in questa run'
    if (-not ($RunOver -and $CanRetry)) {
        $retry.IsEnabled = $false
        $retry.ToolTip = if ($RunOver) { 'Nessuno stato salvato all''inizio di questa lotta: lo script è stato caricato a lotta iniziata.' } else { 'Disponibile dopo un KO.' }
    }
    $status.Margin = [Windows.Thickness]::new(0,6,0,0)
    [void]$menu.Children.Add($status)
    [void]$body.Children.Add($menu)

    $logPanel = [Windows.Controls.DockPanel]::new()
    $logPanel.Visibility = [Windows.Visibility]::Collapsed
    $logHeader = [Windows.Controls.StackPanel]::new()
    $logHeader.Orientation = [Windows.Controls.Orientation]::Horizontal
    $logHeader.Margin = [Windows.Thickness]::new(0,0,0,8)
    $back = [Windows.Controls.Button]::new()
    $back.Content = '←'
    $back.ToolTip = 'Indietro'
    $back.FontSize = 16
    $back.Padding = [Windows.Thickness]::new(10,0,10,2)
    $back.Margin = [Windows.Thickness]::new(0,0,10,0)
    [void]$logHeader.Children.Add($back)
    $logTitle = New-TrackerExtrasText "View log · $($events.Count) eventi" 14 '#D8F46B'
    $logTitle.VerticalAlignment = [Windows.VerticalAlignment]::Center
    [void]$logHeader.Children.Add($logTitle)
    [Windows.Controls.DockPanel]::SetDock($logHeader, [Windows.Controls.Dock]::Top)
    [void]$logPanel.Children.Add($logHeader)
    $scroll = [Windows.Controls.ScrollViewer]::new()
    $scroll.VerticalScrollBarVisibility = [Windows.Controls.ScrollBarVisibility]::Auto
    $lines = [Windows.Controls.StackPanel]::new()
    if ($events.Count -eq 0) { [void]$lines.Children.Add((New-TrackerExtrasText 'Nessun evento registrato in questa run.' 12 '#91A0B7')) }
    foreach ($event in $events) {
        $color = switch ($event.Kind) { 'defeat' {'#D8F46B'} 'ko' {'#FF9D69'} 'over' {'#FF9D69'} 'item' {'#FFCF4A'} 'learn' {'#7DEBDB'} 'level' {'#7DEBDB'} 'evolve' {'#7DEBDB'} 'capture' {'#7DEBDB'} default {'#D4E5FF'} }
        $text = New-TrackerExtrasText "$($event.When)  $($event.Text)" 12 $color
        $text.Margin = [Windows.Thickness]::new(0,0,0,2)
        [void]$lines.Children.Add($text)
    }
    $scroll.Content = $lines
    [void]$logPanel.Children.Add($scroll)
    [void]$body.Children.Add($logPanel)

    $restart.Add_Click(({
        try {
            "requested=$([DateTime]::UtcNow.ToString('o'))" | Set-Content -LiteralPath $ResetRequestPath -Encoding ASCII
            Show-TrackerExtrasView -State $State -Key 'tracker'
        } catch { $status.Text = 'Impossibile inviare la richiesta al bridge.' }
    }).GetNewClosure())
    $retry.Add_Click(({
        try {
            "requested=$([DateTime]::UtcNow.ToString('o'))" | Set-Content -LiteralPath $RetryRequestPath -Encoding ASCII
            Show-TrackerExtrasView -State $State -Key 'tracker'
        } catch { $status.Text = 'Impossibile inviare la richiesta al bridge.' }
    }).GetNewClosure())
    $save.Add_Click(({
        try {
            $path = Save-TrackerRunAttempt -Directory $SaveDirectory -Attempt $runs.Count -Run $run -Events $events
            $status.Text = "Salvato: $path"
        } catch { $status.Text = "Salvataggio non riuscito: $($_.Exception.Message)" }
    }).GetNewClosure())
    $viewLog.Add_Click(({ $menu.Visibility = 'Collapsed'; $logPanel.Visibility = 'Visible'; $scroll.ScrollToEnd() }).GetNewClosure())
    $back.Add_Click(({ $logPanel.Visibility = 'Collapsed'; $menu.Visibility = 'Visible' }).GetNewClosure())
    return $root
}
