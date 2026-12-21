# Standalone offensive type coverage panel for LiveOverlay.ps1.
# No ROM, emulator, or snapshot writes. The parent supplies the existing type
# chart and Get-MoveEffectiveness implementation; unknown moves stay unknown.

function ConvertTo-CoverageMoves {
    param([string]$SnapshotMoves, [hashtable]$TypeByKey, [hashtable]$CategoryByKey,
          [hashtable]$CategoryNames, [int]$UserItem = -1, [string]$UserTypes = '')
    $result = [System.Collections.Generic.List[object]]::new()
    foreach ($raw in @($SnapshotMoves -split ';')) {
        if ([string]::IsNullOrWhiteSpace($raw)) { continue }
        $parts = $raw -split ':', 5
        if ($parts.Count -lt 4) { continue }
        $id = 0
        if (-not [int]::TryParse($parts[0], [ref]$id) -or $id -le 0) { continue }
        $name = [string]$parts[3]
        $key = ($name -replace '[^A-Za-z0-9]', '').ToUpperInvariant() -replace '^VISEGRIP$', 'VICEGRIP'
        $category = [string]$CategoryNames[[string]$CategoryByKey[$key]]
        # A known status move does not cause damage. Unknown categories are
        # retained as unknown so the panel cannot claim complete coverage.
        if ($category -eq 'Status') { continue }
        $result.Add([pscustomobject]@{
            Id = $id; Name = $name; Key = $key; Type = [string]$TypeByKey[$key]
            Category = $category; UserItem = $UserItem; UserTypes = $UserTypes
        })
    }
    return $result.ToArray()
}

function Get-CoverageAgainstTypes {
    param([string]$DefenderTypes, [object[]]$Moves = @(), [string[]]$ManualTypes = @(),
          [hashtable]$TypeMatchups, [scriptblock]$ResolveEffectiveness)
    if ($null -eq $TypeMatchups -or $null -eq $ResolveEffectiveness) { throw 'Coverage requires the existing type chart and move resolver.' }
    $defenders = @($DefenderTypes -split '\|' | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Select-Object -Unique)
    if ($defenders.Count -lt 1 -or $defenders.Count -gt 2 -or @($defenders | Where-Object { -not $TypeMatchups.ContainsKey($_) }).Count -gt 0) { return $null }
    $manual = @($ManualTypes | Where-Object { $TypeMatchups.ContainsKey($_) } | Select-Object -Unique)
        $best = $null; $uncertain = $false
        foreach ($type in $manual) {
            $match = $TypeMatchups[$type]
            $factor = 1.0
            foreach ($defender in $defenders) {
                $factor *= if ($defender -in ($match[2] -split ' ')) { 0.0 } elseif ($defender -in ($match[0] -split ' ')) { 2.0 } elseif ($defender -in ($match[1] -split ' ')) { 0.5 } else { 1.0 }
            }
            if ($null -eq $best -or $factor -gt $best) { $best = $factor }
        }
        foreach ($move in @($Moves)) {
            if ($null -eq $move) { continue }
            $raw = & $ResolveEffectiveness $move ($defenders -join '|')
            if ([string]$raw -notmatch '^\(x(\d+(?:\.\d+)?)\)$') { $uncertain = $true; continue }
            $value = [double]::Parse($Matches[1], [System.Globalization.CultureInfo]::InvariantCulture)
            if ($value -lt 0 -or $value -gt 16) { $uncertain = $true; continue }
            if ($null -eq $best -or $value -gt $best) { $best = $value }
        }
        $text = if ($null -eq $best) { '—' } else { 'x' + $best.ToString('0.##', [System.Globalization.CultureInfo]::InvariantCulture) }
    return [pscustomobject]@{ Type = ($defenders -join '|'); Multiplier = $best; Display = $text; Uncertain = $uncertain }
}

function Get-CoverageReport {
    param([object[]]$Moves = @(), [string[]]$ManualTypes = @(),
          [hashtable]$TypeMatchups, [scriptblock]$ResolveEffectiveness)
    $orderedTypes = @('Normal','Fire','Water','Electric','Grass','Ice','Fighting','Poison',
        'Ground','Flying','Psychic','Bug','Rock','Ghost','Dragon','Dark','Steel','Fairy')
    $rows = [System.Collections.Generic.List[object]]::new()
    foreach ($defender in $orderedTypes) {
        $rows.Add((Get-CoverageAgainstTypes -DefenderTypes $defender -Moves $Moves -ManualTypes $ManualTypes -TypeMatchups $TypeMatchups -ResolveEffectiveness $ResolveEffectiveness))
    }
    return $rows.ToArray()
}

