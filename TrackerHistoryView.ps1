# Storico locale del tracker. Sola lettura dell'archivio JSON Lines:
# ogni riga ha {version:1,kind:run|starter|shiny|finish,runId,ts};
# starter usa name, shiny usa name/speciesId/personality/source;
# manual_shiny usa eventId, name, source=manual, origin e level opzionale,
# finish usa reason, run puo' includere seed/starter.
# API: New-TrackerHistoryView -Path <file> [-ShinyRateText <testo verificato>]
# La lettura non modifica l'archivio; l'inserimento manuale aggiunge solo
# una riga esplicita, senza modificare righe esistenti, collezioni o gioco.
function Read-TrackerHistoryViewData {
    param([Parameter(Mandatory)][string]$Path)
    $result=@{Runs=@(); Shinies=@(); Invalid=0; Error=''}
    if (-not [IO.File]::Exists($Path)) { return $result }
    $runs=@{}; $shinySeen=@{}; $shinies=[Collections.Generic.List[object]]::new()
    $stream=$null; $reader=$null
    try {
        $stream=[IO.File]::Open($Path,[IO.FileMode]::Open,[IO.FileAccess]::Read,[IO.FileShare]::ReadWrite)
        $reader=[IO.StreamReader]::new($stream,[Text.Encoding]::UTF8,$true)
        while (($line=$reader.ReadLine()) -ne $null) {
            if ([string]::IsNullOrWhiteSpace($line)) { continue }
            try {
                $event=$line | ConvertFrom-Json -ErrorAction Stop
                if ($null -eq $event -or [int]$event.version -ne 1) { throw 'Formato riga non supportato' }
                $kind=[string]$event.kind
                if (-not $kind) { $kind=[string]$event.type }
                $runId=[string]$event.runId
                if ($kind -notin @('run','starter','shiny','manual_shiny','finish') -or [string]::IsNullOrWhiteSpace($runId) -or $runId.Length -gt 160) { throw 'Evento non valido' }
                if ($kind -in @('shiny','manual_shiny') -and [string]::IsNullOrWhiteSpace([string]$event.name)) { throw 'Nome shiny assente' }
                $rawTime=[string]$event.ts
                if (-not $rawTime) { $rawTime=[string]$event.timestamp }
                $date=[DateTimeOffset]::MinValue
                $displayTime=if ([DateTimeOffset]::TryParse($rawTime,[ref]$date)) { $date.ToLocalTime().ToString('dd/MM/yyyy HH:mm:ss') } else { '—' }
                if (-not $runs.ContainsKey($runId)) {
                    $runs[$runId]=[pscustomobject]@{RunId=$runId;Started='—';StartedRaw='';Starter='—';Outcome=(L 'In corso' 'In progress');ShinyCount=0}
                }
                $run=$runs[$runId]
                switch ($kind) {
                    'run' {
                        if ($run.StartedRaw -eq '') { $run.Started=$displayTime; $run.StartedRaw=$rawTime }
                        if (-not [string]::IsNullOrWhiteSpace([string]$event.starter)) { $run.Starter=[string]$event.starter }
                    }
                    'starter' {
                        if (-not [string]::IsNullOrWhiteSpace([string]$event.name)) { $run.Starter=[string]$event.name }
                    }
                    'finish' {
                        $run.Outcome=switch ([string]$event.reason) {
                            'ko' {'KO'}
                            'reset' {'Reset'}
                            'new_run' {L 'Nuova run' 'New run'}
                            default {L 'Terminata' 'Ended'}
                        }
                    }
                    { $_ -in @('shiny','manual_shiny') } {
                        $name=[string]$event.name
                        if ([string]::IsNullOrWhiteSpace($name)) { throw 'Nome shiny assente' }
                        $manual=$kind -eq 'manual_shiny'
                        $source=if ($manual) { [string]$event.origin } else { [string]$event.source }
                        if ($source -notin @('player','enemy')) { $source='unknown' }
                        $personality=[string]$event.personality
                        $species=[string]$event.speciesId
                        # Manual entries have explicit IDs. For automatic
                        # entries, only a verified fingerprint deduplicates.
                        $eventId=[string]$event.eventId
                        if ($manual -and $eventId -notmatch '^[0-9a-fA-F-]{36}$') { throw 'ID manuale non valido' }
                        $key=if ($manual) { "manual|$eventId" } elseif ($personality) { "$runId|$personality" } else { "$runId|$source|$name|$rawTime|$line" }
                        if (-not $shinySeen.ContainsKey($key)) {
                            $shinySeen[$key]=$true
                            $origin=switch($source) {'enemy' {L 'Avversario' 'Opponent'} 'player' {L 'Tuo Pokémon' 'Your Pokémon'} default {L 'Origine non indicata' 'Origin not given'}}
                            if ($manual) { $origin += L ' · manuale' ' · manual' }
                            $species=[string]$event.speciesId
                            $level=[string]$event.level
                            if ($level -notmatch '^\d{1,3}$') { $level='—' }
                            $shinies.Add([pscustomobject]@{EventKey=$key;When=$displayTime;WhenRaw=$rawTime;Pokemon=$name;Level=$level;Origin=$origin;RunId=$runId;SpeciesId=$species})
                            $run.ShinyCount=[int]$run.ShinyCount+1
                        }
                    }
                }
            } catch { $result.Invalid++ }
        }
        $result.Runs=@($runs.Values | Sort-Object -Property StartedRaw -Descending)
        $result.Shinies=@($shinies.ToArray() | Sort-Object -Property WhenRaw -Descending)
    } catch { $result.Error=L 'Impossibile leggere lo storico locale.' 'Unable to read the local history.' }
    finally { if ($reader) {$reader.Dispose()} elseif ($stream) {$stream.Dispose()} }
    return $result
}

