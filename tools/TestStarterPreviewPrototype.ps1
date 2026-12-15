Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
$ErrorActionPreference = 'Stop'
$root = Join-Path $PSScriptRoot '..'
$tokens = $null; $errors = $null
$ast = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $root 'LiveOverlay-StarterPreview.ps1'), [ref]$tokens, [ref]$errors)
if ($errors.Count) { throw $errors[0] }
$assignment = $ast.Find({ param($node) $node -is [System.Management.Automation.Language.AssignmentStatementAst] -and $node.Left.Extent.Text.EndsWith('$xaml') }, $true)
if ($null -eq $assignment) { throw 'XAML missing' }
Invoke-Expression $assignment.Extent.Text
$fn = $ast.Find({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Set-StarterPreview' }, $true)
if ($null -eq $fn) { throw 'Preview function missing' }
Invoke-Expression $fn.Extent.Text
$fn = $ast.Find({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Update-Overlay' }, $true)
if ($null -eq $fn) { throw 'Update function missing' }
Invoke-Expression $fn.Extent.Text
$window = [Windows.Markup.XamlReader]::Load([System.Xml.XmlNodeReader]::new($xaml))
$controls = @{ StarterPreview = $window.FindName('StarterPreview') }
if ($null -eq $controls.StarterPreview) { throw 'Preview label missing' }
foreach ($test in @(@('0:HOUNDSTONE', 'LEFT', 'HOUNDSTONE'), @('1:FLABÉBÉ', 'CENTER', 'FLABÉBÉ'), @('2:NIDORAN♀', 'RIGHT', 'NIDORAN♀'))) {
    Set-StarterPreview $test[0]
    if ($controls.StarterPreview.Visibility -ne 'Visible' -or $controls.StarterPreview.Text -notlike "*$($test[1])*" -or $controls.StarterPreview.Text -notlike "*$($test[2])*") { throw "Invalid preview: $($test[0])" }
}
foreach ($bad in @('', '9:NAME', '1:', "2:NAME`nINJECTED", '0:ONE,TWO')) {
    Set-StarterPreview $bad
    if ($controls.StarterPreview.Visibility -ne 'Collapsed') { throw "Invalid payload accepted: $bad" }
}
$controls.LiveState = $window.FindName('LiveState')
$controls.BridgeHint = $window.FindName('BridgeHint')
$controls.LastUpdate = $window.FindName('LastUpdate')
function Parse-Mon($value) { return $null }
function Clear-LiveMon { }
$script:missingPlayerSinceUtc = $null
$bridgeStaleAfterSeconds = 10
$livePath = Join-Path ([System.IO.Path]::GetTempPath()) ("starter-preview-test-" + [guid]::NewGuid().ToString() + '.txt')
try {
    [IO.File]::WriteAllText($livePath, "version=1`nstatus=active_no_player`nbridge=mGBA`nplayer=`nenemy=`nstarterpreview=0:HOUNDSTONE`n")
    Update-Overlay
    if ($controls.StarterPreview.Visibility -ne 'Visible' -or $controls.StarterPreview.Text -notlike '*LEFT*HOUNDSTONE*') { throw 'Preview missing during player-less state' }
    [IO.File]::WriteAllText($livePath, "version=1`nstatus=reset`nbridge=mGBA`nplayer=`nenemy=`n")
    Update-Overlay
    if ($controls.StarterPreview.Visibility -ne 'Collapsed') { throw 'Preview survived reset' }
    [IO.File]::WriteAllText($livePath, "version=1`nstatus=active_no_player`nbridge=mGBA`nplayer=`nenemy=`nstarterpreview=1:FLABÉBÉ`n")
    Update-Overlay
    if ($controls.StarterPreview.Visibility -ne 'Visible' -or $controls.StarterPreview.Text -notlike '*FLABÉBÉ*') { throw 'UTF-8 preview missing or corrupted' }
    [IO.File]::SetLastWriteTimeUtc($livePath, [DateTime]::UtcNow.AddSeconds(-20))
    Update-Overlay
    if ($controls.StarterPreview.Visibility -ne 'Collapsed') { throw 'Preview survived stale bridge' }
} finally {
    Remove-Item -LiteralPath $livePath -ErrorAction SilentlyContinue
}
$window.Close()
Write-Output 'Preview XAML and positions, UTF-8, no-player refresh, reset and stale clearing OK'
