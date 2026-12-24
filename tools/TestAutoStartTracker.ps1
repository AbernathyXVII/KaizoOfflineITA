# AVVIA LA ROM sostituisce i tracker di un'altra versione rimasti aperti e lascia quello di questa; con mGBA già aperto non ne tocca nessuno.
$ErrorActionPreference = 'Stop'
# Spazi e apostrofo: succede, col nome dell'utente nel percorso.
$id = [guid]::NewGuid().ToString()
$temp = Join-Path ([IO.Path]::GetTempPath()) "kaizo autostart d'angelo $id"
New-Item -ItemType Directory -Path $temp | Out-Null
# Lo script vede solo i tracker finti di questa prova: quello dell'utente, se è aperto, non si tocca.
function Get-CimInstance { CimCmdlets\Get-CimInstance @args | Where-Object { $_.CommandLine -like "*$id*" } }
function Get-Open { Get-CimInstance Win32_Process -Filter "Name = 'powershell.exe'" | Where-Object { $_.CommandLine -match 'LiveOverlay' } }
function Wait-Window([int]$Id) {
    for ($try = 0; $try -lt 200; $try++) { if ((Get-Process -Id $Id).MainWindowHandle -ne 0) { return }; Start-Sleep -Milliseconds 100 }
    throw "Tracker $Id has no window"
}
function Open-Tracker([string]$Arguments) { $path = Join-Path $temp 'LiveOverlay.ps1'; return Start-Process powershell.exe -ArgumentList ($Arguments -f $path, $path.Replace("'", "''")) -WindowStyle Hidden -PassThru }
# I tre modi in cui il launcher chiama lo script; il processo di mGBA non esiste, quindi il bridge non si carica e si passa subito al tracker.
function Start-Rom([switch]$AlreadyOpen, [switch]$OtherEmulator) {
    $arguments = @{ ProcessId = [int]::MaxValue; NoBridge = $AlreadyOpen -or $OtherEmulator }
    if (-not $AlreadyOpen) { $arguments.ScriptPath = 'mGBA-KaizoBridge.lua' }
    & (Join-Path $temp 'AutoStartTracker.ps1') @arguments
}
# $For: « mGBA» quando il tracker si apre per un mGBA appena avviato.
function Assert-One([string]$Why, [string]$For = '') {
    $open = @(Get-Open)
    if ($open.Count -ne 1) { throw "${Why}: $($open.Count) trackers open" }
    if ($open[0].CommandLine -notmatch "LiveOverlay\.ps1`" [0-9A-F]{16}$For *`$") { throw "${Why}: $($open[0].CommandLine)" }
    Wait-Window $open[0].ProcessId
    return $open[0].ProcessId
}
try {
    foreach ($file in 'AutoStartTracker.ps1', 'TrackerLanguage.ps1', 'TrackerItalianData.ps1') { Copy-Item -LiteralPath (Join-Path $PSScriptRoot "..\$file") -Destination $temp }
    # Una finestra fuori schermo che, come quella vera, tiene aperto il processo. Lascia un file se è stata chiusa con la X.
    [IO.File]::WriteAllText((Join-Path $temp 'LiveOverlay.ps1'), @'
Add-Type -AssemblyName PresentationFramework
$window = New-Object Windows.Window -Property @{ Title = 'Tracker finto'; WindowStartupLocation = 'Manual'; Left = -32000; Top = -32000; Width = 200; Height = 100; ShowActivated = $false }
if ($args -contains 'stuck') { $window.Add_Closing({ $_.Cancel = $true }) }
[void]$window.ShowDialog()
[IO.File]::WriteAllText("$PSScriptRoot\closed-$PID", '')
'@)

    # Come lo apriva la v1.50, come lo aprono i due «Esegui con PowerShell» di Windows, e uno che non si lascia chiudere.
    $old = @(
        Open-Tracker '-NoProfile -ExecutionPolicy Bypass -File "{0}"'
        Open-Tracker '-NoProfile -ExecutionPolicy Bypass "-file" " {0} "'
        Open-Tracker '-NoProfile -ExecutionPolicy Bypass "-Command" "& ''{1}''"'
        Open-Tracker '-NoProfile -ExecutionPolicy Bypass -File "{0}" stuck'
    )
    $old | ForEach-Object { Wait-Window $_.Id }
    Start-Rom -AlreadyOpen
    if (@($old | Where-Object HasExited).Count -or @(Get-Open).Count -ne 4) { throw 'mGBA already open: its tracker must stay' }
    Start-Rom
    if (@($old | Where-Object { -not $_.HasExited }).Count) { throw 'An old tracker is still open' }
    $closed = @($old | Where-Object { Test-Path (Join-Path $temp "closed-$($_.Id)") })
    if ($closed.Count -ne 3 -or $closed.Id -contains $old[3].Id) { throw 'Old trackers must be closed as with the X, and stopped only if they do not answer' }
    $first = Assert-One 'After replacing the old trackers' ' mGBA'
    Start-Rom
    if ((Assert-One 'Same version' ' mGBA') -ne $first) { throw 'The tracker of this version was replaced' }

    # Un file cambiato basta per essere un'altra versione.
    [IO.File]::AppendAllText((Join-Path $temp 'TrackerItalianData.ps1'), "`n# aggiornato`n")
    Start-Rom -AlreadyOpen
    if ((Get-Open).ProcessId -ne $first) { throw 'mGBA already open: the tracker must stay after an update too' }
    Start-Rom -OtherEmulator
    $second = Assert-One 'After an update, with another emulator'
    if ($second -eq $first) { throw 'The tracker was not replaced after an update' }

    Stop-Process -Id $second -Force; (Get-Process -Id $second -ErrorAction SilentlyContinue) | Wait-Process -Timeout 10 -ErrorAction SilentlyContinue
    Start-Rom -AlreadyOpen
    $null = Assert-One 'Tracker closed by the user, mGBA open'

    # mGBA 0.11 carica il bridge da sé, ma apre la finestra Scripting davanti al gioco: si chiude quella e basta.
    $env:LOCALAPPDATA = $temp; New-Item -ItemType Directory -Path "$temp\KaizoIronmonRunDesk" | Out-Null
    [IO.File]::WriteAllText((Join-Path $temp 'mgba.ps1'), @'
Add-Type -AssemblyName PresentationFramework
$game, $scripting = 'mGBA - GIOCO (60 fps) - 0.11.0', 'Scripting' | ForEach-Object { New-Object Windows.Window -Property @{ Title = $_; WindowStartupLocation = 'Manual'; Left = -32000; Top = -32000; Width = 200; Height = 100; ShowActivated = $false } }
$scripting.Add_Closed({ [IO.File]::WriteAllText("$PSScriptRoot\scripting-closed", '') })
$game.Add_Loaded({ $scripting.Show(); [IO.File]::WriteAllText("$env:LOCALAPPDATA\KaizoIronmonRunDesk\vbam-live.txt", '') })
[void]$game.ShowDialog()
'@)
    $mgba = Start-Process powershell.exe -ArgumentList ('-NoProfile -ExecutionPolicy Bypass -File "{0}"' -f (Join-Path $temp 'mgba.ps1')) -WindowStyle Hidden -PassThru
    & (Join-Path $temp 'AutoStartTracker.ps1') -ProcessId $mgba.Id -ScriptPath 'mGBA-KaizoBridge.lua' -ByItself
    for ($try = 0; $try -lt 50 -and -not (Test-Path (Join-Path $temp 'scripting-closed')); $try++) { Start-Sleep -Milliseconds 100 }
    if (-not (Test-Path (Join-Path $temp 'scripting-closed')) -or $mgba.HasExited) { throw 'mGBA 0.11: only the Scripting window must be closed' }
    Write-Output 'Auto start: old, stuck and updated trackers replaced, current one kept, nothing touched while mGBA is open, bridge of mGBA 0.11 OK'
} finally {
    if ($mgba -and -not $mgba.HasExited) { $mgba.Kill() }
    Get-Open | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
    Start-Sleep -Milliseconds 300
    Remove-Item -LiteralPath $temp -Recurse -Force -ErrorAction SilentlyContinue
}
