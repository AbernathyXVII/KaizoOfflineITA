# Local, user-maintained collections for the tracker. Nothing is sent to
# StartAB and no data is written to the game or emulator.
function Read-TrackerCollectionStore {
    param([string]$Path)
    $result = @{ Version = 1; Pokedex = @{}; Eggs = @(); ReadOnly = $false; Error = '' }
    if (-not (Test-Path -LiteralPath $Path)) { return $result }
    try {
        $raw = Get-Content -LiteralPath $Path -Raw -Encoding UTF8 -ErrorAction Stop
        $data = $raw | ConvertFrom-Json -ErrorAction Stop
        if ($null -eq $data -or [int]$data.Version -ne 1 -or $null -eq $data.Pokedex -or $null -eq $data.Eggs) { throw 'Formato non riconosciuto' }
        foreach ($prop in @($data.Pokedex.PSObject.Properties)) {
            if ($prop.Name -match '^\d{1,4}$' -and $prop.Value -eq $true) { $result.Pokedex[$prop.Name] = $true }
        }
        $validEggs = [System.Collections.Generic.List[object]]::new()
        foreach ($egg in @($data.Eggs)) {
            $id = [guid]::Empty
            $quantity = 0
            if (-not [guid]::TryParse([string]$egg.Id, [ref]$id) -or
                [string]::IsNullOrWhiteSpace([string]$egg.Name) -or
                [string]$egg.Category -notin @('Normale','Speciale','Extra','Fusione') -or
                -not [int]::TryParse([string]$egg.Quantity, [ref]$quantity) -or $quantity -lt 0 -or $quantity -gt 9999) { throw 'Voce uovo non valida' }
            $validEggs.Add([pscustomobject]@{ Id = $id.ToString(); Name = [string]$egg.Name; Category = [string]$egg.Category; Notes = [string]$egg.Notes; Quantity = $quantity })
        }
        $result.Eggs = @($validEggs.ToArray())
    } catch {
        $result.ReadOnly = $true
        $result.Error = L 'Il file delle collezioni locali non è leggibile: nessun dato verrà sovrascritto.' 'The local collections file cannot be read: no data will be overwritten.'
    }
    return $result
}

function Save-TrackerCollectionStore {
    param([hashtable]$Store, [string]$Path)
    if ($Store.ReadOnly) { throw $Store.Error }
    $directory = Split-Path -Parent $Path
    if (-not (Test-Path -LiteralPath $directory)) { [void](New-Item -ItemType Directory -Path $directory -Force) }
    $tempPath = Join-Path $directory ('.collections-' + [guid]::NewGuid().ToString('N') + '.tmp')
    $backupPath = Join-Path $directory ('.collections-' + [guid]::NewGuid().ToString('N') + '.bak')
    try {
        $payload = @{ Version = 1; Pokedex = $Store.Pokedex; Eggs = @($Store.Eggs) } | ConvertTo-Json -Depth 8
        [IO.File]::WriteAllText($tempPath, $payload, [Text.UTF8Encoding]::new($false))
        if ([IO.File]::Exists($Path)) { [IO.File]::Replace($tempPath, $Path, $backupPath) }
        else { [IO.File]::Move($tempPath, $Path) }
    } finally {
        if ([IO.File]::Exists($tempPath)) { [IO.File]::Delete($tempPath) }
        if ([IO.File]::Exists($backupPath)) { [IO.File]::Delete($backupPath) }
    }
}

function Set-TrackerPokedexMark {
    param([hashtable]$Store, [string]$Path, [int]$SpeciesId, [bool]$Marked)
    if ($SpeciesId -lt 1 -or $SpeciesId -gt 1572 -or $SpeciesId -eq 1435) { throw 'Specie non valida' }
    if ($Store.ReadOnly) { throw $Store.Error }
    $key = [string]$SpeciesId
    $had = $Store.Pokedex.ContainsKey($key)
    if ($had -eq $Marked) { return }
    if ($Marked) { $Store.Pokedex[$key] = $true } else { $Store.Pokedex.Remove($key) }
    try { Save-TrackerCollectionStore -Store $Store -Path $Path }
    catch { if ($had) { $Store.Pokedex[$key] = $true } else { $Store.Pokedex.Remove($key) }; throw }
}

