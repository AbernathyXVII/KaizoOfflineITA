# Con battleover=1 (fuga, cattura, ultimo avversario KO) il pannello avversario si svuota subito; senza, resta l'attesa di un secondo.
$ErrorActionPreference = 'Stop'
$temp = Join-Path ([IO.Path]::GetTempPath()) ("kaizo-battleover-" + [Guid]::NewGuid())
New-Item -ItemType Directory -Path $temp | Out-Null
$env:LOCALAPPDATA = $temp
try {
    $source = [IO.File]::ReadAllText((Join-Path $PSScriptRoot '..\LiveOverlay.ps1')).Replace('$PSScriptRoot', "'$(Join-Path $PSScriptRoot '..')'")
    $source = $source.Substring(0, $source.IndexOf('$timer = New-Object Windows.Threading.DispatcherTimer'))
    $copy = Join-Path $temp 'overlay.ps1'
    [IO.File]::WriteAllText($copy, $source, (New-Object Text.UTF8Encoding($true)))
    . $copy
    function Set-PokemonSprite { }   # niente download nella prova
    $livePath = Join-Path $temp 'KaizoIronmonRunDesk\vbam-live.txt'
    function Write-Live($player, $enemy, $over) {
        $text = "version=1`nbridge=mGBA`nframe=1`nstatus=active`ndiagnostic=`nstarterpreview=`nrivalstarter=`nplayer=$player`nenemy=$enemy`nbattleover=$over`n"
        [IO.File]::WriteAllText($livePath, $text)
        Update-Overlay
    }
    $cloyster = 'CLOYSTER,91,8,48,48,16,20,11,21,13,14,0,0,36,'
    $archeops = 'ARCHEOPS,567,8,51,51,15,21,22,9,19,3,0,0,94,'

    Write-Live $cloyster $archeops 0
    if ($controls.EnemyName.Text -ne 'ARCHEOPS') { throw "Enemy not shown: $($controls.EnemyName.Text)" }
    # Lotta ancora in corso, avversario letto a metà: resta per l'attesa di un secondo.
    Write-Live $cloyster '' 0
    if ($controls.EnemyName.Text -ne 'ARCHEOPS') { throw 'Enemy cleared without the one-second wait' }
    # Lotta finita: via subito.
    Write-Live $cloyster '' 1
    if ($controls.EnemyName.Text -ne 'NESSUN AVVERSARIO') { throw "Enemy still shown after the battle: $($controls.EnemyName.Text)" }
    Write-Output 'Battle over: the opponent clears at once, a missing opponent mid-battle keeps the one-second wait OK'
} finally {
    Remove-Item -LiteralPath $temp -Recurse -Force -ErrorAction SilentlyContinue
}
