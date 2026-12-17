# Scheda BORSA UOVA: le uova vinte nelle run, salvate dal bridge in egg-bag.txt ("<uovo>=<quante>"). L'uovo è il tipo
# ("13", "22") o, per le fusioni, i due tipi ("4-13"). Tre scomparti come sul sito: 16 normali e fusioni, 6 speciali, 6 extra.
# L'overlay non scrive la borsa: chiede al bridge di schiudere o eliminare un uovo con egg-request.txt.
# Schiudere si può solo davanti agli addetti del Centro Pokémon di Smeraldopoli (eggmenu ed eggmenukind nel file live):
# a destra uova normali, speciali ed extra, a sinistra le fusioni.

# Hashtable, non [ordered]: con chiavi intere un [ordered] le leggerebbe come posizioni.
$script:TrackerEggNames = @{ 1 = 'Normale'; 2 = 'Lotta'; 3 = 'Volante'; 4 = 'Veleno'; 5 = 'Terra'; 6 = 'Roccia'; 7 = 'Coleottero'
    8 = 'Spettro'; 9 = 'Acciaio'; 11 = 'Fuoco'; 12 = 'Acqua'; 13 = 'Erba'; 14 = 'Elettro'; 15 = 'Psico'; 16 = 'Ghiaccio'; 17 = 'Drago'; 18 = 'Buio'; 19 = 'Folletto' }
$script:TrackerEggNamesEn = @{ 1 = 'Normal'; 2 = 'Fighting'; 3 = 'Flying'; 4 = 'Poison'; 5 = 'Ground'; 6 = 'Rock'; 7 = 'Bug'
    8 = 'Ghost'; 9 = 'Steel'; 11 = 'Fire'; 12 = 'Water'; 13 = 'Grass'; 14 = 'Electric'; 15 = 'Psychic'; 16 = 'Ice'; 17 = 'Dragon'; 18 = 'Dark'; 19 = 'Fairy' }
$script:TrackerEggSpecial = @{ 20 = 'Ban'; 21 = 'Easy'; 22 = 'Tera'; 23 = 'Trick'; 24 = 'Zeta'; 25 = 'Sole'; 26 = 'Sketch'; 27 = 'Birthday'
    28 = 'Medagliere'; 29 = 'Future'; 30 = 'Mega'; 31 = 'Reroll'; 38 = 'Diglett'; 39 = 'Draft' }
$script:TrackerEggExtra = @{ 32 = 'Rotom'; 33 = 'Weather'; 34 = 'Archeo'; 35 = 'One'; 36 = 'Pil'; 37 = 'God'; 40 = 'Matrix' }
# Le fusioni nell'ordine del sito, come nel bridge.
$script:TrackerEggFusions = @('4-13','3-11','3-7','4-7','1-3','4-5','4-3','13-7','12-2','12-4','6-5','12-15','9-14','12-16','4-8','15-13',
    '15-16','12-3','12-6','6-3','16-3','3-14','12-14','15-3','13-3','12-5','3-18','15-1','9-7','5-3','9-5','6-7','2-7','16-18','6-11',
    '16-5','9-3','11-18','11-2','12-13','13-18','12-7','13-2','5-7','8-7','8-18','9-6','15-2','12-18','5-11','6-15','15-5','6-13','9-15',
    '5-13','12-9','12-1','8-3','4-18','9-2','4-2','16-13','16-8','8-14','5-18','2-18','12-8','14-7','9-13','8-11','5-14','5-8','9-18',
    '11-7','1-13','17-5','17-3','17-12')
$script:TrackerEggOrder = @(1..19 | Where-Object { $_ -ne 10 } | ForEach-Object { "$_" }) + $script:TrackerEggFusions + @(20..40 | ForEach-Object { "$_" })

# Scomparto, addetto e nome di un uovo della borsa; $null se la chiave non è un uovo.
function Get-TrackerEggInfo([string]$Key) {
    if ($Key -match '^(\d+)-(\d+)$') {
        $a = [int]$Matches[1]; $b = [int]$Matches[2]
        if ($a -eq $b -or -not $script:TrackerEggNames.Contains($a) -or -not $script:TrackerEggNames.Contains($b)) { return $null }
        return @{ Box = 'normal'; Menu = 'fusion'; It = "$($script:TrackerEggNames[$a]) $($script:TrackerEggNames[$b])"; En = "$($script:TrackerEggNamesEn[$a]) $($script:TrackerEggNamesEn[$b])" }
    }
    if ($Key -notmatch '^\d+$') { return $null }
    $t = [int]$Key
    if ($script:TrackerEggSpecial.Contains($t)) { return @{ Box = 'special'; Menu = 'egg'; It = $script:TrackerEggSpecial[$t]; En = $script:TrackerEggSpecial[$t] } }
    if ($script:TrackerEggExtra.Contains($t)) { return @{ Box = 'extra'; Menu = 'egg'; It = $script:TrackerEggExtra[$t]; En = $script:TrackerEggExtra[$t] } }
    if ($script:TrackerEggNames.Contains($t)) { return @{ Box = 'normal'; Menu = 'egg'; It = $script:TrackerEggNames[$t]; En = $script:TrackerEggNamesEn[$t] } }
    return $null
}