function Get-CoverageSpecies {
    param([hashtable]$PokemonTypeByKey, [object[]]$Moves = @(), [string[]]$ManualTypes = @(),
          [hashtable]$TypeMatchups, [scriptblock]$ResolveEffectiveness)
    $rows = [System.Collections.Generic.List[object]]::new()
    $calculated = @{}
    if ($null -eq $PokemonTypeByKey) { return $rows.ToArray() }
    foreach ($key in @($PokemonTypeByKey.Keys | Sort-Object)) {
        $types = [string]$PokemonTypeByKey[$key]
        if (-not $calculated.ContainsKey($types)) {
            $calculated[$types] = Get-CoverageAgainstTypes -DefenderTypes $types -Moves $Moves -ManualTypes $ManualTypes -TypeMatchups $TypeMatchups -ResolveEffectiveness $ResolveEffectiveness
        }
        $coverage = $calculated[$types]
        if ($null -eq $coverage) { continue }
        $suffix = if ($coverage.Uncertain -and $null -ne $coverage.Multiplier) { '+' } elseif ($coverage.Uncertain) { '?' } else { '' }
        $rows.Add([pscustomobject]@{ Name = [string]$key; Types = $types; Multiplier = $coverage.Multiplier;
            Display = $coverage.Display; Uncertain = $coverage.Uncertain;
            Label = "$key   $(($types -split '\|' | ForEach-Object { Get-TrackerTypeName $_ }) -join ' / ')   $($coverage.Display)$suffix" })
    }
    return $rows.ToArray()
}

