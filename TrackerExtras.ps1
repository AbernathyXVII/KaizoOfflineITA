# Static catalogues and extensible navigation for the live overlay.
# Dot-source this file, call New-TrackerExtrasPanel, and place Navigation and
# Content in the existing window. Dynamic providers are disabled until the
# bridge or an explicitly local/manual implementation supplies them.

function New-TrackerExtrasBrush([string]$Color) {
    return [System.Windows.Media.SolidColorBrush]::new([System.Windows.Media.ColorConverter]::ConvertFromString($Color))
}

function New-TrackerExtrasText([string]$Text, [int]$Size = 14, [string]$Color = '#D4E5FF') {
    $item = [System.Windows.Controls.TextBlock]::new()
    $item.Text = $Text
    $item.FontSize = $Size
    $item.Foreground = New-TrackerExtrasBrush $Color
    $item.TextWrapping = [System.Windows.TextWrapping]::Wrap
    return $item
}

function New-TrackerExtrasRoot([string]$Title, [string]$Subtitle = '') {
    $root = [System.Windows.Controls.DockPanel]::new()
    $root.LastChildFill = $true
    $header = [System.Windows.Controls.StackPanel]::new()
    $header.Margin = [System.Windows.Thickness]::new(0,0,0,12)
    $heading = New-TrackerExtrasText $Title 20 '#FFCF4A'
    $heading.FontWeight = [System.Windows.FontWeights]::Bold
    [void]$header.Children.Add($heading)
    if ($Subtitle) {
        $sub = New-TrackerExtrasText $Subtitle 11 '#91A0B7'
        $sub.Margin = [System.Windows.Thickness]::new(0,4,0,0)
        [void]$header.Children.Add($sub)
    }
    [System.Windows.Controls.DockPanel]::SetDock($header, [System.Windows.Controls.Dock]::Top)
    [void]$root.Children.Add($header)
    return $root
}

function New-TrackerExtrasList([object[]]$Columns) {
    $list = [System.Windows.Controls.ListView]::new()
    $list.Background = New-TrackerExtrasBrush '#0B111C'
    $list.Foreground = New-TrackerExtrasBrush '#D4E5FF'
    $list.BorderBrush = New-TrackerExtrasBrush '#35445D'
    $list.FontSize = 13
    $grid = [System.Windows.Controls.GridView]::new()
    foreach ($column in $Columns) {
        $entry = [System.Windows.Controls.GridViewColumn]::new()
        $entry.Header = $column[0]
        $entry.Width = $column[2]
        $entry.DisplayMemberBinding = [System.Windows.Data.Binding]::new($column[1])
        [void]$grid.Columns.Add($entry)
    }
    $list.View = $grid
    return $list
}

function New-TrackerExtrasMegaView($State) {
    $root = New-TrackerExtrasRoot 'MEGAPIETRE' 'Catalogo StartAB: seleziona un PokéMarket o cerca un Pokémon. Disponibilità in partita da verificare.'
    $toolbar = [System.Windows.Controls.StackPanel]::new()
    $toolbar.Orientation = [System.Windows.Controls.Orientation]::Horizontal
    $toolbar.Margin = [System.Windows.Thickness]::new(0,0,0,10)
    $town = [System.Windows.Controls.ComboBox]::new()
    $town.Width = 210
    $town.Margin = [System.Windows.Thickness]::new(0,0,12,0)
    $town.DisplayMemberPath = 'Label'
    $labels = @{pewter='Plumbeopoli';cerulean='Celestopoli';vermilion='Aranciopoli';lavender='Lavandonia';saffron='Zafferanopoli'}
    $cities = @([pscustomobject]@{Label='Tutte le città';Id='';Items=@()}) + @($State.Data.mega | ForEach-Object {
        [pscustomobject]@{Label=$labels[[string]$_.id];Id=[string]$_.id;Items=@($_.items)}
    })
    $town.ItemsSource = $cities
    $town.SelectedIndex = 0
    [void]$toolbar.Children.Add($town)
    $search = [System.Windows.Controls.TextBox]::new()
    $search.Width = 280
    $search.ToolTip = 'Cerca un Pokémon o una Megapietra'
    [void]$toolbar.Children.Add($search)
    [System.Windows.Controls.DockPanel]::SetDock($toolbar, [System.Windows.Controls.Dock]::Top)
    [void]$root.Children.Add($toolbar)
    $list = New-TrackerExtrasList @(@('CITTÀ','City',180),@('POKÉMON','Pokemon',210),@('MEGAPIETRA','Stone',220))
    # Una linea sotto l'ultima megapietra di ogni città, per separarla dalla città sotto.
    $list.ItemContainerStyle = [System.Windows.Markup.XamlReader]::Parse('<Style xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" TargetType="ListViewItem"><Style.Triggers><DataTrigger Binding="{Binding GroupEnd}" Value="True"><Setter Property="BorderBrush" Value="#91A0B7"/><Setter Property="BorderThickness" Value="0,0,0,2"/><Setter Property="Margin" Value="1,1,1,0"/></DataTrigger></Style.Triggers></Style>')
    [void]$root.Children.Add($list)
    $refresh = {
        $query = $search.Text.Trim()
        $current = $town.SelectedItem
        $rows = @(foreach ($city in $cities) {
            if (-not $city.Id -or ($current.Id -and $city.Id -ne $current.Id)) { continue }
            foreach ($item in $city.Items) {
                if ($query -and ([string]$item.name).IndexOf($query,[System.StringComparison]::OrdinalIgnoreCase) -lt 0 -and ([string]$item.pokemon).IndexOf($query,[System.StringComparison]::OrdinalIgnoreCase) -lt 0) { continue }
                [pscustomobject]@{City=$city.Label;Pokemon=[string]$item.pokemon;Stone=[string]$item.name;GroupEnd=$false}
            }
        })
        for ($i = 0; $i -lt $rows.Count - 1; $i++) { $rows[$i].GroupEnd = $rows[$i].City -ne $rows[$i + 1].City }
        $list.ItemsSource = $rows
    }.GetNewClosure()
    $town.Add_SelectionChanged({ & $refresh }.GetNewClosure())
    $search.Add_TextChanged({ & $refresh }.GetNewClosure())
    & $refresh
    return $root
}

