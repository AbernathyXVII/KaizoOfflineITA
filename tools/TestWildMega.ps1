$ErrorActionPreference = 'Stop'
$temp = Join-Path ([IO.Path]::GetTempPath()) ('kaizo-wild-mega-' + [Guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($temp)
$env:LOCALAPPDATA = $temp
try {
    $src = [IO.File]::ReadAllText((Join-Path $PSScriptRoot '..\LiveOverlay.ps1')).Replace('$PSScriptRoot', "'$(Join-Path $PSScriptRoot '..')'")
    $src = $src.Substring(0, $src.IndexOf('$timer = New-Object Windows.Threading.DispatcherTimer'))
    $copy = Join-Path $temp 'overlay.ps1'
    [IO.File]::WriteAllText($copy, $src, [Text.UTF8Encoding]::new($true))
    . $copy
    function Set-PokemonSprite { }
    function Get-PokeBallImages { return $null }
    function Write-Frame([string]$party,[string]$enemy,[string]$status='active') {
        $text = "version=1`nbridge=mGBA`nframe=1`nstatus=$status`nplayer=MUDKIP,258,8,48,48,16,20,11,21,13,14,0,0,36,`nenemy=$enemy`nenemyparty=$party`nwildconfirmed=$(if ($party -eq 'wild') { 1 } else { 0 })`nrunover=0`n"
        [IO.File]::WriteAllText($livePath, $text)
        Update-Overlay
    }
    $charizard = 'CHARIZARD,6,8,48,48,16,20,11,21,13,14,0,0,36,'
    $mudkip = 'MUDKIP,258,8,48,48,16,20,11,21,13,14,0,0,36,'
    Write-Frame 'wild' $charizard
    if ($controls.WildMega.Visibility -ne 'Visible' -or $controls.WildMega.Text -notlike '*Mega disponibile*') { throw 'Wild Charizard should have Mega' }
    # La barra può essere stretta: il testo deve andare a capo senza uscire.
    $controls.OpponentParty.Measure([Windows.Size]::new(160, [double]::PositiveInfinity))
    $height = $controls.OpponentParty.DesiredSize.Height
    $controls.OpponentParty.Arrange([Windows.Rect]::new(0,0,160,$height))
    $where = $controls.WildMega.TranslatePoint([Windows.Point]::new(0,0), $controls.OpponentParty)
    if ($where.X -lt 0 -or ($where.X + $controls.WildMega.ActualWidth) -gt 160 -or ($where.Y + $controls.WildMega.ActualHeight) -gt ($height + 0.1)) { throw 'Mega label clipped in a narrow bar' }
    $snapshot = [IO.File]::ReadAllText($livePath).Replace("wildconfirmed=1`n", '')
    [IO.File]::WriteAllText($livePath, $snapshot)
    Update-Overlay
    if ($controls.WildMega.Visibility -ne 'Collapsed') { throw 'Unconfirmed wild encounter must not show Mega' }
    Write-Frame 'wild' 'RAYQUAZA,384,8,48,48,16,20,11,21,13,14,0,0,36,'
    if ($controls.WildMega.Visibility -ne 'Visible' -or $controls.WildMega.Text -notlike '*Mega disponibile*') { throw 'Wild Rayquaza has a Mega without a Mega Stone' }
    Write-Frame 'wild' 'SLOWBRO,80,8,48,48,16,20,11,21,13,14,0,0,36,'
    if ($controls.WildMega.Text -notlike '*Mega disponibile*') { throw 'Standard Slowbro has a Mega' }
    Write-Frame 'wild' 'SLOWBRO,978,8,48,48,16,20,11,21,13,14,0,0,36,'
    if ($controls.WildMega.Text -notlike '*nessuna Mega*') { throw 'Galarian Slowbro must not inherit the Mega of the standard form' }
    Write-Frame 'wild' 'SLOWBRO,913,8,48,48,16,20,11,21,13,14,0,0,36,'
    if ($controls.WildMega.Text -notlike '*Mega disponibile*') { throw 'Already Mega Slowbro must be recognized' }
    Write-Frame 'wild' 'YANMEGA,469,8,48,48,16,20,11,21,13,14,0,0,36,'
    if ($controls.WildMega.Text -notlike '*nessuna Mega*') { throw 'Yanmega is not a Mega form' }
    Write-Frame 'wild' $mudkip
    if ($controls.WildMega.Visibility -ne 'Visible' -or $controls.WildMega.Text -notlike '*nessuna Mega*') { throw 'Wild Mudkip should have no Mega' }
    Write-Frame 'trainer:1,0' $charizard
    if ($controls.WildMega.Visibility -ne 'Collapsed') { throw 'Trainer must never display wild Mega' }
    Write-Frame 'wild' 'UNKNOWNSPECIES,3200,8,48,48,16,20,11,21,13,14,0,0,36,'
    if ($controls.WildMega.Text -ne '· Mega: —') { throw 'Unknown species must not be reported as having no Mega' }
    Write-Frame 'wild' 'MUDKIP,6,8,48,48,16,20,11,21,13,14,0,0,36,'
    if ($controls.WildMega.Text -ne '· Mega: —') { throw 'Mismatched species must not attribute another Pokemon Mega' }
    Write-Frame 'wild' 'CHÀRIZARD,6,8,48,48,16,20,11,21,13,14,0,0,36,'
    if ($controls.WildMega.Text -notlike '*Mega disponibile*') { throw 'Accented name should be normalized' }
    [IO.File]::SetLastWriteTimeUtc($livePath, [DateTime]::UtcNow.AddSeconds(-120))
    Update-Overlay
    if ($controls.WildMega.Visibility -ne 'Collapsed') { throw 'Stale data must hide wild Mega' }
    Write-Frame '' ''
    if ($controls.WildMega.Visibility -ne 'Collapsed') { throw 'No enemy must hide wild Mega' }
    Write-Frame 'wild' ''
    if ($controls.WildMega.Visibility -ne 'Collapsed') { throw 'Unknown enemy must not assert Mega' }
    Write-Frame 'wild' $charizard 'read_error'
    if ($controls.WildMega.Visibility -ne 'Collapsed') { throw 'Read errors must hide wild Mega' }
    $global:TrackerLanguage = 'en'
    Write-Frame 'wild' $charizard
    if ($controls.WildMega.Text -notlike '*Mega available*') { throw 'English wild Mega label missing' }
    'Wild Mega availability, trainer exclusion, absent data and English OK'
} finally {
    $resolved=[IO.Path]::GetFullPath($temp).TrimEnd([IO.Path]::DirectorySeparatorChar)
    $parent=[IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd([IO.Path]::DirectorySeparatorChar)
    if ([IO.Path]::GetDirectoryName($resolved) -cne $parent -or [IO.Path]::GetFileName($resolved) -cnotmatch '^kaizo-wild-mega-[0-9a-f]{32}$') { throw 'Unexpected test directory.' }
    if ([IO.Directory]::Exists($resolved)) { [IO.Directory]::Delete($resolved,$true) }
}