function New-CoveragePanel {
    param([hashtable]$TypeMatchups, [scriptblock]$ResolveEffectiveness, [hashtable]$PokemonTypeByKey = @{})
    if ($null -eq $TypeMatchups -or $null -eq $ResolveEffectiveness) { throw 'Type chart and resolver are required.' }
    $state = [pscustomobject]@{ Element = $null; Moves = @(); TypeMatchups = $TypeMatchups;
        ResolveEffectiveness = $ResolveEffectiveness; Checks = @{}; Rows = @{}; Note = $null;
        PokemonTypeByKey = $PokemonTypeByKey; SpeciesCache = @(); SpeciesCacheKey = $null; SpeciesFilterKey = $null;
        ShowSpecies = $null; SpeciesList = $null; SpeciesSearch = $null; SpeciesCount = $null }
    $root = [System.Windows.Controls.DockPanel]::new()
    $root.LastChildFill = $true
    $header = [System.Windows.Controls.StackPanel]::new()
    [System.Windows.Controls.DockPanel]::SetDock($header, [System.Windows.Controls.Dock]::Top)
    $title = [System.Windows.Controls.TextBlock]::new()
    $title.Text = L 'COPERTURA' 'COVERAGE'; $title.FontWeight = 'Bold'; $title.FontSize = 16; $title.Foreground = '#FFCF4A'
    $header.Children.Add($title) | Out-Null
    $description = [System.Windows.Controls.TextBlock]::new()
    $description.Text = L 'Tipi offensivi delle mosse; aggiungi a mano altri tipi.' 'Offensive move types; select additional types manually.'
    $description.TextWrapping = 'Wrap'; $description.Foreground = '#B9C6DE'; $description.Margin = '0,3,0,6'
    $header.Children.Add($description) | Out-Null
    $manualGrid = [System.Windows.Controls.WrapPanel]::new()
    foreach ($type in @('Normal','Fire','Water','Electric','Grass','Ice','Fighting','Poison','Ground','Flying','Psychic','Bug','Rock','Ghost','Dragon','Dark','Steel','Fairy')) {
        $check = [System.Windows.Controls.CheckBox]::new()
        $check.Content = Get-TrackerTypeName $type; $check.Foreground = '#D4E5FF'; $check.Width = 92; $check.Margin = '0,1,3,1'
        $state.Checks[$type] = $check; $manualGrid.Children.Add($check) | Out-Null
    }
    $header.Children.Add($manualGrid) | Out-Null
    $clear = [System.Windows.Controls.Button]::new(); $clear.Content = L 'Togli i tipi scelti a mano' 'Clear manual types'; $clear.HorizontalAlignment = 'Left'; $clear.Margin = '0,5,0,5'
    $header.Children.Add($clear) | Out-Null
    $state.Note = [System.Windows.Controls.TextBlock]::new()
    $state.Note.Foreground = '#91A0B7'; $state.Note.FontSize = 11; $state.Note.TextWrapping = 'Wrap'; $state.Note.Margin = '0,0,0,5'
    $header.Children.Add($state.Note) | Out-Null
    $root.Children.Add($header) | Out-Null
    $body = [System.Windows.Controls.Grid]::new()
    $leftCol = [System.Windows.Controls.ColumnDefinition]::new(); $leftCol.Width = '1*'; $body.ColumnDefinitions.Add($leftCol)
    $rightCol = [System.Windows.Controls.ColumnDefinition]::new(); $rightCol.Width = '1*'; $body.ColumnDefinitions.Add($rightCol)
    $scroll = [System.Windows.Controls.ScrollViewer]::new(); $scroll.VerticalScrollBarVisibility = 'Auto'
    $results = [System.Windows.Controls.Primitives.UniformGrid]::new(); $results.Columns = 3
    foreach ($type in @('Normal','Fire','Water','Electric','Grass','Ice','Fighting','Poison','Ground','Flying','Psychic','Bug','Rock','Ghost','Dragon','Dark','Steel','Fairy')) {
        $cell = [System.Windows.Controls.TextBlock]::new(); $cell.Text = "$(Get-TrackerTypeName $type)  —"; $cell.Foreground = '#D4E5FF'; $cell.Margin = '0,3,6,3'
        $state.Rows[$type] = $cell; $results.Children.Add($cell) | Out-Null
    }
    $scroll.Content = $results; [System.Windows.Controls.Grid]::SetColumn($scroll, 0); $body.Children.Add($scroll) | Out-Null
    $speciesPanel = [System.Windows.Controls.DockPanel]::new(); $speciesPanel.Margin = '10,0,0,0'
    [System.Windows.Controls.Grid]::SetColumn($speciesPanel, 1)
    $speciesHeader = [System.Windows.Controls.StackPanel]::new(); [System.Windows.Controls.DockPanel]::SetDock($speciesHeader, [System.Windows.Controls.Dock]::Top)
    $state.ShowSpecies = [System.Windows.Controls.CheckBox]::new(); $state.ShowSpecies.Content = L 'Mostra i Pokémon (tipi di riferimento)' 'Show Pokémon (reference types)'; $state.ShowSpecies.Foreground = '#D4E5FF'
    $speciesHeader.Children.Add($state.ShowSpecies) | Out-Null
    $hint = [System.Windows.Controls.TextBlock]::new(); $hint.Text = L 'I tipi di riferimento possono essere diversi da quelli della ROM o della lotta.' 'Reference types may differ from the current ROM or battle.'; $hint.Foreground = '#91A0B7'; $hint.FontSize = 10; $hint.TextWrapping = 'Wrap'; $hint.Margin = '0,3,0,3'
    $speciesHeader.Children.Add($hint) | Out-Null
    $state.SpeciesSearch = [System.Windows.Controls.TextBox]::new(); $state.SpeciesSearch.ToolTip = L 'Filtra i Pokémon per nome' 'Filter Pokémon by name'; $state.SpeciesSearch.IsEnabled = $false
    $speciesHeader.Children.Add($state.SpeciesSearch) | Out-Null
    $state.SpeciesCount = [System.Windows.Controls.TextBlock]::new(); $state.SpeciesCount.Foreground = '#91A0B7'; $state.SpeciesCount.FontSize = 10; $state.SpeciesCount.Margin = '0,3,0,3'
    $speciesHeader.Children.Add($state.SpeciesCount) | Out-Null
    $speciesPanel.Children.Add($speciesHeader) | Out-Null
    $state.SpeciesList = [System.Windows.Controls.ListBox]::new(); $state.SpeciesList.SetResourceReference([System.Windows.Controls.Control]::BackgroundProperty, 'BgPanel'); $state.SpeciesList.Foreground = '#D4E5FF'
    [System.Windows.Controls.VirtualizingStackPanel]::SetIsVirtualizing($state.SpeciesList, $true)
    [System.Windows.Controls.ScrollViewer]::SetCanContentScroll($state.SpeciesList, $true)
    $speciesPanel.Children.Add($state.SpeciesList) | Out-Null
    $body.Children.Add($speciesPanel) | Out-Null; $root.Children.Add($body) | Out-Null
    $state.Element = $root
    # Event handlers close over the panel instance, so multiple panels do not
    # share selections. Snapshot updates use Update-CoveragePanel below.
    foreach ($check in $state.Checks.Values) {
        $handler = { Update-CoveragePanel -Panel $state }.GetNewClosure()
        $check.Add_Checked($handler); $check.Add_Unchecked($handler)
    }
    $clearHandler = { foreach ($check in $state.Checks.Values) { $check.IsChecked = $false } }.GetNewClosure()
    $clear.Add_Click($clearHandler)
    $speciesHandler = { Update-CoveragePanel -Panel $state }.GetNewClosure()
    $state.ShowSpecies.Add_Checked($speciesHandler); $state.ShowSpecies.Add_Unchecked($speciesHandler)
    $state.SpeciesSearch.Add_TextChanged($speciesHandler)
    Update-CoveragePanel -Panel $state
    return $state
}

