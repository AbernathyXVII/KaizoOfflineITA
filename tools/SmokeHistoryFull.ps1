# Executed in the generated overlay's scope. All paths point to the sandbox.
$ErrorActionPreference = 'Stop'
function Set-PokemonSprite { param($PokemonName, $Shiny, $ControlName) }
function Assert-Smoke($condition, [string]$message) { if (-not $condition) { throw $message } }
function Render-Smoke([string]$name) {
    $window.UpdateLayout()
    $visual = $window.Content
    $width = [int][Math]::Ceiling($visual.ActualWidth)
    $height = [int][Math]::Ceiling($visual.ActualHeight)
    Assert-Smoke ($width -gt 100 -and $height -gt 100) "Invalid layout dimensions: $width x $height"
    $bitmap = [Windows.Media.Imaging.RenderTargetBitmap]::new($width, $height, 96, 96, [Windows.Media.PixelFormats]::Pbgra32)
    $bitmap.Render($visual)
    $encoder = [Windows.Media.Imaging.PngBitmapEncoder]::new()
    $encoder.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($bitmap))
    $stream = [IO.File]::Create((Join-Path $env:SMOKE_EXTRAS_ROOT ($name + '.png')))
    try { $encoder.Save($stream) } finally { $stream.Dispose() }
}
$timer.Stop()
$window.ShowInTaskbar = $false
$window.WindowStartupLocation = 'Manual'; $window.Left = -30000; $window.Top = -30000
$window.Width = 1100; $window.Height = 850
$window.Show(); $window.UpdateLayout()
Assert-Smoke ($script:trackerExtras.Buttons.Count -eq 11) 'Expected eleven buttons'
foreach ($key in @('tracker','guide','evo','mega','points','clipboard','heals','pokedex','eggs','eggBag','history')) {
    Assert-Smoke ($script:trackerExtras.Buttons[$key].IsEnabled) "Disabled button $key"
    $button = $script:trackerExtras.Buttons[$key]
    $button.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
    Assert-Smoke ($script:trackerExtras.ActiveView -eq $key) "Could not open $key"
    if ($key -ne 'tracker') { Assert-Smoke ($script:trackerExtras.Content.Child -is [Windows.UIElement]) "Missing content for $key" }
    $window.UpdateLayout()
    $pos = $controls.ExtrasNavigation.TranslatePoint([Windows.Point]::new(0,0), $window.Content)
    Write-Output "NAV $key y=$($pos.Y) h=$($controls.ExtrasNavigation.ActualHeight) screen=$($window.Content.ActualHeight)"
    Assert-Smoke (($pos.Y + $controls.ExtrasNavigation.ActualHeight) -le ($window.Content.ActualHeight + 1)) "Navigation clipped in $key"
    Render-Smoke $key
}
$fixture = @'
version=85
status=active
bridge=mGBA
starterpreview=0:AMPHAROS
rivalstarter=2:BASTIODON
frame=42
player=PIKACHU,25,8,22,25,16,15,14,13,20,0,0,0,1,1:15:15:FLAMETHROWER:0;2:10:10:GROWL:1;3:20:20:THUNDERBOLT:2
enemy=BULBASAUR,1,8,20,24,12,12,12,12,12,0,0,0,1,
playertypes=Electric
enemytypes=Grass|Poison
learnlevels=8:16:24
weather=sunny
playerstatus=poison:confusion
enemystatus=
'@
[IO.File]::WriteAllText($livePath, $fixture, [Text.UTF8Encoding]::new($false))
Update-Overlay
Assert-Smoke ($controls.StarterPreview.Text -like '*LEFT*AMPHAROS*RIVAL*RIGHT*BASTIODON*') 'Rival preview missing from active snapshot'
Assert-Smoke ($controls.PlayerName.Text -eq 'PIKACHU') "Snapshot player failed: $($controls.BridgeHint.Text)"
Assert-Smoke ($controls.PlayerLevel.Text -eq 'LV.8') 'Level missing'
Assert-Smoke ($controls.PlayerHp.Text -eq 'HP 22/25') 'HP missing'
Assert-Smoke ($controls.EnemyName.Text -eq 'BULBASAUR') 'Snapshot enemy failed'
Assert-Smoke (@($script:latestCoverageMoves).Count -eq 2) "Coverage did not receive snapshot moves: $(@($script:latestCoverageMoves).Count)"
Show-TrackerExtrasView -State $script:trackerExtras -Key 'clipboard'
Assert-Smoke ($script:coveragePanel.Rows.Grass.Text -match 'x2') 'Coverage did not show Fire versus Grass'
Render-Smoke 'coverage-live'
$fixture = $fixture.Replace('1:15:15:FLAMETHROWER:0;2:10:10:GROWL:1;3:20:20:THUNDERBOLT:2', '1:35:35:TACKLE:0')
[IO.File]::WriteAllText($livePath, $fixture, [Text.UTF8Encoding]::new($false))
Update-Overlay
Assert-Smoke (@($script:latestCoverageMoves).Count -eq 1) 'Coverage did not refresh after changed moves'
Assert-Smoke ($script:coveragePanel.Rows.Ghost.Text -match 'x0') 'Coverage panel not refreshed for normal immunity'
Show-TrackerExtrasView -State $script:trackerExtras -Key 'tracker'
Render-Smoke 'tracker-live'
$window.Close()
Write-Output 'Full overlay smoke: ten pages, offline rendering, fresh snapshot and live coverage update passed.'
