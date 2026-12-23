# Il nome sopra lo sprite, i tipi accanto uno sopra l'altro e la stellina blu a destra del nome quando il tuo Pokémon o quello avversario è shiny.
$ErrorActionPreference = 'Stop'
$temp = Join-Path ([IO.Path]::GetTempPath()) ("kaizo-star-" + [Guid]::NewGuid())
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

    function Get-Mon([string]$Name, [int]$Shiny, [int]$Level = 36, [int]$Species = 254) { "$Name,$Species,$Level,100,110,90,70,110,85,120,0,$Shiny,0,65,11:9:10:LEAF BLADE:0" }
    function Write-Live([string]$Player, [string]$Enemy) {
        $lines = @('version=1', 'bridge=mGBA', 'frame=1', 'status=active', "player=$Player", "enemy=$Enemy", "battleover=$(if ($Enemy) { 0 } else { 1 })", 'enemyparty=', 'enemytypes=', 'playertypes=Grass')
        [IO.File]::WriteAllText($livePath, ($lines -join "`n") + "`n")
        Update-Overlay
        $window.Content.Measure([Windows.Size]::new(1084, 811)); $window.Content.Arrange([Windows.Rect]::new(0, 0, 1084, 811)); $window.Content.UpdateLayout()
    }
    function Get-Box($Item) { if ($Item -is [string]) { $Item = $controls[$Item] }; $Item.TransformToAncestor($window.Content).TransformBounds([Windows.Rect]::new(0, 0, $Item.ActualWidth, $Item.ActualHeight)) }
    function Assert-Star([string]$Side, [bool]$Expected, [string]$Why) {
        $star = $controls["${Side}Shiny"]
        if (($star.Visibility -eq 'Visible') -ne $Expected) { throw "${Why}: the star of $Side is $($star.Visibility)" }
        if (-not $Expected) { return }
        $name = Get-Box "${Side}Name"; $box = Get-Box "${Side}Shiny"; $level = Get-Box "${Side}Level"
        if ($box.Left -lt $name.Right -or $box.Right -gt $level.Left) { throw "${Why}: star at $($box.Left)-$($box.Right), name up to $($name.Right), level from $($level.Left)" }
        if ([Math]::Abs(($box.Top + $box.Bottom) - ($name.Top + $name.Bottom)) -gt 4) { throw "${Why}: the star is not on the line of the name" }
        if ($star.Foreground.Color.B -le $star.Foreground.Color.R -or $star.Foreground.Color.B -le $star.Foreground.Color.G) { throw "${Why}: the star is not blue" }
    }

    Write-Live (Get-Mon 'SCEPTILE' 0) (Get-Mon 'GASTRODON' 0)
    Assert-Star 'Player' $false 'Normal Pokemon'; Assert-Star 'Enemy' $false 'Normal Pokemon'
    $plain = Get-Box 'PlayerName'
    foreach ($width in 1084, 964) {   # finestra normale e alla larghezza minima
        foreach ($side in 'Player', 'Enemy') { Set-PokemonTypes "${side}Types" 'Bug|Electric' }
        $window.Content.Measure([Windows.Size]::new($width, 811)); $window.Content.Arrange([Windows.Rect]::new(0, 0, $width, 811)); $window.Content.UpdateLayout()
        foreach ($side in 'Player', 'Enemy') {
            $name = Get-Box "${side}Name"; $sprite = Get-Box $controls["${side}Sprite"].Parent; $first, $second = $controls["${side}Types"].Children | ForEach-Object { Get-Box $_ }
            if ($name.Bottom -gt $sprite.Top -or [Math]::Abs($name.Left - $sprite.Left) -gt 1) { throw "The name of $side ($name) is not above the sprite ($sprite) at $width" }
            if ($first.Bottom -gt $second.Top -or $first.Left -ne $second.Left -or $first.Left -lt $sprite.Right -or $first.Right -gt (Get-Box "${side}StatusBadge").Left) { throw "The types of $side ($first, $second) are not one above the other beside the sprite ($sprite) at $width" }
        }
    }
    Write-Live (Get-Mon 'SCEPTILE' 1) (Get-Mon 'GASTRODON' 0)
    Assert-Star 'Player' $true 'Your shiny'; Assert-Star 'Enemy' $false 'Your shiny'
    if ([Math]::Abs((Get-Box 'PlayerName').Height - $plain.Height) -gt 0.1) { throw 'The star changes the size of the name' }
    Write-Live (Get-Mon 'SCEPTILE' 1 36 927) (Get-Mon 'GASTRODON' 0)
    Assert-Star 'Player' $true 'After the Mega Evolution'
    Write-Live (Get-Mon 'SCEPTILE' 0) (Get-Mon 'GASTRODON' 1)
    Assert-Star 'Player' $false 'Shiny opponent'; Assert-Star 'Enemy' $true 'Shiny opponent'
    Write-Live (Get-Mon 'CORVIKNIGH' 1 100) (Get-Mon 'CRABOMINAB' 1 100)
    Assert-Star 'Player' $true 'Long names'; Assert-Star 'Enemy' $true 'Long names'
    Write-Live (Get-Mon 'SCEPTILE' 1) ''
    Assert-Star 'Player' $true 'Out of battle'; Assert-Star 'Enemy' $false 'Out of battle'
    $script:missingPlayerSinceUtc = [DateTime]::UtcNow.AddSeconds(-2)   # il tracker tiene i dati per un secondo
    Write-Live '' ''
    Assert-Star 'Player' $false 'No Pokemon'
    Write-Output 'Name above the sprite, types beside it and shiny star: player, opponent, Mega Evolution, long names, end of battle and no Pokemon OK'
} finally {
    Remove-Item -LiteralPath $temp -Recurse -Force -ErrorAction SilentlyContinue
}