function Update-CoveragePanel {
    param([Parameter(Mandatory=$true)]$Panel, [object[]]$Moves)
    if ($PSBoundParameters.ContainsKey('Moves')) { $Panel.Moves = @($Moves) }
    $selected = @($Panel.Checks.Keys | Where-Object { $Panel.Checks[$_].IsChecked -eq $true })
    $rows = @(Get-CoverageReport -Moves @($Panel.Moves) -ManualTypes $selected -TypeMatchups $Panel.TypeMatchups -ResolveEffectiveness $Panel.ResolveEffectiveness)
    foreach ($row in $rows) {
        $suffix = if ($row.Uncertain -and $null -ne $row.Multiplier) { '+' } else { '' }
        $Panel.Rows[$row.Type].Text = "$(Get-TrackerTypeName $row.Type)  $($row.Display)$suffix"
        $Panel.Rows[$row.Type].Foreground = if ($null -eq $row.Multiplier) { '#91A0B7' } elseif ($row.Multiplier -ge 2) { '#4CEB76' } elseif ($row.Multiplier -eq 0) { '#FF7777' } else { '#D4E5FF' }
    }
    $hasUnknown = @($rows | Where-Object { $_.Uncertain }).Count -gt 0
    $Panel.Note.Text = if ($hasUnknown) {
        L '+ vuol dire almeno questo moltiplicatore: alcuni effetti o tipi delle mosse non sono noti. Solo i tipi: abilità, strumenti e meteo non contano.' '+ means at least this multiplier; some move effects or types are unknown. Type-only: abilities, items and weather are not included.'
    } else {
        L 'Solo i tipi: abilità, strumenti e meteo non contano. Nessun valore vuol dire nessuna mossa offensiva nota né tipo scelto a mano.' 'Type-only: abilities, items and weather are not included. No value means no known damaging move or manual type.'
    }
    $Panel.SpeciesSearch.IsEnabled = ($Panel.ShowSpecies.IsChecked -eq $true)
    if ($Panel.ShowSpecies.IsChecked -ne $true) {
        $Panel.SpeciesList.ItemsSource = $null
        $Panel.SpeciesCount.Text = L 'Elenco dei Pokémon nascosto.' 'Pokémon list hidden.'
        $Panel.SpeciesFilterKey = $null
        return
    }
    # Snapshot polling runs often. Recalculate only when attacks or manually
    # selected types change, not on HP/PP refreshes or search text changes.
    $moveKeys = @($Panel.Moves | ForEach-Object { "$($_.Key):$($_.Type):$($_.Category):$($_.UserItem):$($_.UserTypes)" })
    $cacheKey = (@($selected | Sort-Object) -join ',') + ';' + ($moveKeys -join ',')
    if ($Panel.SpeciesCacheKey -ne $cacheKey) {
        $Panel.SpeciesCache = @(Get-CoverageSpecies -PokemonTypeByKey $Panel.PokemonTypeByKey -Moves @($Panel.Moves) -ManualTypes $selected -TypeMatchups $Panel.TypeMatchups -ResolveEffectiveness $Panel.ResolveEffectiveness)
        $Panel.SpeciesCacheKey = $cacheKey
    }
    $query = ($Panel.SpeciesSearch.Text -replace '[^A-Za-z0-9]', '').ToUpperInvariant()
    $filterKey = $cacheKey + '|' + $query
    if ($Panel.SpeciesFilterKey -eq $filterKey) { return }
    $visible = @($Panel.SpeciesCache | Where-Object { -not $query -or $_.Name.Contains($query) })
    $Panel.SpeciesList.ItemsSource = @($visible | ForEach-Object { $_.Label })
    $Panel.SpeciesCount.Text = "$($visible.Count) Pokémon · " + (L 'tipi di riferimento delle specie' 'reference species types')
    $Panel.SpeciesFilterKey = $filterKey
}
