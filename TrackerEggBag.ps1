# Scheda BORSA UOVA: le uova vinte nelle run, salvate dal bridge in egg-bag.txt ("<tipo>=<quante>", tipi 1–19 senza il 10).
# L'overlay non scrive la borsa: chiede al bridge di schiudere o eliminare un uovo con egg-request.txt.
# Schiudere si può solo davanti all'addetto del Centro Pokémon di Smeraldopoli (eggmenu nel file live).

# Hashtable, non [ordered]: con chiavi intere un [ordered] le leggerebbe come posizioni.
$script:TrackerEggNames = @{ 1 = 'Normale'; 2 = 'Lotta'; 3 = 'Volante'; 4 = 'Veleno'; 5 = 'Terra'; 6 = 'Roccia'; 7 = 'Coleottero'
    8 = 'Spettro'; 9 = 'Acciaio'; 11 = 'Fuoco'; 12 = 'Acqua'; 13 = 'Erba'; 14 = 'Elettro'; 15 = 'Psico'; 16 = 'Ghiaccio'; 17 = 'Drago'; 18 = 'Buio'; 19 = 'Folletto' }
$script:TrackerEggNamesEn = @{ 1 = 'Normal'; 2 = 'Fighting'; 3 = 'Flying'; 4 = 'Poison'; 5 = 'Ground'; 6 = 'Rock'; 7 = 'Bug'
    8 = 'Ghost'; 9 = 'Steel'; 11 = 'Fire'; 12 = 'Water'; 13 = 'Grass'; 14 = 'Electric'; 15 = 'Psychic'; 16 = 'Ice'; 17 = 'Dragon'; 18 = 'Dark'; 19 = 'Fairy' }

function Read-TrackerEggBag {
    param([Parameter(Mandatory)][string]$Path)
    $bag = [Collections.Generic.List[object]]::new()
    # Come il bridge: un .tmp senza il file vero è un salvataggio interrotto fra cancellazione e rinomina.
    $file = if ([IO.File]::Exists($Path)) { $Path } elseif ([IO.File]::Exists("$Path.tmp")) { "$Path.tmp" } else { return $bag }
    try { $lines = [IO.File]::ReadAllLines($file) } catch { return $bag }
    $counts = @{}
    foreach ($line in $lines) {
        if ($line -match '^(\d+)=(\d+)$' -and $script:TrackerEggNames.Contains([int]$Matches[1]) -and [int]$Matches[2] -gt 0) { $counts[[int]$Matches[1]] = [int]$Matches[2] }
    }
    foreach ($kind in $counts.Keys | Sort-Object) { $bag.Add([pscustomobject]@{ Kind = $kind; Count = $counts[$kind] }) }
    return ,$bag
}

# Il bridge legge la richiesta ogni quarto di secondo: la scriviamo a parte e la mettiamo al suo posto in un colpo solo.
function Send-TrackerEggRequest {
    param([Parameter(Mandatory)][string]$Path, [Parameter(Mandatory)][string]$Text)
    $temp = "$Path.new"
    [IO.File]::WriteAllText($temp, $Text, [Text.Encoding]::ASCII)
    if ([IO.File]::Exists($Path)) { [IO.File]::Delete($Path) }
    [IO.File]::Move($temp, $Path)
}

function Confirm-TrackerEggAction {
    param($Owner, [string]$Question)
    $window = if ($Owner) { [Windows.Window]::GetWindow($Owner) } else { $null }
    $answer = if ($window) { [Windows.MessageBox]::Show($window, $Question, (L 'Borsa uova' 'Egg bag'), 'YesNo', 'Question') } else { [Windows.MessageBox]::Show($Question, (L 'Borsa uova' 'Egg bag'), 'YesNo', 'Question') }
    return $answer -eq 'Yes'
}