function New-TrackerExtrasEvolutionView($State) {
    $root = New-TrackerExtrasRoot 'EVOLUZIONI' 'Catalogo StartAB degli strumenti evolutivi. La disponibilità nella ROM attiva va verificata.'
    $toolbar = [System.Windows.Controls.StackPanel]::new()
    $toolbar.Orientation = [System.Windows.Controls.Orientation]::Horizontal
    $toolbar.Margin = [System.Windows.Thickness]::new(0,0,0,10)
    $item = [System.Windows.Controls.ComboBox]::new()
    $item.Width = 235
    $item.Margin = [System.Windows.Thickness]::new(0,0,12,0)
    $item.DisplayMemberPath = 'name'
    $items = @([pscustomobject]@{name='Tutti gli strumenti';id='';species=@()}) + @($State.Data.evolution)
    $item.ItemsSource = $items
    $item.SelectedIndex = 0
    [void]$toolbar.Children.Add($item)
    $search = [System.Windows.Controls.TextBox]::new()
    $search.Width = 280
    $search.ToolTip = 'Cerca uno strumento o un Pokémon'
    [void]$toolbar.Children.Add($search)
    [System.Windows.Controls.DockPanel]::SetDock($toolbar, [System.Windows.Controls.Dock]::Top)
    [void]$root.Children.Add($toolbar)
    $list = New-TrackerExtrasList @(@('STRUMENTO','Item',210),@('POKÉMON','Pokemon',210),@('EVOLVE IN','Evolution',210))
    [void]$root.Children.Add($list)
    $refresh = {
        $query = $search.Text.Trim()
        $current = $item.SelectedItem
        $rows = foreach ($entry in $items) {
            if (-not $entry.id -or ($current.id -and $entry.id -ne $current.id)) { continue }
            foreach ($mon in @($entry.species)) {
                if ($query -and ([string]$entry.name).IndexOf($query,[System.StringComparison]::OrdinalIgnoreCase) -lt 0 -and ([string]$mon.name).IndexOf($query,[System.StringComparison]::OrdinalIgnoreCase) -lt 0 -and ([string]$mon.evolvesTo).IndexOf($query,[System.StringComparison]::OrdinalIgnoreCase) -lt 0) { continue }
                [pscustomobject]@{Item=[string]$entry.name;Pokemon=[string]$mon.name;Evolution=[string]$mon.evolvesTo}
            }
        }
        $list.ItemsSource = @($rows)
    }.GetNewClosure()
    $item.Add_SelectionChanged({ & $refresh }.GetNewClosure())
    $search.Add_TextChanged({ & $refresh }.GetNewClosure())
    & $refresh
    return $root
}

function Get-TrackerExtrasMultiplier([int]$Bst) {
    if ($Bst -lt 1) { return $null }
    if ($Bst -le 420) { return 2.0 }
    if ($Bst -le 479) { return 1.5 }
    if ($Bst -le 579) { return 1.0 }
    if ($Bst -le 600) { return 0.75 }
    return 0.5
}

