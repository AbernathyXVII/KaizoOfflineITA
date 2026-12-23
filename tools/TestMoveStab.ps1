# I tipi del Pokémon e potenza, precisione e PP in verde per le mosse con STAB: tuo Pokémon e avversario, prima e dopo la Mega Evoluzione.
$ErrorActionPreference = 'Stop'
$temp = Join-Path ([IO.Path]::GetTempPath()) ("kaizo-stab-" + [Guid]::NewGuid())
New-Item -ItemType Directory -Path $temp | Out-Null
$env:LOCALAPPDATA = $temp
try {
    $source = [IO.File]::ReadAllText((Join-Path $PSScriptRoot '..\LiveOverlay.ps1')).Replace('$PSScriptRoot', "'$(Join-Path $PSScriptRoot '..')'")
    $source = $source.Substring(0, $source.IndexOf('$timer = New-Object Windows.Threading.DispatcherTimer'))
    $copy = Join-Path $temp 'overlay.ps1'
    [IO.File]::WriteAllText($copy, $source, (New-Object Text.UTF8Encoding($true)))
    . $copy
    function Set-PokemonSprite { }   # niente download nella prova
    function Get-PokeBallImages { return $null }

    # Tipo e classe come li manda il bridge, che li legge dalla ROM.
    $romMoves = @{ 'METEOR MASH' = 'Steel:Physical'; 'PSYCHIC' = 'Psychic:Special'; 'EARTHQUAKE' = 'Ground:Physical'; 'IRON DEFENSE' = 'Steel:Status'; 'MOONBLAST' = 'Fairy:Special'
        'POUND' = 'Normal:Physical'; 'LEAF BLADE' = 'Grass:Physical'; 'DRAGON CLAW' = 'Dragon:Physical'; 'DRAGON RAGE' = 'Dragon:Special'; 'QUICK ATTACK' = 'Normal:Physical'
        'FLAMETHROWER' = 'Fire:Special'; 'AIR SLASH' = 'Flying:Special'; 'SWORDS DANCE' = 'Normal:Status'; 'REVELATION DANCE' = 'Normal:Special' }
    function Get-Moves([string[]]$Names) { ($Names | ForEach-Object -Begin { $id = 10 } { $id++; "${id}:9:10:${_}:0:100:85:$($romMoves[$_])" }) -join ';' }
    function Write-Live([string]$Player, [string]$PlayerTypes, [string]$Enemy = '', [string]$EnemyTypes = '') {
        $lines = @('version=1', 'bridge=mGBA', 'frame=1', 'status=active', "player=$Player", "enemy=$Enemy", "battleover=$(if ($Enemy) { 0 } else { 1 })", 'enemyparty=', "enemytypes=$EnemyTypes")
        if ($PlayerTypes -ne 'old bridge') { $lines += "playertypes=$PlayerTypes" }
        [IO.File]::WriteAllText($livePath, ($lines -join "`n") + "`n")
        Update-Overlay
    }
    # Le mosse verdi del lato indicato: i numeri di una riga hanno sempre lo stesso colore.
    function Assert-Green([string]$Prefix, [string]$Expected, [string]$Why) {
        $green = foreach ($index in 1..4) {
            $data = $controls["${Prefix}Data$index"].Foreground.ToString(); $pp = $controls["${Prefix}Pp$index"].Foreground.ToString()
            if ($data -ne $pp -or $data -notin '#FF4CEB76', '#FFF7F8FF') { throw "${Why}: row $index has $data and $pp" }
            if ($data -eq '#FF4CEB76') { $index }
        }
        if (($green -join ' ') -ne $Expected) { throw "${Why}: green rows '$($green -join ' ')' instead of '$Expected'" }
    }
    # Un rettangolo per tipo, nell'ordine: scritta bianca sul colore del tipo.
    function Assert-Types([string]$Control, [string]$Expected, [string]$Why) {
        $found = @($controls[$Control].Children | ForEach-Object { "$($_.Text) $($_.Foreground) $($_.Background)" -replace '#FF' }) -join ' / '
        if ($found -ne $Expected) { throw "${Why}: '$found' instead of '$Expected'" }
    }

    $metang = 'METANG,375,34,92,101,84,98,60,71,62,3,0,0,29,' + (Get-Moves 'METEOR MASH', 'PSYCHIC', 'EARTHQUAKE', 'IRON DEFENSE')
    Write-Live $metang 'Steel|Psychic'
    Assert-Green 'Move' '1 2' 'Metang: Steel and Psychic moves, not Ground and not status moves'
    Assert-Types 'PlayerTypes' 'ACCIAIO FFFFFF 60A1B8 / PSICO FFFFFF EF4179' 'Metang types'
    if ($controls.MoveData1.Text -ne '100 / 85%' -or $controls.MovePp1.Text -ne '9 / 10') { throw 'The numbers changed' }
    Write-Live $metang 'old bridge'
    Assert-Green 'Move' '1 2' 'Older bridge: types from the name'

    # In questa ROM Clefairy è di tipo Normale: vale quello che dice il bridge, non il nome.
    Write-Live ('CLEFAIRY,35,20,50,50,20,20,30,30,20,0,0,0,29,' + (Get-Moves 'MOONBLAST', 'POUND')) 'Normal'
    Assert-Green 'Move' '2' 'Clefairy is Normal in this ROM'
    Assert-Types 'PlayerTypes' 'NORMALE FFFFFF 9FA19F' 'Clefairy types'

    # Sceptile: Erba, poi Erba e Drago con la Mega; Charizard: Fuoco e Volante, poi Fuoco e Drago con la Mega X.
    $sceptile = { param($Species) "SCEPTILE,$Species,36,100,110,90,70,110,85,120,0,0,0,65," + (Get-Moves 'LEAF BLADE', 'DRAGON CLAW', 'DRAGON RAGE', 'QUICK ATTACK') }
    $charizard = { param($Species) "CHARIZARD,$Species,36,100,118,84,78,109,85,100,0,0,0,66," + (Get-Moves 'FLAMETHROWER', 'AIR SLASH', 'DRAGON CLAW', 'SWORDS DANCE') }
    Write-Live (& $sceptile 254) 'Grass' (& $charizard 6) 'Fire|Flying'
    Assert-Green 'Move' '1' 'Sceptile before the Mega Evolution'
    Assert-Green 'EnemyMove' '1 2' 'Charizard before the Mega Evolution'
    Write-Live (& $sceptile 927) 'Grass|Dragon' (& $charizard 907) 'Fire|Dragon'
    Assert-Green 'Move' '1 2' 'Mega Sceptile is Grass and Dragon; Dragon Rage has fixed damage'
    Assert-Types 'PlayerTypes' 'ERBA FFFFFF 3FA129 / DRAGO FFFFFF 5060E1' 'Mega Sceptile types'
    Assert-Green 'EnemyMove' '1 3' 'Mega Charizard X is Fire and Dragon'
    Assert-Types 'EnemyTypes' 'FUOCO FFFFFF E62829 / DRAGO FFFFFF 5060E1' 'Mega Charizard X types'
    Write-Live (& $sceptile 927) 'Grass|Dragon' (& $charizard 907) ''
    Assert-Green 'EnemyMove' '' 'Unknown opponent types must not be guessed'
    Assert-Types 'EnemyTypes' '' 'Unknown opponent types'
    Write-Live (& $sceptile 254) 'Grass'
    Assert-Green 'Move' '1' 'After the battle Sceptile is Grass again'
    Assert-Green 'EnemyMove' '' 'No opponent'

    # Una mossa sola: la riga resta giusta da tutti e due i lati. Danza Rivelazione prende il primo tipo di chi la usa, anche dall'avversario.
    Write-Live ('DITTO,132,30,80,80,50,50,50,50,50,0,0,0,150,' + (Get-Moves 'POUND')) 'Normal' ('ORICORIO,741,30,80,80,50,50,60,60,60,0,0,0,216,' + (Get-Moves 'REVELATION DANCE')) 'Fire|Flying'
    Assert-Green 'EnemyMove' '1' 'Opponent Revelation Dance'
    Assert-Green 'Move' '1' 'A Pokémon with one move'
    if ($controls.Move1.Text -ne 'BOTTA' -or $controls.Move2.Text -ne '—') { throw "A single move is shown as $($controls.Move1.Text) / $($controls.Move2.Text)" }
    if ($controls.EnemyMoveType1.Text -ne 'FUOCO') { throw "Opponent Revelation Dance shown as $($controls.EnemyMoveType1.Text)" }

    # KO: le righe vuote tornano del colore normale.
    Write-Live 'METANG,375,34,0,101,84,98,60,71,62,3,0,0,29,' 'Steel|Psychic'
    Assert-Green 'Move' '' 'Empty rows after a KO'
    Write-Output 'STAB: Steel/Psychic, ROM types, Mega Evolution on both sides, fixed damage, status moves, unknown types, single moves and empty rows OK'
} finally {
    Remove-Item -LiteralPath $temp -Recurse -Force -ErrorAction SilentlyContinue
}