function Set-TrackerCollectionEgg {
    param([hashtable]$Store, [string]$Path, [string]$Id, [string]$Name, [string]$Category, [string]$Notes)
    if ($Store.ReadOnly) { throw $Store.Error }
    $Name = $Name.Trim()
    if ($Name.Length -lt 1 -or $Name.Length -gt 80 -or $Category -notin @('Normale','Speciale','Extra','Fusione') -or $Notes.Length -gt 2000) { throw (L 'Inserisci un nome valido e una categoria.' 'Enter a valid name and a category.') }
    $prior = @($Store.Eggs)
    if ([string]::IsNullOrWhiteSpace($Id)) {
        $Id = [guid]::NewGuid().ToString()
        $record = [pscustomobject]@{ Id = $Id; Name = $Name; Category = $Category; Notes = $Notes; Quantity = 0 }
        $Store.Eggs = @($prior) + @($record)
    } else {
        $found = @($prior | Where-Object { $_.Id -eq $Id })
        if ($found.Count -ne 1) { throw (L 'Uovo non trovato' 'Egg not found') }
        $replacement = [pscustomobject]@{ Id = $Id; Name = $Name; Category = $Category; Notes = $Notes; Quantity = [int]$found[0].Quantity }
        $Store.Eggs = @($prior | ForEach-Object { if ($_.Id -eq $Id) { $replacement } else { $_ } })
    }
    try { Save-TrackerCollectionStore -Store $Store -Path $Path }
    catch { $Store.Eggs = $prior; throw }
    return $Id
}

function New-TrackerCollectionText {
    param([string]$Text, [int]$Size = 13, [string]$Color = '#D4E5FF')
    $label = [Windows.Controls.TextBlock]::new()
    $label.Text = $Text; $label.FontSize = $Size; $label.TextWrapping = 'Wrap'
    $label.Foreground = [Windows.Media.BrushConverter]::new().ConvertFromString($Color)
    $label.Margin = [Windows.Thickness]::new(0, 0, 0, 7)
    return $label
}

function New-TrackerCollectionButton {
    param([string]$Text)
    $button = [Windows.Controls.Button]::new()
    $button.Content = $Text; $button.Margin = [Windows.Thickness]::new(0, 4, 6, 4)
    return $button
}

