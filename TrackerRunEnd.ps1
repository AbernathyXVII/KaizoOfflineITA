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
            $text = if ($null -ne $event.PSObject.Properties['args']) { Format-TrackerRunEvent ([string]$event.kind) @($event.args | ForEach-Object { [string]$_ }) ([string]$event.text) } else { [string]$event.text }
            $events.Add([pscustomobject]@{ When = $when; Kind = [string]$event.kind; Text = $text })
        }
    } finally { $stream.Dispose() }
    return $events.ToArray()
}

# Frase del diario nella lingua scelta, dai pezzi che il bridge scrive in args (nomi come nella ROM).
# Le righe scritte prima che ci fosse args restano col loro testo italiano.
function Format-TrackerRunEvent([string]$Kind, [string[]]$Parts, [string]$Text) {
    $p = @($Parts) + @('', '', '', '', '', '', '')
    $at = { param($place) if ($place) { (L ' a ' ' at ') + $place } else { '' } }
    $mon = { param($name, $level) "$name Lv $level" }
    $against = { param($name) if ($name) { (L ' contro ' ' against ') + $name } else { '' } }
    switch ($Kind) {
        'item' { return (L 'Oggetto trovato: ' 'Item found: ') + $(if ($p[0] -match '^oggetto #(\d+)$') { L $p[0] "item #$($Matches[1])" } else { Get-TrackerItemName $p[0] }) + $(if ([int]('0' + $p[1]) -gt 1) { " x$($p[1])" } else { '' }) + (& $at $p[2]) }
        'capture' { return (L 'Catturato ' 'Caught ') + $(if ($p[0]) { & $mon $p[0] $p[1] } else { L 'il Pokémon avversario' 'the opposing Pokémon' }) + (& $at $p[2]) }
        'battle_end' {
            switch ($p[0]) { '1' { return L 'Lotta vinta' 'Battle won' } '4' { return L 'Sei fuggito dalla lotta' 'You ran from the battle' } '6' { return L 'Il Pokémon selvatico è fuggito' 'The wild Pokémon fled' } }
            return $Text
        }
        'over' { return L 'Fine della run' 'Run over' }
        'retry' { return L "Lotta ripresa dall'inizio" 'Battle restarted from the beginning' }
        'ko' { return $(if ($p[0]) { & $mon $p[0] $p[1] } else { L 'Il tuo Pokémon' 'Your Pokémon' }) + (L ' è esausto' ' fainted') + $(if ($p[2]) { & $against (& $mon $p[2] $p[3]) } else { '' }) + (& $at $p[4]) }
        'battle' {
            $who = switch ($p[0]) { '1' { L 'Pokémon selvatico ' 'Wild Pokémon ' } '0' { L 'Lotta con un allenatore: ' 'Trainer battle: ' } default { L 'Lotta contro ' 'Battle against ' } }
            return $who + (& $mon $p[1] $p[2]) + (& $at $p[3])
        }
        'enemy' { return (L "L'avversario manda in campo " 'The opponent sends out ') + (& $mon $p[0] $p[1]) }
        'enemy_move' { return $p[0] + (L ' usa ' ' uses ') + (Get-TrackerMoveName $p[1]) + (& $against $p[2]) }
        'defeat' {
            $text = (L 'Sconfitto ' 'Defeated ') + (& $mon $p[0] $p[1]) + (& $at $p[2])
            if ($p[3]) {
                $pp = @($p[6] -split ';' | Where-Object { $_ } | ForEach-Object { $f = $_ -split '\|'; "$(Get-TrackerMoveName $f[0]) $($f[1])/$($f[2])" }) -join ', '
                $text += ". $($p[3]): " + (L 'PS' 'HP') + " $($p[4])/$($p[5]), PP $pp"
            }
            return $text
        }
        'mon' { return (L 'In campo il tuo ' 'Your Pokémon in battle: ') + (& $mon $p[0] $p[1]) }
        'evolve' { return $p[0] + (L ' si evolve in ' ' evolves into ') + $p[1] }
        'level' { return $p[0] + (L ' sale al livello ' ' grows to level ') + $p[1] }
        'learn' { return $p[0] + (L ' impara ' ' learns ') + (Get-TrackerMoveName $p[1]) + $(if ($p[2]) { (L ' al posto di ' ' in place of ') + (Get-TrackerMoveName $p[2]) } else { '' }) }
        'move' { return $p[0] + (L ' usa ' ' uses ') + (Get-TrackerMoveName $p[1]) + (& $against $p[2]) + " (PP $($p[3])/$($p[4]))" }
        'egg' {
            $egg = Get-TrackerEggName $p[1]
            $an = if ($egg -cmatch '^[AEI]') { 'an' } else { 'a' }   # "One Egg" si legge con la W: "a"
            if ($p[0] -eq 'full') {
                $box = switch ((Get-TrackerEggInfo $p[1]).Box) { 'special' { L 'speciali' 'special' } 'extra' { L 'extra' 'extra' } default { L 'normali' 'normal' } }
                return L "Hai trovato un $egg, ma le uova $box sono già $($p[2]): l'hai lasciato lì." "You found $an $egg, but you already have $($p[2]) $box eggs: you left it there."
            }
            return L "Hai trovato un $egg!" "You found $an $egg!"
        }
        'hatch' {
            $egg = Get-TrackerEggName $p[0]
            # Senza Pokémon: Trick e Draft fanno scegliere nel gioco.
            if (-not $p[1]) { return L "Hai schiuso l'${egg}: il resto si sceglie nel gioco." "You hatched the ${egg}: the rest is chosen in the game." }
            return L "Dall'$egg è nato $($p[1]) (Lv $($p[2]))!" "$($p[1]) (Lv $($p[2])) hatched from the $egg!"
        }
    }
    return $Text
}

