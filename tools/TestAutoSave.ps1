# Auto-save: la casella del tracker, accesa finché non la si spegne, e la run che il launcher riprende.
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

    # mGBA 0.11 salva in un file a parte, che la 0.10 non sa aprire: a lei va la più recente delle due, alla 0.10 solo la sua.
    if ((Get-AutoSavePath $rom $true) -cne $state) { throw 'mGBA 0.11 must resume the run of 0.10' }
    $new = Join-Path $appRoot 'KaizoOfflineITA-2026-12-15-autosave-0.11.ss0'
    [IO.File]::WriteAllText($new, 'state'); [IO.File]::SetLastWriteTime($new, (Get-Date).AddMinutes(1))
    if ((Get-AutoSavePath $rom $true) -cne $new) { throw 'mGBA 0.11 must resume the latest run' }
    if ((Get-AutoSavePath $rom $false) -cne $state) { throw 'mGBA 0.10 cannot open the run of 0.11' }
    [IO.File]::Delete($new)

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

    # Il launcher vero, senza mostrarlo: di partenza riprende l'ultima run; la scelta si salva, si ritrova riaprendolo e non tocca le altre impostazioni.
    $launcher = Join-Path $temp 'launcher.ps1'; $settingsFile = Join-Path $appRoot 'settings.json'
    [IO.File]::WriteAllText($launcher, [IO.File]::ReadAllText((Join-Path $root 'KaizoIronmonLauncher.ps1')).Replace('$PSScriptRoot', "'$root'").Replace('$window.ShowDialog() | Out-Null', ''), (New-Object Text.UTF8Encoding($true)))
    [IO.File]::WriteAllText($settingsFile, '{ "Week": "2026-12-05" }')
    foreach ($choice in 'resume', 'ask', 'new', 'something else') {
        if ($choice -eq 'something else') { [IO.File]::WriteAllText($settingsFile, '{ "OnLaunch": "something else" }') }
        . $launcher
        $wanted = if ($choice -eq 'something else') { 'resume' } else { $choice }
        if ($controls.OnLaunch.SelectedValue -cne $wanted) { throw "On launch: $($controls.OnLaunch.SelectedValue) instead of $wanted" }
        $next = @{ resume = 'ask'; ask = 'new'; new = 'resume' }[$wanted]; $controls.OnLaunch.SelectedValue = $next
        $saved = [IO.File]::ReadAllText($settingsFile) | ConvertFrom-Json
        if ($saved.OnLaunch -cne $next) { throw "Choice not saved: $($saved.OnLaunch) instead of $next" }
        if ($choice -ne 'something else' -and $saved.Week -ne '2026-12-05') { throw 'The choice must not change the week' }
    }
    'Auto-save: default, saved choice, failed save and the run the launcher resumes with both versions of mGBA OK'
} finally { Remove-Item -LiteralPath $temp -Recurse -Force -ErrorAction SilentlyContinue }
