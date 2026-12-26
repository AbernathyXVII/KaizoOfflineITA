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
    $list.SetResourceReference([System.Windows.Controls.Control]::BackgroundProperty, 'Bg')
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
    # La riga sotto il mouse o scelta ha lo sfondo chiaro di Windows: lì il testo è scuro.
    $list.ItemContainerStyle = [System.Windows.Markup.XamlReader]::Parse('<Style xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" TargetType="ListViewItem"><Style.Triggers><Trigger Property="IsMouseOver" Value="True"><Setter Property="Foreground" Value="#172032"/></Trigger><Trigger Property="IsSelected" Value="True"><Setter Property="Foreground" Value="#172032"/></Trigger></Style.Triggers></Style>')
    return $list
}

# Città che vende megapietre: in italiano il nome del gioco.
function Get-TrackerMegaCityName($City) {
    $labels = @{viridian='Smeraldopoli';pewter='Plumbeopoli';cerulean='Celestopoli';vermilion='Aranciopoli';lavender='Lavandonia';celadon='Azzurropoli';fuchsia='Fucsiapoli';saffron='Zafferanopoli';cinnabar='Isola Cannella'}
    $label = $labels[[string]$City.id]
    return L $(if ($label) { $label } else { [string]$City.name }) ([string]$City.name)
}

# Negozi della ROM in gioco, letti dal launcher e mandati dal bridge ("Pewter:Absolite,Banettite;Cerulean:..."): Poly li cambia di
# settimana in settimana, mentre le città del catalogo sono di una sola. Dal catalogo restano le specie di ogni megapietra.
# Senza negozi tornano le città del catalogo. Restituisce $true se qualcosa è cambiato.
function Set-TrackerMegaShops($State, [string]$Shops) {
    if ($Shops -ceq $State.MegaShops) { return $false }
    $stones = @{}
    foreach ($city in $State.Data.mega) { foreach ($item in $city.items) { $stones[[string]$item.name] = $item } }
    $State.Mega = if (-not $Shops) { $State.Data.mega } else {
        foreach ($shop in $Shops -split ';') {
            $name, $names = $shop -split ':', 2
            $items = @($names -split ',' | ForEach-Object { $stones[$_] } | Where-Object { $_ })
            if ($items) { [pscustomobject]@{id=$name.ToLowerInvariant();name=$name;items=$items} }
        }
    }
    $State.MegaShops = $Shops
    if ($State.ActiveView -eq 'mega') { Show-TrackerExtrasView -State $State -Key 'mega' }
    return $true
}

# Megapietre di una specie, anche già Mega (numeri della ROM, come nel catalogo), con le città che le vendono; '' se non ha una Mega.
function Get-TrackerMegaStones($State, [int]$Species) {
    # Rayquaza non usa una megapietra: gli basta la mossa.
    if ($Species -in 384, 953) { return (L 'con la mossa' 'with the move') + ' ' + (Get-TrackerMoveName 'Dragon Ascent') }
    $towns = [ordered]@{}
    foreach ($city in $State.Mega) {
        foreach ($item in $city.items) { if ($item.speciesIds -contains $Species) { $towns[(Get-TrackerItemName ([string]$item.name))] += @(Get-TrackerMegaCityName $city) } }
    }
    # Le pietre vendute nelle stesse città stanno insieme: "Mewtwoite X e Mewtwoite Y a Zafferanopoli".
    $places = [ordered]@{}
    foreach ($stone in $towns.Keys) { $places[(($towns[$stone] -join ', ') -replace ', ([^,]+)$', (L ' o $1' ' or $1'))] += @($stone) }
    return @(foreach ($place in $places.Keys) {
        ($places[$place] -join (L ' e ' ' and ')) + ' ' + (L $(if ($place -match '^A') { 'ad' } else { 'a' }) 'in') + ' ' + $place
    }) -join ', '
}