function New-TrackerEggBagView {
    param([Parameter(Mandatory)][string]$BagPath, [Parameter(Mandatory)][string]$RequestPath, [string]$Menu = '', [string]$Note = '')
    $bag = Read-TrackerEggBag -Path $BagPath
    $total = 0; foreach ($egg in $bag) { $total += $egg.Count }
    $root = New-TrackerExtrasRoot (L 'BORSA UOVA' 'EGG BAG') $(if ($global:TrackerLanguage -eq 'en') { "Normal eggs: $total / 16 · after every battle won there is a 10% chance to find one" } else { "Uova normali: $total / 16 · dopo ogni lotta vinta c'è il 10% di trovarne una" })
    $body = [Windows.Controls.StackPanel]::new()
    [void]$root.Children.Add($body)
    $where = if ($Menu) { L 'Sei dall''addetto: scegli l''uovo da schiudere. Il primo Pokémon della squadra verrà sostituito da quello nato.' 'You are at the attendant: choose the egg to hatch. The first Pokémon in your party will be replaced by the one that hatches.' }
        else { L 'Per schiudere un uovo parla con l''addetto a destra nel Centro Pokémon di Smeraldopoli (uno per run).' 'To hatch an egg, talk to the attendant on the right in the Viridian City Pokémon Center (one per run).' }
    $hint = New-TrackerExtrasText $where 12 $(if ($Menu) { '#D8F46B' } else { '#91A0B7' })
    $hint.Margin = [Windows.Thickness]::new(0,0,0,8)
    [void]$body.Children.Add($hint)
    if ($Note) {
        $noteText = New-TrackerExtrasText $Note 12 '#FFCF4A'
        $noteText.Margin = [Windows.Thickness]::new(0,0,0,8)
        [void]$body.Children.Add($noteText)
    }
    $status = New-TrackerExtrasText '' 11 '#FF9D69'
    if ($bag.Count -eq 0) { [void]$body.Children.Add((New-TrackerExtrasText (L 'La borsa è vuota.' 'The bag is empty.') 12 '#91A0B7')) }
    foreach ($egg in $bag) {
        $kind = $egg.Kind
        $name = L "Uovo $($script:TrackerEggNames[$kind])" "$($script:TrackerEggNamesEn[$kind]) Egg"
        $row = [Windows.Controls.DockPanel]::new()
        $row.Margin = [Windows.Thickness]::new(0,0,0,4)
        $buttons = [Windows.Controls.StackPanel]::new(); $buttons.Orientation = [Windows.Controls.Orientation]::Horizontal
        [Windows.Controls.DockPanel]::SetDock($buttons, [Windows.Controls.Dock]::Right)
        $hatch = [Windows.Controls.Button]::new(); $hatch.Content = L 'Schiudi' 'Hatch'; $hatch.Padding = [Windows.Thickness]::new(10,2,10,2); $hatch.Margin = [Windows.Thickness]::new(6,0,0,0)
        $hatch.IsEnabled = [bool]$Menu
        $hatch.ToolTip = if ($Menu) { L "Schiudi l'$name" "Hatch the $name" } else { L 'Solo dall''addetto del Centro Pokémon di Smeraldopoli' 'Only at the attendant in the Viridian City Pokémon Center' }
        [Windows.Controls.ToolTipService]::SetShowOnDisabled($hatch, $true)
        $delete = [Windows.Controls.Button]::new(); $delete.Content = L 'Elimina' 'Delete'; $delete.Padding = [Windows.Thickness]::new(10,2,10,2); $delete.Margin = [Windows.Thickness]::new(6,0,0,0)
        $delete.ToolTip = L "Togli un $name dalla borsa" "Remove one $name from the bag"
        [void]$buttons.Children.Add($hatch); [void]$buttons.Children.Add($delete)
        [void]$row.Children.Add($buttons)
        $label = New-TrackerExtrasText "$name  ×$($egg.Count)" 14 '#D4E5FF'
        $label.VerticalAlignment = [Windows.VerticalAlignment]::Center
        [void]$row.Children.Add($label)
        [void]$body.Children.Add($row)
        $ask = {
            param($sender, [string]$question, [string]$request)
            if (-not (Confirm-TrackerEggAction $sender $question)) { return }
            try { Send-TrackerEggRequest -Path $RequestPath -Text $request; $status.Text = L 'Richiesta inviata al bridge...' 'Request sent to the bridge...' }
            catch { $status.Text = (L 'Impossibile inviare la richiesta al bridge:' 'Unable to send the request to the bridge:') + " $($_.Exception.Message)" }
        }.GetNewClosure()
        $hatch.Add_Click(({ param($sender) & $ask $sender (L "Schiudere l'${name}? Il primo Pokémon della squadra verrà sostituito da quello nato." "Hatch the ${name}? The first Pokémon in your party will be replaced by the one that hatches.") "hatch=$kind`nopen=$Menu`n" }).GetNewClosure())
        $delete.Add_Click(({ param($sender) & $ask $sender (L "Eliminare un $name dalla borsa? Non si può annullare." "Delete one $name from the bag? This cannot be undone.") "delete=$kind`n" }).GetNewClosure())
    }
    $status.Margin = [Windows.Thickness]::new(0,8,0,0)
    [void]$body.Children.Add($status)
    return $root
}