function Add-TrackerManualShiny {
    param([Parameter(Mandatory)][string]$Path,[Parameter(Mandatory)][string]$RunId,
          [Parameter(Mandatory)][string]$Name,[string]$Origin='unknown',[string]$Level='')
    $Name=$Name.Trim()
    if ($Name.Length -lt 1 -or $Name.Length -gt 80) { throw (L 'Inserisci un nome Pokémon valido (massimo 80 caratteri).' 'Enter a valid Pokémon name (80 characters at most).') }
    if ($Origin -notin @('enemy','player','unknown')) { throw (L 'Origine non valida.' 'Invalid origin.') }
    $num=0
    if ($Level -and (-not [int]::TryParse($Level,[ref]$num) -or $num -lt 1 -or $num -gt 100)) { throw (L 'Il livello deve essere compreso tra 1 e 100.' 'The level must be between 1 and 100.') }
    $existing=Read-TrackerHistoryViewData -Path $Path
    if ($existing.Error) { throw $existing.Error }
    if (@($existing.Runs | Where-Object { $_.RunId -ceq $RunId }).Count -ne 1) { throw (L 'Seleziona una run registrata.' 'Select a recorded run.') }
    $entry=[ordered]@{version=1;kind='manual_shiny';eventId=[guid]::NewGuid().ToString();runId=$RunId;ts=[DateTime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ssZ');name=$Name;source='manual';origin=$Origin}
    if ($Level) { $entry.level=$num }
    $json=$entry | ConvertTo-Json -Compress
    $directory=Split-Path -Parent $Path
    if (-not [IO.Directory]::Exists($directory)) { [void][IO.Directory]::CreateDirectory($directory) }
    $stream=$null
    try {
        # Deny other writers while appending; readers can continue safely.
        $stream=[IO.File]::Open($Path,[IO.FileMode]::OpenOrCreate,[IO.FileAccess]::ReadWrite,[IO.FileShare]::Read)
        $length=$stream.Length
        $prefix=''
        if ($length -gt 0) {
            [void]$stream.Seek(-1,[IO.SeekOrigin]::End)
            if ($stream.ReadByte() -ne 10) { $prefix="`n" }
        }
        [void]$stream.Seek(0,[IO.SeekOrigin]::End)
        $bytes=[Text.UTF8Encoding]::new($false).GetBytes($prefix+$json+"`n")
        $stream.Write($bytes,0,$bytes.Length)
        $stream.Flush($true)
    } finally { if ($stream) { $stream.Dispose() } }
}

# Le righe selezionate restano leggibili anche quando la lista perde il focus.
# Il tema Windows predefinito usa uno sfondo chiaro non adatto al testo chiaro.
function Set-TrackerHistoryRowStyle($List) {
    $xaml = @'
<Style xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
       xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
       TargetType="{x:Type ListViewItem}">
  <Setter Property="Foreground" Value="#F7F8FF"/>
  <Setter Property="Background" Value="Transparent"/>
  <Setter Property="Padding" Value="4,2"/>
  <Setter Property="HorizontalContentAlignment" Value="Stretch"/>
  <Setter Property="Template">
    <Setter.Value>
      <ControlTemplate TargetType="{x:Type ListViewItem}">
        <Border x:Name="RowBorder" Background="{TemplateBinding Background}" BorderThickness="0" Padding="{TemplateBinding Padding}" SnapsToDevicePixels="True">
          <GridViewRowPresenter Content="{TemplateBinding Content}" Columns="{Binding Path=View.Columns, RelativeSource={RelativeSource AncestorType={x:Type ListView}}}" VerticalAlignment="{TemplateBinding VerticalContentAlignment}" SnapsToDevicePixels="{TemplateBinding SnapsToDevicePixels}"/>
        </Border>
        <ControlTemplate.Triggers>
          <Trigger Property="IsMouseOver" Value="True"><Setter TargetName="RowBorder" Property="Background" Value="#233449"/></Trigger>
          <Trigger Property="IsSelected" Value="True"><Setter TargetName="RowBorder" Property="Background" Value="#304C6C"/><Setter Property="Foreground" Value="#FFFFFF"/></Trigger>
        </ControlTemplate.Triggers>
      </ControlTemplate>
    </Setter.Value>
  </Setter>
</Style>
'@
    $List.ItemContainerStyle = [Windows.Markup.XamlReader]::Parse($xaml)
}

function New-TrackerHistoryView {
    param([Parameter(Mandatory)][string]$Path,[string]$ShinyRateText='')
    $root=New-TrackerExtrasRoot (L 'STORICO RUN E SHINY' 'RUN AND SHINY HISTORY') (L 'Gli shiny verificati sono registrati automaticamente nella run corrente; puoi aggiungerne altri manualmente.' 'Verified shinies are recorded automatically for the current run; you can also add them manually.')
    $top=[Windows.Controls.StackPanel]::new()
    $top.Margin=[Windows.Thickness]::new(0,0,0,8)
    $rate=New-TrackerExtrasText ("Shiny rate: " + $(if ([string]::IsNullOrWhiteSpace($ShinyRateText)) {L 'Non verificato' 'Not verified'} else {$ShinyRateText})) 14 '#D8F46B'
    [void]$top.Children.Add($rate)
    $bar=[Windows.Controls.StackPanel]::new();$bar.Orientation=[Windows.Controls.Orientation]::Horizontal
    $refreshButton=[Windows.Controls.Button]::new();$refreshButton.Content=L 'Aggiorna' 'Refresh';$refreshButton.Padding=[Windows.Thickness]::new(10,4,10,4);$refreshButton.Margin=[Windows.Thickness]::new(0,2,12,2)
    [void]$bar.Children.Add($refreshButton)
    $summary=New-TrackerExtrasText '' 12 '#B9C6DE';$summary.VerticalAlignment=[Windows.VerticalAlignment]::Center
    [void]$bar.Children.Add($summary);[void]$top.Children.Add($bar)
    $status=New-TrackerExtrasText '' 11 '#FFCF4A';[void]$top.Children.Add($status)
    $manualLabel=New-TrackerExtrasText (L 'Aggiungi shiny manualmente' 'Add a shiny manually') 12 '#D8F46B';$manualLabel.Margin=[Windows.Thickness]::new(0,4,0,3);[void]$top.Children.Add($manualLabel)
    $form=[Windows.Controls.WrapPanel]::new()
    $runChoice=[Windows.Controls.ComboBox]::new();$runChoice.Width=185;$runChoice.DisplayMemberPath='Label';$runChoice.ToolTip=L 'Seleziona la run' 'Select the run';$runChoice.Margin=[Windows.Thickness]::new(0,0,6,4);[void]$form.Children.Add($runChoice)
    $monName=[Windows.Controls.TextBox]::new();$monName.Width=155;$monName.ToolTip=L 'Nome Pokémon' 'Pokémon name';$monName.Margin=[Windows.Thickness]::new(0,0,6,4);[void]$form.Children.Add($monName)
    $originChoice=[Windows.Controls.ComboBox]::new();$originChoice.Width=130;$originChoice.DisplayMemberPath='Label';$originChoice.ToolTip=L 'Dove è stato visto' 'Where it was seen';$originChoice.Margin=[Windows.Thickness]::new(0,0,6,4)
    $originChoice.ItemsSource=@([pscustomobject]@{Label=(L 'Avversario' 'Opponent');Value='enemy'},[pscustomobject]@{Label=(L 'Tuo Pokémon' 'Your Pokémon');Value='player'},[pscustomobject]@{Label=(L 'Non indicato' 'Not given');Value='unknown'});$originChoice.SelectedIndex=0;[void]$form.Children.Add($originChoice)
    $levelBox=[Windows.Controls.TextBox]::new();$levelBox.Width=65;$levelBox.ToolTip=L 'Livello facoltativo' 'Optional level';$levelBox.Margin=[Windows.Thickness]::new(0,0,6,4);[void]$form.Children.Add($levelBox)
    $addButton=[Windows.Controls.Button]::new();$addButton.Content=L 'Aggiungi' 'Add';$addButton.Padding=[Windows.Thickness]::new(10,4,10,4);$addButton.Margin=[Windows.Thickness]::new(0,0,0,4);[void]$form.Children.Add($addButton)
    [void]$top.Children.Add($form)
    $help=New-TrackerExtrasText (L 'Seleziona run, nome, origine e livello facoltativo. La voce sarà indicata come manuale.' 'Choose the run, name, origin and optional level. The entry will be marked as manual.') 10 '#91A0B7';[void]$top.Children.Add($help)
    [Windows.Controls.DockPanel]::SetDock($top,[Windows.Controls.Dock]::Top);[void]$root.Children.Add($top)
    $tabs=[Windows.Controls.TabControl]::new();$tabs.SetResourceReference([Windows.Controls.Control]::BackgroundProperty,'BgPanel')
    $runs=New-TrackerExtrasList @(@((L 'INIZIO' 'STARTED'),'Started',180),@('STARTER','Starter',200),@((L 'ESITO' 'OUTCOME'),'Outcome',150),@('SHINY','ShinyCount',80))
    $shiny=New-TrackerExtrasList @(@((L 'DATA' 'DATE'),'When',180),@('POKÉMON','Pokemon',200),@('LV.','Level',65),@((L 'CONTESTO' 'CONTEXT'),'Origin',140),@('RUN','RunId',180))
    Set-TrackerHistoryRowStyle $runs
    Set-TrackerHistoryRowStyle $shiny
    $runTab=[Windows.Controls.TabItem]::new();$runTab.Header='Run';$runTab.Content=$runs;[void]$tabs.Items.Add($runTab)
    $shinyTab=[Windows.Controls.TabItem]::new();$shinyTab.Header='Shiny';$shinyTab.Content=$shiny;[void]$tabs.Items.Add($shinyTab)
    [void]$root.Children.Add($tabs)
    $watch=@{Stamp=$null}
    $refresh={
        $stamp=if ([IO.File]::Exists($Path)) { [IO.File]::GetLastWriteTimeUtc($Path).Ticks } else { 0 }
        $snapshot=Read-TrackerHistoryViewData -Path $Path
        if ($snapshot.Error) { $watch.Stamp=$null; $status.Text=$snapshot.Error; return }
        $watch.Stamp=$stamp
        $selectedRunId=if ($runs.SelectedItem) { [string]$runs.SelectedItem.RunId } else { '' }
        $selectedShinyKey=if ($shiny.SelectedItem) { [string]$shiny.SelectedItem.EventKey } else { '' }
        $runs.ItemsSource=@($snapshot.Runs)
        $shiny.ItemsSource=@($snapshot.Shinies)
        if ($selectedRunId) { $runs.SelectedItem=@($snapshot.Runs | Where-Object { $_.RunId -ceq $selectedRunId } | Select-Object -First 1)[0] }
        if ($selectedShinyKey) { $shiny.SelectedItem=@($snapshot.Shinies | Where-Object { $_.EventKey -ceq $selectedShinyKey } | Select-Object -First 1)[0] }
        $previousId=if ($runChoice.SelectedItem) { [string]$runChoice.SelectedItem.Id } else { '' }
        $choices=@($snapshot.Runs | ForEach-Object { [pscustomobject]@{Id=$_.RunId;Label="$($_.Started) · $($_.Starter)"} })
        $runChoice.ItemsSource=$choices
        if ($previousId) { $runChoice.SelectedItem=@($choices | Where-Object { $_.Id -ceq $previousId } | Select-Object -First 1)[0] }
        if ($runChoice.SelectedIndex -lt 0 -and $choices.Count -gt 0) { $runChoice.SelectedIndex=0 }
        $addButton.IsEnabled=$choices.Count -gt 0 -and -not $snapshot.Error
        $summary.Text="$($choices.Count) " + (L 'run' $(if ($choices.Count -eq 1) {'run'} else {'runs'})) + "  ·  $(@($snapshot.Shinies).Count) " + (L 'shiny salvati (elenco non completo)' 'shinies saved (incomplete list)')
        $status.Text=if ($snapshot.Error) {$snapshot.Error} elseif ($snapshot.Invalid -gt 0) {"$($snapshot.Invalid) " + (L 'righe non leggibili ignorate; archivio non modificato.' 'unreadable lines skipped; archive not changed.')} elseif (@($snapshot.Runs).Count -eq 0) {L 'Non ci sono ancora run registrate.' 'No runs recorded yet.'} else {''}
    }.GetNewClosure()
    $refreshButton.Add_Click({ & $refresh }.GetNewClosure())
    $addButton.Add_Click({
        try {
            if (-not $runChoice.SelectedItem) { throw (L 'Seleziona una run registrata.' 'Select a recorded run.') }
            Add-TrackerManualShiny -Path $Path -RunId ([string]$runChoice.SelectedItem.Id) -Name $monName.Text -Origin ([string]$originChoice.SelectedItem.Value) -Level $levelBox.Text
            $monName.Text='';$levelBox.Text='';& $refresh
            $status.Text=L 'Shiny aggiunto manualmente allo storico.' 'Shiny added manually to the history.'
        } catch { $status.Text=$_.Exception.Message }
    }.GetNewClosure())
    $root.Tag=[pscustomobject]@{Runs=$runs;Shinies=$shiny;Summary=$summary;Status=$status;Rate=$rate;Refresh=$refresh;RefreshButton=$refreshButton;RunChoice=$runChoice;MonName=$monName;OriginChoice=$originChoice;LevelBox=$levelBox;AddButton=$addButton}
    & $refresh
    $timer=[Windows.Threading.DispatcherTimer]::new(); $timer.Interval=[TimeSpan]::FromSeconds(2)
    $timer.Add_Tick({
        $stamp=if ([IO.File]::Exists($Path)) { [IO.File]::GetLastWriteTimeUtc($Path).Ticks } else { 0 }
        if ($watch.Stamp -ne $stamp) { & $refresh }
    }.GetNewClosure())
    $root.Add_Loaded({ & $refresh; $timer.Start() }.GetNewClosure())
    $root.Add_Unloaded({ $timer.Stop() }.GetNewClosure())
    return $root
}
