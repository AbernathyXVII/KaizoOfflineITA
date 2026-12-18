# Barra accanto a quella dell'avversario: il tuo Pokémon, se ha una Mega e in quale città trovi la megapietra.
$ErrorActionPreference = 'Stop'
$temp = Join-Path ([IO.Path]::GetTempPath()) ("kaizo-mymega-" + [Guid]::NewGuid())
New-Item -ItemType Directory -Path $temp | Out-Null
$env:LOCALAPPDATA = $temp
try {
    $source = [IO.File]::ReadAllText((Join-Path $PSScriptRoot '..\LiveOverlay.ps1')).Replace('$PSScriptRoot', "'$(Join-Path $PSScriptRoot '..')'")
    $source = $source.Substring(0, $source.IndexOf('$timer = New-Object Windows.Threading.DispatcherTimer'))
    $copy = Join-Path $temp 'overlay.ps1'
    [IO.File]::WriteAllText($copy, $source, (New-Object Text.UTF8Encoding($true)))
    . $copy
    function Set-PokemonSprite { }   # niente download nella prova

    function Write-Live($Name, $Species, $Hp = 48, $Enemy = '') {
        $player = "$Name,$Species,30,$Hp,48,16,20,11,21,13,14,0,0,36,"
        [IO.File]::WriteAllText($livePath, "version=1`nbridge=mGBA`nframe=1`nstatus=active`ndiagnostic=`nplayer=$player`nenemy=$Enemy`nbattleover=0`nenemyparty=`nrunover=0`nretry=0`n")
        Update-Overlay
    }
    function Assert-Bar($Expected, $Why) {
        $text = (@($controls.MyMega.Inlines) | ForEach-Object { $_.Text }) -join ''
        if ($text -ne $Expected) { throw "${Why}: '$text' instead of '$Expected'" }
    }
    $inBattle = 'ARCHEOPS,567,8,51,51,15,21,22,9,19,3,0,0,94,'

    Update-Overlay
    Assert-Bar 'Il mio Pokémon   —' 'No bridge file'
    Write-Live 'MUDKIP' 258
    Assert-Bar 'Il mio Pokémon   MUDKIP · nessuna Mega' 'Pokémon without a Mega'
    Write-Live 'CHARIZARD' 6
    $charizard = 'Il mio Pokémon   CHARIZARD · Mega: Charizardite Y ad Aranciopoli, Charizardite X a Lavandonia'
    Assert-Bar $charizard 'Two stones in two cities'
    if (@($controls.MyMega.Inlines)[2].Foreground.ToString() -ne '#FFD8F46B') { throw 'The Mega is not highlighted' }
    Write-Live 'CHARIZARD' 907 -Enemy $inBattle
    Assert-Bar $charizard 'Mega Evolution in battle changed the line'
    Write-Live 'CHARIZARD' 6
    Assert-Bar $charizard 'Back from the battle'
    Write-Live 'MEWTWO' 150
    Assert-Bar 'Il mio Pokémon   MEWTWO · Mega: Mewtwoite X e Mewtwoite Y a Zafferanopoli' 'Two stones in one city'
    Write-Live 'DITTO' 132
    Write-Live 'DITTO' 6 -Enemy $inBattle
    Assert-Bar 'Il mio Pokémon   DITTO · nessuna Mega' 'Transform gave Ditto a Mega'
    Write-Live 'DITTO' 132 -Hp 0
    Assert-Bar 'Il mio Pokémon   —' 'Fainted Pokémon still shown'
    $global:TrackerLanguage = 'en'
    Write-Live 'ABSOL' 359
    Assert-Bar 'My Pokémon   ABSOL · Mega: Absolite in Cerulean, Absolite Z in Vermilion' 'English'
    Write-Output 'My Pokémon bar: no Mega, stones and cities, Mega Evolution and Transform in battle, KO and English OK'
} finally {
    Remove-Item -LiteralPath $temp -Recurse -Force -ErrorAction SilentlyContinue
}
