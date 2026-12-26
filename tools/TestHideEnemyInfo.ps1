# Nascondi informazioni del nemico: «?» al posto di statistiche, natura e abilità, solo le frecce quando una statistica cambia, e le mosse da quando le usa.
$ErrorActionPreference = 'Stop'
$temp = Join-Path ([IO.Path]::GetTempPath()) ("kaizo-hide-" + [Guid]::NewGuid())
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

    $surf = '57:15:15:SURF:0:95:100:Water:Special'; $bite = '44:25:25:BITE:1:60:100:Dark:Physical'
    function Write-Live([string]$Stages = '0:0:0:0:0:0:0', [string]$Used = 'enemyused=', [string]$Moves = "$surf;$bite", [string]$Name = 'GASTRODON') {
        [IO.File]::WriteAllText($livePath, ("version=1`nbridge=mGBA`nframe=1`nstatus=active`nplayer=SCEPTILE,254,16,49,62,53,33,26,41,21,3,0,0,65,$bite`nenemy=$Name,423,11,30,35,23,20,24,16,31,1,0,13,114,$Moves`n" +
            "$Used`nbattleover=0`nenemyparty=wild`nenemytypes=Water|Ground`nplayerstages=0:0:0:0:0:0:0`nenemystages=$Stages`n"))
    }
    function Get-Shown([string[]]$Names) { ($Names | ForEach-Object { $c = $controls[$_]; if ($c.Inlines.Count) { @($c.Inlines | ForEach-Object { $_.Text }) -join '' } else { $c.Text } }) -join ' | ' }
    $stats = 'Atk', 'Def', 'Spa', 'Spd', 'Spe', 'Acc', 'Eva' | ForEach-Object { "EnemyStat$_" }
    function Assert-Shown([string[]]$Names, [string]$Expected, [string]$Why) {
        $found = Get-Shown $Names
        if ($found -cne $Expected) { throw "${Why}: '$found' instead of '$Expected'" }
    }
    function Invoke-Click([bool]$Checked) {
        $controls.HideEnemy.IsChecked = $Checked
        $controls.HideEnemy.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
    }
    $rows = 1..4 | ForEach-Object { "EnemyMove$_" }
    $mine = 'StatAtk', 'StatBst', 'PlayerDetails', 'PlayerAbility', 'Move1', 'MovePp1'

    # La casella è subito sotto «Aggancia a mGBA» e all'inizio è spenta: si vede tutto come sempre.
    $boxes = $controls.HideEnemy.Parent.Children
    if ($boxes.IndexOf($controls.HideEnemy) -ne $boxes.IndexOf($window.FindName('DockToMgba')) + 1) { throw 'The box is not right below Dock to mGBA' }
    if ($controls.HideEnemy.IsChecked) { throw 'On before anybody turned it on' }
    Write-Live; Update-Overlay
    $visible = Get-Shown ($stats + 'EnemyStatBst', 'EnemyDetails', 'EnemyAbility', 'EnemyAbilityDescription' + $rows)
    Assert-Shown $stats '23 | 20 | 24 | 16 | 31 | 100% | 100%' 'Off: stats'
    Assert-Shown ($rows + 'EnemyMovePp1') 'SURF | MORSO | — | — | 15 / 15' 'Off: moves'
    $own = Get-Shown $mine

    # Accesa: spariscono anche i colori della natura e la descrizione della mossa scelta. PS, oggetto, livello e tipi restano, e il tuo Pokémon non cambia.
    Select-MoveDescription $controls.EnemyMove1.Tag
    Invoke-Click $true
    if ([IO.File]::ReadAllText((Join-Path $appRoot 'hide-enemy-info.txt')) -cne 'on') { throw 'Choice not saved' }
    Assert-Shown ($stats + 'EnemyStatBst') '? | ? | ? | ? | ? | ? | ? | ?' 'On: stats'
    Assert-Shown 'EnemyDetails', 'EnemyAbility', 'EnemyAbilityDescription' 'Natura: ? | Abilità: ? | ' 'On: nature and ability'
    foreach ($label in 'Atk', 'Def', 'Spa', 'Spd', 'Spe') { if ("$($controls["EnemyStat${label}Label"].Foreground)" -ne '#FFD4E5FF') { throw "The color of $label tells the nature" } }
    # Quattro righe anche se ne conosce due: non si deve capire nemmeno quante sono.
    Assert-Shown ($rows + 'EnemyMoveType1', 'EnemyMoveClass1', 'EnemyMoveData1', 'EnemyMovePp1') '? | ? | ? | ? | — | — | — / — | —' 'On: moves before they are used'
    if ($script:selectedMove -or $controls.EnemyMove1.Tag) { throw 'The description of a hidden move can still be read' }
    Assert-Shown 'EnemyName', 'EnemyLevel', 'EnemyHp', 'EnemyItem' 'GASTRODON | LV.11 | PS 30/35 | Oggetto #13' 'On: what is not hidden'
    if ((Get-Shown $mine) -cne $own) { throw 'Your own Pokémon changed' }

    # Solo le frecce, con i colori e il numero di sempre.
    Write-Live '2:0:0:-1:0:-6:1'; Update-Overlay
    Assert-Shown $stats '? ▲▲ | ? | ? | ? ▼ | ? | ? ▼▼▼▼▼▼ | ? ▲' 'Raised and lowered stats'
    $colors = "$($controls.EnemyStatAtk.Inlines.LastInline.Foreground) $($controls.EnemyStatSpd.Inlines.LastInline.Foreground)"
    if ($colors -ne '#FF4CEB76 #FFFF5A5A') { throw "Green when raised, red when lowered: $colors" }

    # Una mossa compare quando la usa, al suo posto; con un avversario nuovo si ricomincia.
    Write-Live -Used 'enemyused=44'; Update-Overlay
    Assert-Shown ($rows + 'EnemyMoveType2', 'EnemyMovePp2') '? | MORSO | ? | ? | BUIO | 25 / 25' 'A move that was used'
    Write-Live -Used 'enemyused=44,57'; Update-Overlay
    Assert-Shown $rows 'SURF | MORSO | ? | ?' 'Two moves that were used'
    Write-Live -Name 'QUAGSIRE'; Update-Overlay
    Assert-Shown $rows '? | ? | ? | ?' 'New opponent with the same moves'
    Write-Live -Used 'frame=2'; Update-Overlay
    Assert-Shown $rows '? | ? | ? | ?' 'Older bridge: nothing says which moves were used'

    # Con mGBA in pausa il file è fermo, ma la casella agisce lo stesso; un avversario non più a schermo invece non torna.
    Write-Live; Update-Overlay
    [IO.File]::SetLastWriteTimeUtc($livePath, [DateTime]::UtcNow.AddMinutes(-1))
    Invoke-Click $false
    if ((Get-Shown ($stats + 'EnemyStatBst', 'EnemyDetails', 'EnemyAbility', 'EnemyAbilityDescription' + $rows)) -cne $visible) { throw 'Off again while paused: not everything is back' }
    Invoke-Click $true
    Assert-Shown ($stats + $rows) '? | ? | ? | ? | ? | ? | ? | ? | ? | ? | ?' 'On again while paused'
    Clear-EnemyMon; Invoke-Click $false
    Assert-Shown 'EnemyName', 'EnemyMove1', 'EnemyStatAtk' "NESSUN AVVERSARIO | — | —" 'An old battle came back'

    # Se la scelta non si salva la casella torna com'era; salvata, si ritrova riaprendo il tracker.
    Invoke-Click $true
    $lock = [IO.File]::Open((Join-Path $appRoot 'hide-enemy-info.txt'), 'Open', 'Read', 'None')
    try { Invoke-Click $false } finally { $lock.Dispose() }
    if (-not $controls.HideEnemy.IsChecked) { throw 'The box shows a choice that was not saved' }
    [IO.File]::WriteAllText((Join-Path $appRoot 'language.txt'), 'en')
    . $copy
    function Set-PokemonSprite { }
    if (-not $controls.HideEnemy.IsChecked -or $controls.HideEnemy.Content -cne 'Hide enemy info') { throw 'Lost after reopening the tracker, or not in English' }
    Write-Live -Used 'enemyused=57'; Update-Overlay
    Assert-Shown (@('EnemyDetails', 'EnemyAbility') + $rows) 'Nature: ? | Ability: ? | SURF | ? | ? | ?' 'Reopened in English'
    'Hide enemy info: position, saved choice, stats, nature, ability, arrows, used moves, older bridge and paused emulator OK'
} finally { Remove-Item -LiteralPath $temp -Recurse -Force -ErrorAction SilentlyContinue }
