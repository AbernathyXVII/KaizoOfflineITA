$ErrorActionPreference = 'Stop'
$temp = Join-Path ([IO.Path]::GetTempPath()) ('kaizo-home-menu-' + [Guid]::NewGuid())
New-Item -ItemType Directory -Path $temp | Out-Null
try {
$env:LOCALAPPDATA = $temp
$source = [IO.File]::ReadAllText((Join-Path $PSScriptRoot '..\LiveOverlay.ps1')).Replace('$PSScriptRoot', "'$(Join-Path $PSScriptRoot '..')'")
$source = $source.Substring(0, $source.IndexOf('$timer = New-Object Windows.Threading.DispatcherTimer'))
$copy = Join-Path $temp 'overlay.ps1'
[IO.File]::WriteAllText($copy, $source, [Text.UTF8Encoding]::new($true))
. $copy
$script:seenUrls = [Collections.Generic.List[string]]::new()
function Get-SpriteFile([string]$Path, [string]$Url) { $script:seenUrls.Add($Url); 'failed' }
function Assert-SpriteUrls([string]$Name, [bool]$Shiny, [string]$First, [string]$Second, [int]$Species = 0) {
    $script:seenUrls.Clear()
    $script:menuIconFailureUntil.Clear()
    $controls.PlayerSprite.Tag = $null
    Set-PokemonSprite -PokemonName $Name -Shiny $Shiny -ControlName 'PlayerSprite' -Species $Species
    if ($script:seenUrls.Count -lt 1 -or $script:seenUrls[0] -ne $First) { throw "Wrong primary URL for $Name : $($script:seenUrls -join ', ')" }
    if ($Second -and ($script:seenUrls.Count -lt 2 -or $script:seenUrls[1] -ne $Second)) { throw "Wrong fallback for $Name : $($script:seenUrls -join ', ')" }
}
$homeMenuUrl = 'https://resource.pokemon-home.com/battledata/img/pokei128'
$old = 'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/home'
$champions = 'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/versions/generation-ix/champions/icons'
Assert-SpriteUrls 'CHARIZARD' $false "$homeMenuUrl/icon0006_f00_s0.png" "$champions/6.png"
Assert-SpriteUrls 'CHARIZARDMEGAX' $false "$homeMenuUrl/icon0006_f01_s0.png" "$champions/10034.png"
Assert-SpriteUrls 'CALYREXICE' $false "$homeMenuUrl/icon0898_f01_s0.png" "$champions/10193.png"
Assert-SpriteUrls 'KYOGREPRIMAL' $false "$homeMenuUrl/icon0382_f01_s0.png" "$champions/10077.png"
Assert-SpriteUrls 'CHARIZARDMEGAX' $true "$champions/shiny/10034.png" "$old/shiny/10034.png"
Assert-SpriteUrls 'CHARIZARDGMAX' $false "$champions/10196.png" "$old/10196.png"
Assert-SpriteUrls 'CHARIZARD' $false "$homeMenuUrl/icon0006_f01_s0.png" "$champions/10034.png" 907
Assert-SpriteUrls 'CHARIZARD' $false "$homeMenuUrl/icon0006_f02_s0.png" "$champions/10035.png" 908
Assert-SpriteUrls 'SLOWKING' $false "$homeMenuUrl/icon0199_f01_s0.png" "$champions/10172.png" 985
Assert-SpriteUrls 'ABSOL' $false "$champions/10307.png" "$old/10307.png" 1556
Assert-SpriteUrls 'PIKACHU' $false "$homeMenuUrl/icon0025_f00_s0.png" "$champions/25.png" 907
Assert-SpriteUrls 'CHARIZARD' $false "$homeMenuUrl/icon0006_f00_s0.png" "$champions/6.png" 999999
Assert-SpriteUrls 'PIKACHU' $false "$homeMenuUrl/icon0025_f09_s0.png" "$champions/10160.png" 1022
Assert-SpriteUrls 'VIVILLON' $false "$homeMenuUrl/icon0666_f19_s0.png" "$champions/666.png" 1132
Assert-SpriteUrls 'ARCEUS' $false "$homeMenuUrl/icon0493_f01_s0.png" "$champions/493.png" 1073
Assert-SpriteUrls 'OGERPON' $false "$homeMenuUrl/icon1017_f01_s0.png" "$champions/10273.png" 1417
Assert-SpriteUrls 'ALCREMIE' $false "$homeMenuUrl/icon0869_f01_s0.png" "$champions/869.png" 1216
Assert-SpriteUrls 'SHELLOS' $false "$homeMenuUrl/icon0422_f01_s0.png" "$champions/422.png" 1062
Assert-SpriteUrls 'GASTRODON' $false "$homeMenuUrl/icon0423_f01_s0.png" "$champions/423.png" 1063
Assert-SpriteUrls 'DEERLING' $false "$homeMenuUrl/icon0585_f02_s0.png" "$champions/585.png" 1095
Assert-SpriteUrls 'SAWSBUCK' $false "$homeMenuUrl/icon0586_f03_s0.png" "$champions/586.png" 1099
$flabebeAccented = 'FLAB' + [char]0x00C9 + 'B' + [char]0x00C9
Assert-SpriteUrls $flabebeAccented $false "$homeMenuUrl/icon0669_f01_s0.png" "$champions/669.png" 1133
Assert-SpriteUrls 'FLOETTE' $false "$homeMenuUrl/icon0670_f02_s0.png" "$champions/670.png" 1138
Assert-SpriteUrls 'FLORGES' $false "$homeMenuUrl/icon0671_f04_s0.png" "$champions/671.png" 1145
Assert-SpriteUrls 'MINIOR' $false "$homeMenuUrl/icon0774_f07_s0.png" "$champions/10136.png" 1199
Assert-SpriteUrls 'ZYGARDE' $false "$homeMenuUrl/icon0718_f01_s0.png" "$champions/10181.png" 1164
$script:seenUrls.Clear()
$script:menuIconFailureUntil.Clear()
$controls.PlayerSprite.Tag = $null
Set-PokemonSprite -PokemonName 'UNOWN' -Shiny $false -ControlName 'PlayerSprite' -Species 1024
Set-PokemonSprite -PokemonName 'UNOWN' -Shiny $false -ControlName 'PlayerSprite' -Species 1025
if ($script:seenUrls -notcontains "$homeMenuUrl/icon0201_f01_s0.png" -or $script:seenUrls -notcontains "$homeMenuUrl/icon0201_f02_s0.png") { throw 'Changing same-name ROM forms did not request both icons' }
Set-PokemonSprite -PokemonName 'UNOWN' -Shiny $true -ControlName 'PlayerSprite' -Species 1025
if ($script:seenUrls -notcontains "$champions/shiny/201.png") { throw 'Changing to shiny did not request a shiny sprite' }
$script:seenUrls.Clear()
$script:fallbackPending = $true
function Get-SpriteFile([string]$Path, [string]$Url) {
    $script:seenUrls.Add($Url)
    if ($Url -eq "$old/1.png" -and $script:fallbackPending) { $script:fallbackPending = $false; return 'pending' }
    return 'failed'
}
$controls.PlayerSprite.Tag = $null
Set-PokemonSprite -PokemonName 'BULBASAUR' -Shiny $false -ControlName 'PlayerSprite'
Set-PokemonSprite -PokemonName 'BULBASAUR' -Shiny $false -ControlName 'PlayerSprite'
if (@($script:seenUrls | Where-Object { $_ -eq "$homeMenuUrl/icon0001_f00_s0.png" }).Count -ne 1 -or @($script:seenUrls | Where-Object { $_ -eq "$old/1.png" }).Count -ne 2) { throw 'Failed menu icon restarted while fallback was pending' }
'HOME menu sprite base, forms, fallback and shiny OK'
} finally {
    $resolvedTemp = [IO.Path]::GetFullPath($temp).TrimEnd([IO.Path]::DirectorySeparatorChar)
    $resolvedParent = [IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd([IO.Path]::DirectorySeparatorChar)
    if ([IO.Path]::GetDirectoryName($resolvedTemp) -eq $resolvedParent -and [IO.Path]::GetFileName($resolvedTemp) -match '^kaizo-home-menu-[0-9a-f-]{36}$') {
        Remove-Item -LiteralPath $resolvedTemp -Recurse -Force -ErrorAction SilentlyContinue
    }
}
