# Auto-save: la casella del tracker, accesa finché non la si spegne, e la run che il launcher propone di riprendere.
$ErrorActionPreference = 'Stop'
$temp = Join-Path ([IO.Path]::GetTempPath()) ("kaizo-autosave-" + [Guid]::NewGuid())
New-Item -ItemType Directory -Path $temp | Out-Null
$env:LOCALAPPDATA = $temp
$root = Join-Path $PSScriptRoot '..'
$source = [IO.File]::ReadAllText((Join-Path $root 'LiveOverlay.ps1')).Replace('$PSScriptRoot', "'$root'")
$overlay = Join-Path $temp 'overlay.ps1'
[IO.File]::WriteAllText($overlay, $source.Substring(0, $source.IndexOf('$timer = New-Object Windows.Threading.DispatcherTimer')), (New-Object Text.UTF8Encoding($true)))
function Invoke-Click($Box, [bool]$Checked) {
    $Box.IsChecked = $Checked
    $Box.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
}
# Le due funzioni vere del launcher, senza aprirlo.
$ast = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $root 'KaizoIronmonLauncher.ps1'), [ref]$null, [ref]$null)
$ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -in 'Get-WeekRomPath', 'Get-AutoSavePath' }, $true) | ForEach-Object { . ([scriptblock]::Create($_.Extent.Text)) }
try {
    . $overlay
    $box = $window.FindName('AutoSave')
    $switch = Join-Path $appRoot 'auto-save.txt'
    if (-not $box.IsChecked) { throw 'Auto-save is not on by default' }

    # Il nome è quello che scrive il bridge (tools/TestAutoSave.lua controlla lo stesso).
    $rom = Get-WeekRomPath '2026-12-15'
    $state = Join-Path $appRoot 'KaizoOfflineITA-2026-12-15-autosave.ss0'
    if (Get-AutoSavePath $rom) { throw 'Offered a run that does not exist' }
    [IO.File]::WriteAllText($state, 'state')
    if ((Get-AutoSavePath $rom) -cne $state) { throw "Saved run not found: $(Get-AutoSavePath $rom)" }
    if (Get-AutoSavePath (Get-WeekRomPath '2026-12-05')) { throw 'Offered the run of another week' }

    Invoke-Click $box $false
    if ([IO.File]::ReadAllText($switch) -cne 'off') { throw 'Off was not saved for the bridge' }
    if (Get-AutoSavePath $rom) { throw 'Offered a run with the auto-save off' }
    . $overlay
    $box = $window.FindName('AutoSave')
    if ($box.IsChecked) { throw 'Off lost after reopening the tracker' }
    Invoke-Click $box $true
    if ([IO.File]::ReadAllText($switch) -cne 'on' -or -not (Get-AutoSavePath $rom)) { throw 'Not on again' }

    # Se la scelta non si salva, la casella torna com'era: altrimenti direbbe una cosa e il bridge ne farebbe un'altra.
    $lock = [IO.File]::Open($switch, 'Open', 'Read', 'None')
    try { Invoke-Click $box $false } finally { $lock.Dispose() }
    if (-not $box.IsChecked) { throw 'The box shows a choice that was not saved' }
    'Auto-save: default, saved choice, failed save and the run offered by the launcher OK'
} finally { Remove-Item -LiteralPath $temp -Recurse -Force -ErrorAction SilentlyContinue }