function New-TrackerExtrasMegaView($State) {
    $about = if ($State.MegaShops) { L 'Negozi della settimana che stai giocando: scegli una città o cerca un Pokémon.' 'Shops of the week you are playing: pick a city or search for a Pokémon.' }
        else { L 'Catalogo StartAB: seleziona un PokéMarket o cerca un Pokémon. Disponibilità in partita da verificare.' 'StartAB catalogue: pick a Poké Mart or search for a Pokémon. In-game availability not verified.' }
    $root = New-TrackerExtrasRoot (L 'MEGAPIETRE' 'MEGA STONES') $about
    $toolbar = [System.Windows.Controls.StackPanel]::new()
    $toolbar.Orientation = [System.Windows.Controls.Orientation]::Horizontal
    $toolbar.Margin = [System.Windows.Thickness]::new(0,0,0,10)
    $town = [System.Windows.Controls.ComboBox]::new()
    $town.Width = 210
    $town.Margin = [System.Windows.Thickness]::new(0,0,12,0)
    $town.DisplayMemberPath = 'Label'
    $cities = @([pscustomobject]@{Label=(L 'Tutte le città' 'All cities');Id='';Items=@()}) + @($State.Mega | ForEach-Object {
        [pscustomobject]@{Label=(Get-TrackerMegaCityName $_);Id=[string]$_.id;Items=@($_.items)}
    })
    $town.ItemsSource = $cities
    $town.SelectedIndex = 0
    [void]$toolbar.Children.Add($town)
    $search = [System.Windows.Controls.TextBox]::new()
    $search.Width = 280
    $search.ToolTip = L 'Cerca un Pokémon o una Megapietra' 'Search for a Pokémon or a Mega Stone'
    [void]$toolbar.Children.Add($search)
    [System.Windows.Controls.DockPanel]::SetDock($toolbar, [System.Windows.Controls.Dock]::Top)
    [void]$root.Children.Add($toolbar)
    $list = New-TrackerExtrasList @(@((L 'CITTÀ' 'CITY'),'City',180),@('POKÉMON','Pokemon',210),@((L 'MEGAPIETRA' 'MEGA STONE'),'Stone',220))
    # Una linea sotto l'ultima megapietra di ogni città, per separarla dalla città sotto.
    $groupStyle = [System.Windows.Markup.XamlReader]::Parse('<Style xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" TargetType="ListViewItem"><Style.Triggers><DataTrigger Binding="{Binding GroupEnd}" Value="True"><Setter Property="BorderBrush" Value="#91A0B7"/><Setter Property="BorderThickness" Value="0,0,0,2"/><Setter Property="Margin" Value="1,1,1,0"/></DataTrigger></Style.Triggers></Style>')
    $groupStyle.BasedOn = $list.ItemContainerStyle; $list.ItemContainerStyle = $groupStyle
    [void]$root.Children.Add($list)
    $refresh = {
        $query = $search.Text.Trim()
        $current = $town.SelectedItem
        $rows = @(foreach ($city in $cities) {
            if (-not $city.Id -or ($current.Id -and $city.Id -ne $current.Id)) { continue }
            foreach ($item in $city.Items) {
                $stone = Get-TrackerItemName ([string]$item.name)
                if ($query -and $stone.IndexOf($query,[System.StringComparison]::OrdinalIgnoreCase) -lt 0 -and ([string]$item.pokemon).IndexOf($query,[System.StringComparison]::OrdinalIgnoreCase) -lt 0) { continue }
                [pscustomobject]@{City=$city.Label;Pokemon=[string]$item.pokemon;Stone=$stone;GroupEnd=$false}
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
    $root = New-TrackerExtrasRoot (L 'EVOLUZIONI' 'EVOLUTIONS') (L 'Catalogo StartAB degli strumenti evolutivi. La disponibilità nella ROM attiva va verificata.' 'StartAB catalogue of evolution items. Availability in the current ROM not verified.') 
    $toolbar = [System.Windows.Controls.StackPanel]::new()
    $toolbar.Orientation = [System.Windows.Controls.Orientation]::Horizontal
    $toolbar.Margin = [System.Windows.Thickness]::new(0,0,0,10)
    $item = [System.Windows.Controls.ComboBox]::new()
    $item.Width = 235
    $item.Margin = [System.Windows.Thickness]::new(0,0,12,0)
    $item.DisplayMemberPath = 'name'
    $items = @([pscustomobject]@{name=(L 'Tutti gli strumenti' 'All items');id='';species=@()}) + @($State.Data.evolution | ForEach-Object {
        [pscustomobject]@{name=(Get-TrackerItemName ([string]$_.name));id=$_.id;species=$_.species}
    })
    $item.ItemsSource = $items
    $item.SelectedIndex = 0
    [void]$toolbar.Children.Add($item)
    $search = [System.Windows.Controls.TextBox]::new()
    $search.Width = 280
    $search.ToolTip = L 'Cerca uno strumento o un Pokémon' 'Search for an item or a Pokémon'
    [void]$toolbar.Children.Add($search)
    [System.Windows.Controls.DockPanel]::SetDock($toolbar, [System.Windows.Controls.Dock]::Top)
    [void]$root.Children.Add($toolbar)
    $list = New-TrackerExtrasList @(@((L 'STRUMENTO' 'ITEM'),'Item',210),@('POKÉMON','Pokemon',210),@((L 'EVOLVE IN' 'EVOLVES INTO'),'Evolution',210))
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
    $root = New-TrackerExtrasRoot (L 'PUNTI' 'POINTS') (L 'Inserisci il BST della specie, non la somma delle statistiche al livello attuale.' "Enter the species' BST, not the sum of the stats at the current level.") 
    $bar = [System.Windows.Controls.StackPanel]::new()
    $bar.Orientation = [System.Windows.Controls.Orientation]::Horizontal
    $bar.Margin = [System.Windows.Thickness]::new(0,0,0,10)
    $label = New-TrackerExtrasText (L 'BST della specie:' 'Species BST:') 14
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
    $bands = New-TrackerExtrasText (L '180–420 ×2   |   421–479 ×1,5   |   480–579 ×1   |   580–600 ×0,75   |   601+ ×0,5' '180–420 ×2   |   421–479 ×1.5   |   480–579 ×1   |   580–600 ×0.75   |   601+ ×0.5') 12 '#89A8DD'
    $bands.Margin = [System.Windows.Thickness]::new(0,0,0,10)
    [System.Windows.Controls.DockPanel]::SetDock($bands, [System.Windows.Controls.Dock]::Top)
    [void]$root.Children.Add($bands)
    $list = New-TrackerExtrasList @(@((L 'TAPPA' 'MILESTONE'),'Event',260),@('BASE','Base',90),@((L 'PUNTI' 'POINTS'),'Points',100),@('FC','Fc',100))
    # Nomi delle tappe: il catalogo di StartAB li ha in italiano.
    $eventsEn = @{ 'Rivale'='Rival'; 'Laghetto'='Pond'; 'Bosco Smeraldo'='Viridian Forest'; 'Monte Luna'='Mt. Moon'; 'RivalePonte Pepita'='Rival Nugget Bridge'
        'MN Anna'='S.S. Anne'; 'Tunnel Roccioso'='Rock Tunnel'; 'Torre Lavandonia'='Pokémon Tower'; 'Zona Safari'='Safari Zone'; 'Villa Pokemon'='Pokémon Mansion'
        'Silph SPA'='Silph Co.'; 'Rivale pre-Via Vittoria'='Rival before Victory Road'; 'Via Vittoria'='Victory Road'; 'Campione'='Champion' }
    [void]$root.Children.Add($list)
    $refresh = {
        $number = 0
        $valid = [int]::TryParse($bst.Text, [ref]$number) -and $number -gt 0 -and $number -le 9999
        $factor = if ($valid) { Get-TrackerExtrasMultiplier $number } else { $null }
        $State.BaseBst = if ($valid) { $number } else { 0 }
        $mult.Text = if ($valid) { (L 'Moltiplicatore: ×' 'Multiplier: ×') + $factor } else { L 'Inserisci il BST' 'Enter the BST' }
        $rows = foreach ($entry in $State.Data.events) {
            $points = if ($valid) { [string][int][Math]::Floor(([int]$entry.base * $factor) + 0.5) } else { '—' }
            $fc = '—'
            if ($null -ne $entry.PSObject.Properties['fc']) {
                $fc = if ($valid) { [string][int][Math]::Floor((([int]$entry.base + [int]$entry.fc) * $factor) + 0.5) } else { '—' }
            }
            $event = [string]$entry.name -replace '\s+', ' '
            $english = $eventsEn[$event]
            [pscustomobject]@{Event=$(if ($english) { L $event $english } else { $event });Base=[string]$entry.base;Points=$points;Fc=$fc}
        }
        $list.ItemsSource = @($rows)
    }.GetNewClosure()
    $bst.Add_TextChanged({ & $refresh }.GetNewClosure())
    & $refresh
    $State.PointsBstControl = $bst
    return $root
}

function New-TrackerExtrasGuideView($State) {
    $root = New-TrackerExtrasRoot (L 'GUIDA RAPIDA' 'QUICK GUIDE') (L 'Indicazioni sintetiche della Season 4; la guida ufficiale contiene tutti i dettagli.' 'Short notes on Season 4; the official guide has all the details.')
    $scroll = [System.Windows.Controls.ScrollViewer]::new()
    $scroll.VerticalScrollBarVisibility = [System.Windows.Controls.ScrollBarVisibility]::Auto
    $stack = [System.Windows.Controls.StackPanel]::new()
    $sections = if ($global:TrackerLanguage -eq 'en') { @(
        @('Ranking and points','Milestone points depend on the species BST. The Points panel shows the bands and works out the values.'),
        @('Mega Evolution','The Mega panel lists the stones by city. According to the StartAB guide, the points multiplier uses the BST of the base form even after Mega Evolution.'),
        @('Evolutions','The Evolutions panel links the items to the species in the StartAB catalogue. Check in the game for any differences in the patch.'),
        @('Coverage and heals','Coverage compares the types of your moves. The Heals panel shows what is known about healing items.'),
        @('Route and choices','The official guide covers the milestones of the run, the choices before some areas and the Campers.')
    ) } else { @(
        @('Classifica e punti','I punti delle tappe dipendono dal BST della specie. Il pannello Punti mostra le fasce e consente di calcolare i valori.'),
        @('Megaevoluzione','Il pannello Mega elenca le pietre per città. Secondo la guida StartAB, il moltiplicatore dei punti usa il BST della forma base anche dopo la megaevoluzione.'),
        @('Evoluzioni','Il pannello Evoluzioni collega gli strumenti alle specie presenti nel catalogo StartAB. Controlla nel gioco eventuali differenze della patch.'),
        @('Copertura e cure','Il pannello Copertura confronta i tipi delle mosse. Il pannello Cure mostra le informazioni disponibili sugli oggetti curativi.'),
        @('Percorso e scelte','La guida ufficiale presenta le tappe della run, le scelte prima di alcune aree e i Camper.')
    ) }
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
    $content.SetResourceReference([System.Windows.Controls.Border]::BackgroundProperty, 'BgPanel')
    $content.BorderBrush = New-TrackerExtrasBrush '#91A0B7'
    $content.BorderThickness = [System.Windows.Thickness]::new(2)
    $content.Padding = [System.Windows.Thickness]::new(14)
    $content.Visibility = [System.Windows.Visibility]::Collapsed
    $state = [pscustomobject]@{Navigation=$nav;Content=$content;Buttons=@{};Providers=@{};Data=$data;Mega=$data.mega;MegaShops='';OnMon=$OnMon;ActiveView='tracker';BaseBst=0;PointsBstControl=$null}
    foreach ($entry in @(
        @('tracker','MON'),@('guide',(L 'GUIDA' 'GUIDE')),@('pokedex','POKÉDEX'),@('eggs',(L 'UOVA' 'EGGS')),@('evo',(L 'EVOLUZIONI' 'EVOLUTIONS')),
        @('mega','MEGA'),@('points',(L 'PUNTI' 'POINTS')),@('eggBag',(L 'BORSA UOVA' 'EGG BAG')),@('clipboard',(L 'COPERTURA' 'COVERAGE')),@('heals',(L 'CURE' 'HEALS')),
        @('history',(L 'STORICO' 'HISTORY')),@('runEnd',(L 'FINE RUN' 'RUN END'))
    )) {
        $button = [System.Windows.Controls.Button]::new()
        $button.Tag = $entry[0]
        $button.Content = $entry[1]
        $button.ToolTip = L 'Dati non ancora disponibili' 'Data not available yet'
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
