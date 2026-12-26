# Precisione ed evasione sotto BST: 100% a inizio lotta, percentuale e frecce quando cambiano, trattino fuori dalla lotta o con un bridge vecchio.
$ErrorActionPreference = 'Stop'
$temp = Join-Path ([IO.Path]::GetTempPath()) ("kaizo-stages-" + [Guid]::NewGuid())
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

    # ATT, precisione ed evasione dei due lati, come si leggono nel tracker: i pezzi colorati, perché .Text resta quello scritto per ultimo.
    function Assert-Stats([string]$PlayerStages, [string]$EnemyStages, [string]$Expected, [string]$Why, [string]$Opponent = 'GASTRODON,423,11,11,35,23,20,23,16,30,0,0,0,160,') {
        $lines = 'version=1', 'bridge=mGBA', 'frame=1', 'status=active', 'player=SCEPTILE,254,16,49,62,53,33,26,41,21,3,0,0,127,', "enemy=$Opponent", "battleover=$(if ($Opponent) { 0 } else { 1 })", 'enemyparty=', "playerstages=$PlayerStages", "enemystages=$EnemyStages"
        [IO.File]::WriteAllText($livePath, ($lines -join "`n") + "`n")
        Update-Overlay
        $found = ('StatAtk', 'StatAcc', 'StatEva', 'EnemyStatAtk', 'EnemyStatAcc', 'EnemyStatEva' | ForEach-Object { @($controls[$_].Inlines | ForEach-Object { $_.Text }) -join '' }) -join ' | '
        if ($found -ne $Expected) { throw "${Why}: '$found' instead of '$Expected'" }
    }
    Assert-Stats '0:0:0:0:0:0:0' '0:0:0:0:0:0:0' '53 | 100% | 100% | 23 | 100% | 100%' 'Start of a battle'
    Assert-Stats '0:0:0:0:0:-1:0' '0:0:0:0:0:0:1' '53 | (75%) 100% ▼ | 100% | 23 | 100% | (133%) 100% ▲' 'After Sand Attack on you and Double Team of the opponent'
    $colors = "$($controls.StatAcc.Inlines.FirstInline.Foreground) $($controls.EnemyStatEva.Inlines.FirstInline.Foreground)"
    if ($colors -ne '#FFFF5A5A #FF4CEB76') { throw "Red when lowered, green when raised: $colors" }
    Assert-Stats '2:0:0:0:0:-6:6' '-1:0:0:0:0:-4:-5' '(106) 53 ▲▲ | (33%) 100% ▼▼▼▼▼▼ | (300%) 100% ▲▲▲▲▲▲ | (15) 23 ▼ | (43%) 100% ▼▼▼▼ | (36%) 100% ▼▼▼▼▼' 'Limits and percentages of the ROM'
    Assert-Stats '2:0:0:0:0' '0:0:0:0:0' '(106) 53 ▲▲ | — | — | 23 | — | —' 'Older bridge: only the five stats'
    Assert-Stats '0:0:0:0:0:-1:0' '0:0:0:0:0:7:0' '53 | (75%) 100% ▼ | 100% | 23 | — | —' 'A stage outside the limits is not shown'
    Assert-Stats '' '' '53 | — | — | — | — | —' 'After the battle' ''
    Write-Output 'Battle stages: accuracy and evasion of both sides, colors, ROM percentages, older bridge, invalid values and out of battle OK'
} finally {
    Remove-Item -LiteralPath $temp -Recurse -Force -ErrorAction SilentlyContinue
}