function New-TrackerExtrasPointsView($State) {
    $root = New-TrackerExtrasRoot 'PUNTI' 'Inserisci il BST della specie, non la somma delle statistiche al livello attuale.'
    $bar = [System.Windows.Controls.StackPanel]::new()
    $bar.Orientation = [System.Windows.Controls.Orientation]::Horizontal
    $bar.Margin = [System.Windows.Thickness]::new(0,0,0,10)
    $label = New-TrackerExtrasText 'BST della specie:' 14
    $label.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
    $label.Margin = [System.Windows.Thickness]::new(0,0,10,0)
    [void]$bar.Children.Add($label)
    $bst = [System.Windows.Controls.TextBox]::new()
    $bst.Width = 85
    if ($State.BaseBst -gt 0) { $bst.Text = [string]$State.BaseBst }
    [void]$bar.Children.Add($bst)
    $mult = New-TrackerExtrasText '' 14 '#4CEB76'
    $mult.Margin = [System.Windows.Thickness]::new(12,0,0,0)
    $mult.VerticalAlignment = [System.Windows.VerticalAlignment]::Center
    [void]$bar.Children.Add($mult)
    [System.Windows.Controls.DockPanel]::SetDock($bar, [System.Windows.Controls.Dock]::Top)
    [void]$root.Children.Add($bar)
    $bands = New-TrackerExtrasText '180–420 ×2   |   421–479 ×1,5   |   480–579 ×1   |   580–600 ×0,75   |   601+ ×0,5' 12 '#89A8DD'
    $bands.Margin = [System.Windows.Thickness]::new(0,0,0,10)
    [System.Windows.Controls.DockPanel]::SetDock($bands, [System.Windows.Controls.Dock]::Top)
    [void]$root.Children.Add($bands)
    $list = New-TrackerExtrasList @(@('TAPPA','Event',260),@('BASE','Base',90),@('PUNTI','Points',100),@('FC','Fc',100))
    [void]$root.Children.Add($list)
    $refresh = {
        $number = 0
        $valid = [int]::TryParse($bst.Text, [ref]$number) -and $number -gt 0 -and $number -le 9999
        $factor = if ($valid) { Get-TrackerExtrasMultiplier $number } else { $null }
        $State.BaseBst = if ($valid) { $number } else { 0 }
        $mult.Text = if ($valid) { 'Moltiplicatore: ×' + $factor } else { 'Inserisci il BST' }
        $rows = foreach ($entry in $State.Data.events) {
            $points = if ($valid) { [string][int][Math]::Floor(([int]$entry.base * $factor) + 0.5) } else { '—' }
            $fc = '—'
            if ($null -ne $entry.PSObject.Properties['fc']) {
                $fc = if ($valid) { [string][int][Math]::Floor((([int]$entry.base + [int]$entry.fc) * $factor) + 0.5) } else { '—' }
            }
            [pscustomobject]@{Event=[string]$entry.name;Base=[string]$entry.base;Points=$points;Fc=$fc}
        }
        $list.ItemsSource = @($rows)
    }.GetNewClosure()
    $bst.Add_TextChanged({ & $refresh }.GetNewClosure())
    & $refresh
    $State.PointsBstControl = $bst
    return $root
}

function New-TrackerExtrasGuideView($State) {
    $root = New-TrackerExtrasRoot 'GUIDA RAPIDA' 'Indicazioni sintetiche della Season 4; la guida ufficiale contiene tutti i dettagli.'
    $scroll = [System.Windows.Controls.ScrollViewer]::new()
    $scroll.VerticalScrollBarVisibility = [System.Windows.Controls.ScrollBarVisibility]::Auto
    $stack = [System.Windows.Controls.StackPanel]::new()
    $sections = @(
        @('Classifica e punti','I punti delle tappe dipendono dal BST della specie. Il pannello Punti mostra le fasce e consente di calcolare i valori.'),
        @('Megaevoluzione','Il pannello Mega elenca le pietre per città. Secondo la guida StartAB, il moltiplicatore dei punti usa il BST della forma base anche dopo la megaevoluzione.'),
        @('Evoluzioni','Il pannello Evoluzioni collega gli strumenti alle specie presenti nel catalogo StartAB. Controlla nel gioco eventuali differenze della patch.'),
        @('Copertura e cure','Coverage confronta i tipi delle mosse. Il pannello Cure mostra le informazioni disponibili sugli oggetti curativi.'),
        @('Percorso e scelte','La guida ufficiale presenta le tappe della run, le scelte prima di alcune aree e i Camper.')
    )
    foreach ($section in $sections) {
        $heading = New-TrackerExtrasText $section[0] 15 '#FFCF4A'
        $heading.FontWeight = [System.Windows.FontWeights]::Bold
        $heading.Margin = [System.Windows.Thickness]::new(0,0,0,4)
        [void]$stack.Children.Add($heading)
        $body = New-TrackerExtrasText $section[1] 13 '#D4E5FF'
        $body.Margin = [System.Windows.Thickness]::new(0,0,0,15)
        [void]$stack.Children.Add($body)
    }
    $scroll.Content = $stack
    [void]$root.Children.Add($scroll)
    return $root
}