# Il bridge è l'unico scrittore; il tracker rilegge il diario locale. Una
# riga ancora in scrittura non viene interpretata fino al suo newline finale.
function Read-TrackerPokedexEvents {
    param([string]$Path)
    $result = @{}
    if (-not [IO.File]::Exists($Path)) { return ,$result }
    $stream = $null
    try {
        $stream = [IO.File]::Open($Path, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
        $reader = [IO.StreamReader]::new($stream, [Text.Encoding]::UTF8, $true)
        $text = $reader.ReadToEnd()
        $lines = $text -split "`n"
        for ($i = 0; $i -lt $lines.Count - 1; $i++) {
            try {
                if ([string]::IsNullOrWhiteSpace($lines[$i])) { continue }
                $event = $lines[$i] | ConvertFrom-Json -ErrorAction Stop
                $id = 0; $version = 0
                if (-not [int]::TryParse([string]$event.version, [ref]$version) -or $version -ne 1 -or
                    [string]$event.kind -notin @('seen','caught') -or
                    -not [int]::TryParse([string]$event.speciesId, [ref]$id) -or $id -lt 1 -or $id -gt 1572 -or $id -eq 1435 -or
                    $event.shiny -isnot [bool]) { continue }
                $key = [string]$id
                if (-not $result.ContainsKey($key)) { $result[$key] = @{ Seen=$false; Caught=$false; ShinySeen=$false; ShinyCaught=$false } }
                $record = $result[$key]
                $record.Seen = $true
                if ($event.kind -eq 'caught') { $record.Caught = $true }
                if ($event.shiny) {
                    $record.ShinySeen = $true
                    if ($event.kind -eq 'caught') { $record.ShinyCaught = $true }
                }
            } catch { continue }
        }
    } finally { if ($stream) { $stream.Dispose() } }
    return ,$result
}

function New-TrackerPokedexView {
    param([hashtable]$Store, [string]$Path, [object[]]$Species, [string]$EventsPath = '')
    $root = [Windows.Controls.DockPanel]::new()
    $top = [Windows.Controls.StackPanel]::new()
    [Windows.Controls.DockPanel]::SetDock($top, 'Top')
    [void]$top.Children.Add((New-TrackerCollectionText (L 'POKÉDEX · LOCALE' 'POKÉDEX · LOCAL') 16 '#FFCF4A'))
    [void]$top.Children.Add((New-TrackerCollectionText (L 'Visti e catturati/ottenuti sono registrati in locale. Gli shiny richiedono una lettura verificata. La casella è un segno manuale separato.' 'Seen and caught/obtained Pokémon are recorded locally. Shiny entries require a verified reading. The checkbox is a separate manual mark.') 12))
    if ($Store.Error) { [void]$top.Children.Add((New-TrackerCollectionText $Store.Error 12 '#FF9D69')) }
    $search = [Windows.Controls.TextBox]::new(); $search.ToolTip = L 'Cerca un nome o un ID della ROM' 'Search for a name or a ROM ID'; $search.Margin = [Windows.Thickness]::new(0, 2, 0, 5)
    [void]$top.Children.Add($search)
    $filter = [Windows.Controls.CheckBox]::new(); $filter.Content = L 'Mostra solo i registrati' 'Show recorded only'; $filter.Margin = [Windows.Thickness]::new(0, 3, 0, 5); $filter.Foreground = [Windows.Media.BrushConverter]::new().ConvertFromString('#D4E5FF')
    [void]$top.Children.Add($filter)
    $counter = New-TrackerCollectionText '' 12
    [void]$top.Children.Add($counter)
    $status = New-TrackerCollectionText '' 12 '#FF9D69'
    [void]$top.Children.Add($status)
    [void]$root.Children.Add($top)
    $list = [Windows.Controls.ListBox]::new(); $list.Background = [Windows.Media.Brushes]::Transparent; $list.BorderThickness = [Windows.Thickness]::new(0); $list.IsEnabled = -not $Store.ReadOnly
    [Windows.Controls.VirtualizingStackPanel]::SetIsVirtualizing($list, $true)
    $factory = [Windows.FrameworkElementFactory]::new([Windows.Controls.CheckBox])
    $factory.SetBinding([Windows.Controls.ContentControl]::ContentProperty, [Windows.Data.Binding]::new('Label'))
    $factory.SetBinding([Windows.Controls.Primitives.ToggleButton]::IsCheckedProperty, [Windows.Data.Binding]::new('Marked'))
    $factory.SetValue([Windows.Controls.Control]::ForegroundProperty, [Windows.Media.BrushConverter]::new().ConvertFromString('#D4E5FF'))
    $factory.SetValue([Windows.FrameworkElement]::MarginProperty, [Windows.Thickness]::new(3))
    $template = [Windows.DataTemplate]::new(); $template.VisualTree = $factory; $list.ItemTemplate = $template
    $guard = @{ Busy = $false }
    $logic = @{ Refresh = $null; Counts = $null; Observed = @{}; EventError = $false }
    $updateCounter = {
        $caughtCount = @($logic.Observed.Values | Where-Object { $_.Caught }).Count
        $shinyCount = @($logic.Observed.Values | Where-Object { $_.ShinySeen }).Count
        $counter.Text = (L 'Visti' 'Seen') + ": $($logic.Observed.Count)  ·  " + (L 'Catturati/ottenuti' 'Caught/obtained') + ": $caughtCount  ·  Shiny: $shinyCount  ·  " + (L 'Manuali' 'Manual') + ": $($Store.Pokedex.Count)"
    }.GetNewClosure()
    $logic.Counts = $updateCounter
    $handler = [Windows.RoutedEventHandler]{
        param($sender, $eventArgs)
        if ($guard.Busy) { return }
        $box = $eventArgs.OriginalSource
        if ($box -isnot [Windows.Controls.CheckBox] -or $null -eq $box.DataContext) { return }
        $entry = $box.DataContext
        if ($entry.PSObject.Properties.Name -notcontains 'SpeciesId') { return }
        try { Set-TrackerPokedexMark -Store $Store -Path $Path -SpeciesId ([int]$entry.SpeciesId) -Marked ([bool]$box.IsChecked); $status.Text = '' }
        catch {
            $status.Text = $_.Exception.Message
            $guard.Busy = $true
            try { $box.IsChecked = $Store.Pokedex.ContainsKey([string]$entry.SpeciesId) } finally { $guard.Busy = $false }
            return
        }
        if ($logic.Counts) { & $logic.Counts }
        if ($filter.IsChecked -and -not $box.IsChecked -and $logic.Refresh) { & $logic.Refresh }
    }.GetNewClosure()
    $list.AddHandler([Windows.Controls.Primitives.ToggleButton]::CheckedEvent, $handler)
    $list.AddHandler([Windows.Controls.Primitives.ToggleButton]::UncheckedEvent, $handler)
    $refresh = {
        $query = $search.Text.Trim()
        $observed = $logic.Observed
        try {
            if ($EventsPath) { $observed = Read-TrackerPokedexEvents $EventsPath }
            if ($logic.EventError) { $status.Text = ''; $logic.EventError = $false }
        } catch {
            $logic.EventError = $true
            $status.Text = L 'Impossibile leggere il diario Pokédex; restano i dati precedenti.' 'Unable to read the Pokédex journal; keeping the previous data.'
        }
        $logic.Observed = $observed
        $rows = foreach ($mon in $Species) {
            $key = [string]$mon.id; $marked = $Store.Pokedex.ContainsKey($key)
            $record = $observed[$key]
            if ($filter.IsChecked -and -not $marked -and -not $record) { continue }
            if ($query -and [string]$mon.name -notlike "*$query*" -and $key -notlike "*$query*") { continue }
            $labels = [Collections.Generic.List[string]]::new()
            if ($marked) { $labels.Add((L 'manuale' 'manual')) }
            if ($record -and $record.Seen) { $labels.Add((L 'visto' 'seen')) }
            if ($record -and $record.Caught) { $labels.Add((L 'catturato/ottenuto' 'caught/obtained')) }
            if ($record -and $record.ShinySeen) { $labels.Add((L 'shiny visto' 'shiny seen')) }
            if ($record -and $record.ShinyCaught) { $labels.Add((L 'shiny catturato/ottenuto' 'shiny caught/obtained')) }
            $detail = if ($labels.Count) { '  ·  ' + ($labels -join ' · ') } else { '' }
            [pscustomobject]@{ SpeciesId = [int]$mon.id; Label = "$($mon.name)  ·  $(L 'ID ROM' 'ROM ID') $key$detail"; Marked = $marked }
        }
        $list.ItemsSource = @($rows)
        & $updateCounter
    }.GetNewClosure()
    $logic.Refresh = $refresh
    $search.Add_TextChanged({ & $refresh }.GetNewClosure())
    $filter.Add_Checked({ & $refresh }.GetNewClosure()); $filter.Add_Unchecked({ & $refresh }.GetNewClosure())
    [void]$root.Children.Add($list)
    & $refresh
    if ($EventsPath) {
        $watch = @{ Stamp = if ([IO.File]::Exists($EventsPath)) { [IO.File]::GetLastWriteTimeUtc($EventsPath).Ticks } else { 0 } }
        $timer = [Windows.Threading.DispatcherTimer]::new(); $timer.Interval = [TimeSpan]::FromSeconds(2)
        $timer.Add_Tick({
            $stamp = if ([IO.File]::Exists($EventsPath)) { [IO.File]::GetLastWriteTimeUtc($EventsPath).Ticks } else { 0 }
            if ($watch.Stamp -ne $stamp) { $watch.Stamp = $stamp; & $refresh }
        }.GetNewClosure())
        $root.Add_Unloaded({ $timer.Stop() }.GetNewClosure())
        $timer.Start()
    }
    return $root
}

function New-TrackerEggCatalogView {
    param([hashtable]$Store, [string]$Path)
    $root = [Windows.Controls.DockPanel]::new(); $top = [Windows.Controls.StackPanel]::new()
    [Windows.Controls.DockPanel]::SetDock($top, 'Top')
    [void]$top.Children.Add((New-TrackerCollectionText (L 'UOVA · CATALOGO MANUALE' 'EGGS · MANUAL CATALOGUE') 16 '#FFCF4A'))
    [void]$top.Children.Add((New-TrackerCollectionText (L 'Inserisci nomi e descrizioni che conosci. Il catalogo di StartAB cambia online e non è sincronizzato.' "Enter the names and descriptions you know. StartAB's catalogue changes online and is not synced.") 12))
    if ($Store.Error) { [void]$top.Children.Add((New-TrackerCollectionText $Store.Error 12 '#FF9D69')) }
    [void]$root.Children.Add($top)
    $grid = [Windows.Controls.Grid]::new()
    [void]$grid.ColumnDefinitions.Add([Windows.Controls.ColumnDefinition]::new()); [void]$grid.ColumnDefinitions.Add([Windows.Controls.ColumnDefinition]::new())
    $list = [Windows.Controls.ListBox]::new(); $list.DisplayMemberPath = 'Display'; $list.Margin = [Windows.Thickness]::new(0, 0, 8, 0)
    [void]$grid.Children.Add($list)
    $form = [Windows.Controls.StackPanel]::new(); [Windows.Controls.Grid]::SetColumn($form, 1)
    [void]$form.Children.Add((New-TrackerCollectionText (L 'Nome' 'Name') 12))
    $nameBox = [Windows.Controls.TextBox]::new(); [void]$form.Children.Add($nameBox)
    [void]$form.Children.Add((New-TrackerCollectionText (L 'Categoria' 'Category') 12))
    $categoryNames = [ordered]@{ Normale = (L 'Normale' 'Normal'); Speciale = (L 'Speciale' 'Special'); Extra = 'Extra'; Fusione = (L 'Fusione' 'Fusion') }
    $category = [Windows.Controls.ComboBox]::new(); $category.DisplayMemberPath = 'Label'; $category.SelectedValuePath = 'Value'
    $category.ItemsSource = @($categoryNames.Keys | ForEach-Object { [pscustomobject]@{ Value = $_; Label = $categoryNames[$_] } }); $category.SelectedIndex = 0; [void]$form.Children.Add($category)
    [void]$form.Children.Add((New-TrackerCollectionText (L 'Descrizione e possibili Pokémon (opzionale)' 'Description and possible Pokémon (optional)') 12))
    $notes = [Windows.Controls.TextBox]::new(); $notes.AcceptsReturn = $true; $notes.TextWrapping = 'Wrap'; $notes.MinHeight = 75; [void]$form.Children.Add($notes)
    $actions = [Windows.Controls.StackPanel]::new(); $actions.Orientation = 'Horizontal'
    $newButton = New-TrackerCollectionButton (L 'Nuovo' 'New'); $saveButton = New-TrackerCollectionButton (L 'Salva' 'Save'); $saveButton.IsEnabled = -not $Store.ReadOnly
    [void]$actions.Children.Add($newButton); [void]$actions.Children.Add($saveButton); [void]$form.Children.Add($actions)
    $status = New-TrackerCollectionText '' 12 '#FF9D69'; [void]$form.Children.Add($status); [void]$grid.Children.Add($form); [void]$root.Children.Add($grid)
    $refresh = {
        $list.ItemsSource = @($Store.Eggs | Sort-Object Name | ForEach-Object { [pscustomobject]@{ Id = $_.Id; Display = "$($_.Name)  ·  $($categoryNames[[string]$_.Category])" } })
    }.GetNewClosure()
    $list.Add_SelectionChanged({
        if ($null -eq $list.SelectedItem) { return }
        $entry = @($Store.Eggs | Where-Object { $_.Id -eq $list.SelectedItem.Id })
        if ($entry.Count -ne 1) { return }
        $nameBox.Text = [string]$entry[0].Name; $category.SelectedValue = [string]$entry[0].Category; $notes.Text = [string]$entry[0].Notes
    }.GetNewClosure())
    $newButton.Add_Click({ $list.SelectedItem = $null; $nameBox.Text = ''; $category.SelectedIndex = 0; $notes.Text = ''; $status.Text = '' }.GetNewClosure())
    $saveButton.Add_Click({
        try {
            $id = if ($null -ne $list.SelectedItem) { [string]$list.SelectedItem.Id } else { '' }
            $savedId = Set-TrackerCollectionEgg -Store $Store -Path $Path -Id $id -Name $nameBox.Text -Category ([string]$category.SelectedValue) -Notes $notes.Text
            & $refresh; $list.SelectedItem = @($list.ItemsSource | Where-Object { $_.Id -eq $savedId }) | Select-Object -First 1
            $status.Text = L 'Salvato localmente.' 'Saved locally.'
        } catch { $status.Text = $_.Exception.Message }
    }.GetNewClosure())
    & $refresh
    return $root
}

function Register-TrackerCollections {
    param([object]$State, [string]$DataDirectory = $PSScriptRoot, [string]$StorePath = '')
    if ([string]::IsNullOrWhiteSpace($StorePath)) { $StorePath = Join-Path $env:LOCALAPPDATA 'KaizoIronmonRunDesk\tracker-collections.json' }
    $catalog = Get-Content -LiteralPath (Join-Path $DataDirectory 'TrackerCollectionsSpecies.json') -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json
    $species = @($catalog.species)
    if ($species.Count -lt 1000) { throw 'Catalogo specie incompleto.' }
    $store = Read-TrackerCollectionStore -Path $StorePath
    $eventsPath = Join-Path (Split-Path -Parent $StorePath) 'pokedex-events.jsonl'
    Register-TrackerExtrasProvider -State $State -Key 'pokedex' -Provider { param($State) New-TrackerPokedexView -Store $store -Path $StorePath -Species $species -EventsPath $eventsPath }.GetNewClosure()
    Register-TrackerExtrasProvider -State $State -Key 'eggs' -Provider { param($State) New-TrackerEggCatalogView -Store $store -Path $StorePath }.GetNewClosure()
}