function Get-TrackerEggName([string]$Key) {
    $egg = Get-TrackerEggInfo $Key
    if (-not $egg) { return L "Uovo $Key" "Egg $Key" }
    return L "Uovo $($egg.It)" "$($egg.En) Egg"
}

function Read-TrackerEggBag {
    param([Parameter(Mandatory)][string]$Path)
    $bag = [Collections.Generic.List[object]]::new()
    # Come il bridge: un .tmp senza il file vero è un salvataggio interrotto fra cancellazione e rinomina.
    $file = if ([IO.File]::Exists($Path)) { $Path } elseif ([IO.File]::Exists("$Path.tmp")) { "$Path.tmp" } else { return $bag }
    try { $lines = [IO.File]::ReadAllLines($file) } catch { return $bag }
    $counts = @{}
    foreach ($line in $lines) {
        if ($line -match '^([\d-]+)=(\d+)$' -and [int]$Matches[2] -gt 0 -and (Get-TrackerEggInfo $Matches[1])) { $counts[$Matches[1]] = [int]$Matches[2] }
    }
    foreach ($kind in $counts.Keys | Sort-Object { $i = [array]::IndexOf($script:TrackerEggOrder, $_); if ($i -lt 0) { 999 } else { $i } }) {
        $egg = Get-TrackerEggInfo $kind
        $bag.Add([pscustomobject]@{ Kind = $kind; Count = $counts[$kind]; Box = $egg.Box; Menu = $egg.Menu })
    }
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

# Menu: id della richiesta dell'addetto ancora valida (vuoto se non sei lì). MenuKind: 'egg' (a destra) o 'fusion' (a sinistra).
function New-TrackerEggBagView {
    param([Parameter(Mandatory)][string]$BagPath, [Parameter(Mandatory)][string]$RequestPath, [string]$Menu = '', [string]$MenuKind = '', [string]$Note = '')
    $bag = Read-TrackerEggBag -Path $BagPath
    # Un bridge vecchio non scrive eggmenukind: aveva solo l'addetto a destra.
    if ($Menu -and -not $MenuKind) { $MenuKind = 'egg' }
    $root = New-TrackerExtrasRoot (L 'BORSA UOVA' 'EGG BAG') (L "Dopo ogni lotta vinta c'è il 10% di trovare un uovo" 'After every battle won there is a 10% chance to find an egg')
    $body = [Windows.Controls.StackPanel]::new()
    # Con tutti gli scomparti pieni la lista è più alta della scheda: scorre, come la guida.
    $scroll = [Windows.Controls.ScrollViewer]::new()
    $scroll.VerticalScrollBarVisibility = [Windows.Controls.ScrollBarVisibility]::Auto
    $scroll.Content = $body
    [void]$root.Children.Add($scroll)
    $where = switch ($(if ($Menu) { $MenuKind } else { '' })) {
        'fusion' { L 'Sei dall''addetto a sinistra: scegli la fusione da schiudere. Il primo Pokémon della squadra verrà sostituito da quello nato.' 'You are at the attendant on the left: choose the fusion to hatch. The first Pokémon in your party will be replaced by the one that hatches.' }
        'egg' { L 'Sei dall''addetto a destra: scegli l''uovo singolo, speciale o extra da schiudere.' 'You are at the attendant on the right: choose the single-type, special or extra egg to hatch.' }
        default { L 'Per schiudere parla con un addetto del Centro Pokémon di Smeraldopoli: a destra uova singole, speciali ed extra, a sinistra le fusioni.' 'To hatch, talk to an attendant in the Viridian City Pokémon Center: single-type, special and extra eggs on the right, fusions on the left.' }
    }
    $hint = New-TrackerExtrasText $where 12 $(if ($Menu) { '#D8F46B' } else { '#91A0B7' })
    $hint.Margin = [Windows.Thickness]::new(0,0,0,8)
    [void]$body.Children.Add($hint)
    if ($Note) {
        $noteText = New-TrackerExtrasText $Note 12 '#FFCF4A'
        $noteText.Margin = [Windows.Thickness]::new(0,0,0,8)
        [void]$body.Children.Add($noteText)
    }
    $status = New-TrackerExtrasText '' 11 '#FF9D69'
    # I tre scomparti del sito, sempre tutti e separati da una linea come le città nella scheda MEGA. Le uova normali sono
    # divise in singole e fusioni, che si schiudono da addetti diversi.
    $boxes = @(
        @{ Box = 'special'; Slots = 6; It = 'Uova speciali'; En = 'Special eggs'; Groups = @(@{ Menu = 'egg'; It = ''; En = '' }) }
        @{ Box = 'normal'; Slots = 16; It = 'Uova normali'; En = 'Normal eggs'; Groups = @(@{ Menu = 'egg'; It = 'Singole'; En = 'Single type' }, @{ Menu = 'fusion'; It = 'Fusioni'; En = 'Fusions' }) }
        @{ Box = 'extra'; Slots = 6; It = 'Uova extra'; En = 'Extra eggs'; Groups = @(@{ Menu = 'egg'; It = ''; En = '' }) })
    foreach ($section in $boxes) {
        if ($section.Box -ne 'special') {
            $line = [Windows.Controls.Border]::new()
            $line.BorderBrush = New-TrackerExtrasBrush '#91A0B7'; $line.BorderThickness = [Windows.Thickness]::new(0,2,0,0); $line.Margin = [Windows.Thickness]::new(0,10,0,0)
            [void]$body.Children.Add($line)
        }
        $eggs = @($bag | Where-Object { $_.Box -eq $section.Box })
        $total = 0; foreach ($egg in $eggs) { $total += $egg.Count }
        $title = New-TrackerExtrasText ((L $section.It $section.En) + "  $total / $($section.Slots)") 13 '#FFCF4A'
        $title.FontWeight = [Windows.FontWeights]::Bold
        $title.Margin = [Windows.Thickness]::new(0,8,0,4)
        [void]$body.Children.Add($title)
        if (-not $eggs) { [void]$body.Children.Add((New-TrackerExtrasText (L 'Nessun uovo.' 'No eggs.') 12 '#91A0B7')); continue }
        foreach ($group in $section.Groups) {
            $members = @($eggs | Where-Object { $_.Menu -eq $group.Menu })
            if (-not $members) { continue }
            if ($group.It) {
                $sub = New-TrackerExtrasText (L $group.It $group.En) 12 '#91A0B7'
                $sub.Margin = [Windows.Thickness]::new(0,4,0,2)
                [void]$body.Children.Add($sub)
            }
            foreach ($egg in $members) {
                $kind = $egg.Kind
                $name = Get-TrackerEggName $kind
                $fusion = $egg.Menu -eq 'fusion'
                $row = [Windows.Controls.DockPanel]::new()
                $row.Margin = [Windows.Thickness]::new(0,0,0,4)
                $buttons = [Windows.Controls.StackPanel]::new(); $buttons.Orientation = [Windows.Controls.Orientation]::Horizontal
                [Windows.Controls.DockPanel]::SetDock($buttons, [Windows.Controls.Dock]::Right)
                $hatch = [Windows.Controls.Button]::new(); $hatch.Content = L 'Schiudi' 'Hatch'; $hatch.Padding = [Windows.Thickness]::new(10,2,10,2); $hatch.Margin = [Windows.Thickness]::new(6,0,0,0)
                $hatch.IsEnabled = [bool]$Menu -and $egg.Menu -eq $MenuKind
                $hatch.ToolTip = if ($hatch.IsEnabled) { L "Schiudi l'$name" "Hatch the $name" }
                    elseif ($fusion) { L 'Solo dall''addetto a sinistra del Centro Pokémon di Smeraldopoli' 'Only at the attendant on the left in the Viridian City Pokémon Center' }
                    else { L 'Solo dall''addetto a destra del Centro Pokémon di Smeraldopoli' 'Only at the attendant on the right in the Viridian City Pokémon Center' }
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
                # Le uova normali e le fusioni sostituiscono il primo Pokémon; per speciali ed extra decide il gioco.
                $question = if ($egg.Box -eq 'normal') { L "Schiudere l'${name}? Il primo Pokémon della squadra verrà sostituito da quello nato." "Hatch the ${name}? The first Pokémon in your party will be replaced by the one that hatches." }
                    else { L "Schiudere l'${name}? L'effetto lo decide il gioco: di solito il primo Pokémon della squadra viene sostituito." "Hatch the ${name}? The game decides the effect: usually the first Pokémon in your party is replaced." }
                $hatch.Add_Click(({ param($sender) & $ask $sender $question "hatch=$kind`nopen=$Menu`n" }).GetNewClosure())
                $delete.Add_Click(({ param($sender) & $ask $sender (L "Eliminare un $name dalla borsa? Non si può annullare." "Delete one $name from the bag? This cannot be undone.") "delete=$kind`n" }).GetNewClosure())
            }
        }
    }
    $status.Margin = [Windows.Thickness]::new(0,8,0,0)
    [void]$body.Children.Add($status)
    return $root
}