function Register-TrackerExtrasProvider {
    param([Parameter(Mandatory)]$State, [Parameter(Mandatory)][string]$Key, [Parameter(Mandatory)][scriptblock]$Provider)
    if (-not $State.Buttons.ContainsKey($Key) -or $Key -eq 'tracker') { throw "Sezione non valida: $Key" }
    $State.Providers[$Key] = $Provider
    $State.Buttons[$Key].IsEnabled = $true
    $State.Buttons[$Key].ToolTip = $State.Buttons[$Key].Content
}

function Show-TrackerExtrasView {
    param([Parameter(Mandatory)]$State, [Parameter(Mandatory)][string]$Key)
    if ($Key -eq 'tracker') {
        $State.ActiveView = 'tracker'
        $State.Content.Visibility = [System.Windows.Visibility]::Collapsed
        $State.Content.Child = $null
        if ($State.OnMon) { & $State.OnMon }
        return
    }
    if (-not $State.Providers.ContainsKey($Key)) { return }
    $view = & $State.Providers[$Key] $State
    if ($view -isnot [System.Windows.UIElement]) { throw "La sezione $Key non ha restituito un elemento visuale" }
    $State.Content.Child = $view
    $State.Content.Visibility = [System.Windows.Visibility]::Visible
    $State.ActiveView = $Key
}

function Set-TrackerExtrasBst {
    param([Parameter(Mandatory)]$State, [int]$Bst)
    $State.BaseBst = if ($Bst -gt 0) { $Bst } else { 0 }
    if ($State.ActiveView -eq 'points' -and $State.PointsBstControl) {
        $State.PointsBstControl.Text = if ($Bst -gt 0) { [string]$Bst } else { '' }
    }
}

function New-TrackerExtrasPanel {
    param([scriptblock]$OnMon, [string]$DataPath = (Join-Path $PSScriptRoot 'TrackerExtrasData.json'))
    $data = Get-Content -LiteralPath $DataPath -Raw -Encoding UTF8 | ConvertFrom-Json
    if (@($data.mega).Count -ne 5 -or @($data.evolution).Count -lt 15 -or @($data.events).Count -ne 27) { throw 'Catalogo tracker non valido' }
    $nav = [System.Windows.Controls.WrapPanel]::new()
    $nav.Margin = [System.Windows.Thickness]::new(0,0,0,7)
    $content = [System.Windows.Controls.Border]::new()
    $content.Background = New-TrackerExtrasBrush '#101723'
    $content.BorderBrush = New-TrackerExtrasBrush '#91A0B7'
    $content.BorderThickness = [System.Windows.Thickness]::new(2)
    $content.Padding = [System.Windows.Thickness]::new(14)
    $content.Visibility = [System.Windows.Visibility]::Collapsed
    $state = [pscustomobject]@{Navigation=$nav;Content=$content;Buttons=@{};Providers=@{};Data=$data;OnMon=$OnMon;ActiveView='tracker';BaseBst=0;PointsBstControl=$null}
    foreach ($entry in @(
        @('tracker','MON'),@('guide','GUIDA'),@('pokedex','POKÉDEX'),@('eggs','UOVA'),@('evo','EVOLUZIONI'),
        @('mega','MEGA'),@('points','PUNTI'),@('eggBag','BORSA UOVA'),@('clipboard','COVERAGE'),@('heals','CURE'),@('history','STORICO'),@('runEnd','FINE RUN')
    )) {
        $button = [System.Windows.Controls.Button]::new()
        $button.Tag = $entry[0]
        $button.Content = $entry[1]
        $button.ToolTip = 'Dati non ancora disponibili'
        $button.IsEnabled = $entry[0] -eq 'tracker'
        $button.FontSize = 10
        $button.Margin = [System.Windows.Thickness]::new(0,0,4,4)
        $button.Padding = [System.Windows.Thickness]::new(7,4,7,4)
        $button.Add_Click(({ param($sender, $eventArgs) Show-TrackerExtrasView -State $state -Key ([string]$sender.Tag) }).GetNewClosure())
        $state.Buttons[$entry[0]] = $button
        [void]$nav.Children.Add($button)
    }
    Register-TrackerExtrasProvider -State $state -Key 'guide' -Provider { param($State) New-TrackerExtrasGuideView $State }
    Register-TrackerExtrasProvider -State $state -Key 'evo' -Provider { param($State) New-TrackerExtrasEvolutionView $State }
    Register-TrackerExtrasProvider -State $state -Key 'mega' -Provider { param($State) New-TrackerExtrasMegaView $State }
    Register-TrackerExtrasProvider -State $state -Key 'points' -Provider { param($State) New-TrackerExtrasPointsView $State }
    return $state
}