function Get-TrackerRunStats([object[]]$Events) {
    $stats = [ordered]@{}
    foreach ($pair in @(@('battle',(L 'Lotte' 'Battles')),@('defeat',(L 'Pokémon sconfitti' 'Pokémon defeated')),@('move',(L 'Mosse usate' 'Moves used')),@('enemy_move',(L 'Mosse subite' 'Moves taken')),
        @('level',(L 'Livelli saliti' 'Levels gained')),@('learn',(L 'Mosse imparate' 'Moves learned')),@('evolve',(L 'Evoluzioni' 'Evolutions')),@('capture',(L 'Catture' 'Captures')),@('item',(L 'Oggetti trovati' 'Items found')),@('retry',(L 'Lotte riprovate' 'Battles retried')))) {
        $stats[$pair[1]] = @($Events | Where-Object { $_.Kind -eq $pair[0] }).Count
    }
    return $stats
}

function Save-TrackerRunAttempt {
    param([Parameter(Mandatory)][string]$Directory, [int]$Attempt, $Run, [object[]]$Events)
    New-Item -ItemType Directory -Force -Path $Directory | Out-Null
    $lines = [Collections.Generic.List[string]]::new()
    $lines.Add((L 'Tentativo' 'Attempt') + " $Attempt")
    if ($Run) { $lines.Add((L 'Iniziato' 'Started') + ": $($Run.Started) · Starter: $($Run.Starter) · " + (L 'Esito' 'Outcome') + ": $($Run.Outcome)") }
    $lines.Add('')
    $lines.Add((L 'STATISTICHE' 'STATISTICS'))
    foreach ($entry in (Get-TrackerRunStats $Events).GetEnumerator()) { $lines.Add("$($entry.Key): $($entry.Value)") }
    $lines.Add('')
    $lines.Add('LOG')
    foreach ($event in $Events) { $lines.Add("$($event.When)  $($event.Text)") }
    $path = Join-Path $Directory ("tentativo-$Attempt-" + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.txt')
    [IO.File]::WriteAllLines($path, $lines, [Text.UTF8Encoding]::new($true))
    return $path
}

# Preferenze on/off (riavvio automatico, auto-save), separate dalle impostazioni riscritte dal launcher.
# In assenza di una scelta esplicita sono attive.
function Read-TrackerSwitch([string]$Path) {
    try {
        if (-not [IO.File]::Exists($Path)) { return $true }
        $value = [IO.File]::ReadAllText($Path).Trim()
        if ($value -eq 'off') { return $false }
    } catch { }
    return $true
}

function Save-TrackerSwitch([string]$Path, [bool]$Enabled) {
    [IO.File]::WriteAllText($Path, $(if ($Enabled) { 'on' } else { 'off' }), [Text.Encoding]::ASCII)
}

# Una sola richiesta per ogni transizione a run conclusa; i frame ripetuti
# non devono generare un secondo reset dopo il consumo del file dal bridge.
function Invoke-TrackerAutoStartOver($RunEndState, [string]$ResetRequestPath) {
    if (-not $RunEndState.RunOver -or -not $RunEndState.AutoStartOver -or $RunEndState.AutoResetSent) { return $false }
    "requested=$([DateTime]::UtcNow.ToString('o'))" | Set-Content -LiteralPath $ResetRequestPath -Encoding ASCII -ErrorAction Stop
    $RunEndState.AutoResetSent = $true
    return $true
}

function New-TrackerRunEndView {
    param([Parameter(Mandatory)]$State, [Parameter(Mandatory)][string]$HistoryPath, [Parameter(Mandatory)][string]$LogPath,
        [Parameter(Mandatory)][string]$SaveDirectory, [Parameter(Mandatory)][string]$ResetRequestPath, [Parameter(Mandatory)][string]$RetryRequestPath,
        [bool]$RunOver, [bool]$CanRetry, [Parameter(Mandatory)]$RunEndState, [Parameter(Mandatory)][string]$AutoStartOverPath)
    $runs = @((Read-TrackerHistoryViewData -Path $HistoryPath).Runs)
    $run = if ($runs.Count) { $runs[0] } else { $null }
    $events = if ($run) { @(Read-TrackerRunLog -Path $LogPath -RunId $run.RunId) } else { @() }
    $root = New-TrackerExtrasRoot (L 'FINE RUN' 'RUN END') $(if ($RunOver) { L 'Il tuo Pokémon è esausto.' 'Your Pokémon fainted.' } else { L 'La run è ancora in corso.' 'The run is still going.' })
    $body = [Windows.Controls.Grid]::new()
    [void]$root.Children.Add($body)

    $menu = [Windows.Controls.StackPanel]::new()
    $count = New-TrackerExtrasText ((L 'Run totali:' 'Total runs:') + " $($runs.Count)") 18 '#D8F46B'
    $count.FontWeight = [Windows.FontWeights]::Bold
    $count.Margin = [Windows.Thickness]::new(0,0,0,12)
    [void]$menu.Children.Add($count)
    $status = New-TrackerExtrasText $(if ($RunEndState.AutoError) { L 'Riavvio automatico non riuscito: riprova qui.' 'Automatic restart failed: try again here.' } else { '' }) 11 '#FFCF4A'
    $autoStart = [Windows.Controls.CheckBox]::new()
    $autoStart.Content = L 'Ricomincia automaticamente dopo un KO' 'Automatically start over after a faint'
    $autoStart.Foreground = '#D4E5FF'
    $autoStart.Margin = [Windows.Thickness]::new(0,0,0,12)
    $autoStart.IsChecked = $RunEndState.AutoStartOver
    $autoStart.ToolTip = L 'Si applica alla prossima fine run e rimane salvato.' 'Applies to the next run end and remains saved.'
    [void]$menu.Children.Add($autoStart)
    $autoStart.Add_Click(({
        $enabled = $autoStart.IsChecked -eq $true
        try {
            Save-TrackerSwitch -Path $AutoStartOverPath -Enabled $enabled
            $RunEndState.AutoStartOver = $enabled
            $status.Text = ''
        } catch {
            $autoStart.IsChecked = $RunEndState.AutoStartOver
            $status.Text = L 'Impossibile salvare la preferenza.' 'Unable to save the preference.'
        }
    }).GetNewClosure())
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
    $restart = & $newButton (L 'Ricomincia da capo' 'Start over') (L 'Nuova run: resetta il gioco' 'New run: resets the game')
    $retry = & $newButton (L 'Riprova la lotta' 'Retry the battle') (L 'Torna all''inizio della lotta persa, nella stessa run' 'Back to the start of the lost battle, in the same run')
    $save = & $newButton (L 'Salva questo tentativo' 'Save this attempt') ((L 'Statistiche e log in un file di testo in' 'Statistics and log in a text file in') + " $SaveDirectory")
    $viewLog = & $newButton 'View log' (L 'Tutto quello che è successo in questa run' 'Everything that happened in this run')
    if (-not ($RunOver -and $CanRetry)) {
        $retry.IsEnabled = $false
        $retry.ToolTip = if ($RunOver) { L 'Nessuno stato salvato all''inizio di questa lotta: lo script è stato caricato a lotta iniziata.' 'No state saved at the start of this battle: the script was loaded after it began.' } else { L 'Disponibile dopo un KO.' 'Available after a faint.' }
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
    $back.ToolTip = L 'Indietro' 'Back'
    $back.FontSize = 16
    $back.Padding = [Windows.Thickness]::new(10,0,10,2)
    $back.Margin = [Windows.Thickness]::new(0,0,10,0)
    [void]$logHeader.Children.Add($back)
    $logTitle = New-TrackerExtrasText ("View log · $($events.Count) " + (L 'eventi' 'events')) 14 '#D8F46B'
    $logTitle.VerticalAlignment = [Windows.VerticalAlignment]::Center
    [void]$logHeader.Children.Add($logTitle)
    [Windows.Controls.DockPanel]::SetDock($logHeader, [Windows.Controls.Dock]::Top)
    [void]$logPanel.Children.Add($logHeader)
    $scroll = [Windows.Controls.ScrollViewer]::new()
    $scroll.VerticalScrollBarVisibility = [Windows.Controls.ScrollBarVisibility]::Auto
    $lines = [Windows.Controls.StackPanel]::new()
    if ($events.Count -eq 0) { [void]$lines.Children.Add((New-TrackerExtrasText (L 'Nessun evento registrato in questa run.' 'No events recorded in this run.') 12 '#91A0B7')) }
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
        } catch { $status.Text = L 'Impossibile inviare la richiesta al bridge.' 'Unable to send the request to the bridge.' }
    }).GetNewClosure())
    $retry.Add_Click(({
        try {
            "requested=$([DateTime]::UtcNow.ToString('o'))" | Set-Content -LiteralPath $RetryRequestPath -Encoding ASCII
            Show-TrackerExtrasView -State $State -Key 'tracker'
        } catch { $status.Text = L 'Impossibile inviare la richiesta al bridge.' 'Unable to send the request to the bridge.' }
    }).GetNewClosure())
    $save.Add_Click(({
        try {
            $path = Save-TrackerRunAttempt -Directory $SaveDirectory -Attempt $runs.Count -Run $run -Events $events
            $status.Text = (L 'Salvato:' 'Saved:') + " $path"
        } catch { $status.Text = (L 'Salvataggio non riuscito:' 'Saving failed:') + " $($_.Exception.Message)" }
    }).GetNewClosure())
    $viewLog.Add_Click(({ $menu.Visibility = 'Collapsed'; $logPanel.Visibility = 'Visible'; $scroll.ScrollToEnd() }).GetNewClosure())
    $back.Add_Click(({ $logPanel.Visibility = 'Collapsed'; $menu.Visibility = 'Visible' }).GetNewClosure())
    return $root
}
