# Versione in basso a sinistra: il numero, l'avviso solo se la Release è più nuova, niente senza internet e lo ZIP al clic. Nel launcher, anche la domanda.
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
. (Join-Path $PSScriptRoot '..\TrackerLanguage.ps1'); $global:TrackerLanguage = 'it'   # la prova controlla i testi in italiano
# La domanda del launcher risponde da sola: qui non si aprono finestre.
Add-Type 'public static class Question { public static string Answer = "No"; public static object[] Asked; public static string Show(params object[] a) { Asked = a; return Answer; } }'
. ([scriptblock]::Create([IO.File]::ReadAllText((Join-Path $PSScriptRoot '..\TrackerVersion.ps1')).Replace('[System.Windows.MessageBox]', '[Question]')))
if ($global:TrackerVersion -notmatch '^\d+\.\d+$') { throw "Not a version with two numbers: $global:TrackerVersion" }
$global:TrackerVersion = '1.53'

# Un GitHub finto che risponde una volta sola col rimando indicato; senza rimando non risponde nessuno, come quando manca internet.
# Aspetta l'avviso al massimo $Wait millisecondi.
function Get-Label([string]$Location, [int]$Wait, $Window) {
    $server = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback, 0); $server.Start()
    $global:TrackerReleases = "http://127.0.0.1:$($server.LocalEndpoint.Port)/releases/latest"
    if (-not $Location) { $server.Stop() }
    $label = [Windows.Controls.TextBlock]::new()
    $watch = [Diagnostics.Stopwatch]::StartNew()
    Show-TrackerVersion $label $Window
    if ($watch.Elapsed.TotalSeconds -gt 2) { throw 'The window waits for the network' }
    if ($label.Text -cne 'v1.53') { throw "The number is not shown at once: $($label.Text)" }
    if ($Location) {
        $connection = $server.AcceptTcpClient(); $stream = $connection.GetStream()
        [void]$stream.Read((New-Object byte[] 4096), 0, 4096)
        $answer = [Text.Encoding]::ASCII.GetBytes("HTTP/1.1 302 Found`r`nLocation: $Location`r`nContent-Length: 0`r`nConnection: close`r`n`r`n")
        $stream.Write($answer, 0, $answer.Length); $connection.Close(); $server.Stop()
    }
    $frame = [Windows.Threading.DispatcherFrame]::new(); $until = [DateTime]::Now.AddMilliseconds($Wait)
    $stop = [Windows.Threading.DispatcherTimer]::new(); $stop.Interval = [TimeSpan]::FromMilliseconds(50)
    $stop.Add_Tick({ if ($label.Inlines.Count -gt 1 -or [DateTime]::Now -gt $until) { $stop.Stop(); $frame.Continue = $false } }.GetNewClosure()); $stop.Start()
    [Windows.Threading.Dispatcher]::PushFrame($frame)
    return $label
}
function Get-Text($Label) { -join ($Label.Inlines | ForEach-Object { if ($_ -is [Windows.Documents.Hyperlink]) { $_.Inlines.FirstInline.Text } else { $_.Text } }) }

$page = 'https://github.com/AbernathyXVII/KaizoOfflineITA/releases'
foreach ($case in @("$page/tag/v1.53", 'the same version'), @("$page/tag/v1.9", 'an older one'), @("$page/tag/v1..99", 'a wrong number'), @("$page/tag/prova", 'another tag'), @('https://github.com/login', 'another page'), @('', 'no internet')) {
    $text = Get-Text (Get-Label $case[0] 600)
    if ($text -cne 'v1.53') { throw "Notice with $($case[1]): $text" }
}
foreach ($new in '1.53.1', '1.54', '1.100', '2.0') {
    $label = Get-Label "$page/tag/v$new" 10000
    if ((Get-Text $label) -cne "v1.53 · Scarica la v$new") { throw "No notice for ${new}: $(Get-Text $label)" }
}
# Il clic scarica lo ZIP dell'ultima Release.
function global:Start-Process { $global:opened = $args -join ' ' }
$label.Inlines.LastInline.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Documents.Hyperlink]::ClickEvent))
if ($global:opened -cne "$global:TrackerReleases/download/KaizoOfflineITA.zip") { throw "The link opens $global:opened" }
if ([Question]::Asked) { throw 'The tracker asks too' }

# Il launcher, che passa la sua finestra, lo chiede: con No si va avanti, con Sì si scarica. Se non è in primo piano aspetta.
$launcher = [pscustomobject]@{ IsActive = $true }
foreach ($answer in 'No', 'Yes') {
    [Question]::Answer = $answer; [Question]::Asked = $null; $global:opened = $null
    $label = Get-Label "$page/tag/v1.54" 10000 $launcher
    if ([Question]::Asked[0] -ne $launcher -or [Question]::Asked[1] -notlike 'È uscita una versione nuova, la v1.54 (questa è la v1.53). Vuoi scaricarla?*' -or (Get-Text $label) -cne 'v1.53 · Scarica la v1.54') { throw "Question: $([Question]::Asked[1])" }
    if ($global:opened -cne $(if ($answer -eq 'Yes') { "$global:TrackerReleases/download/KaizoOfflineITA.zip" })) { throw "$answer opens $global:opened" }
}
[Question]::Asked = $null
$null = Get-Label "$page/tag/v1.53" 600 $launcher; if ([Question]::Asked) { throw 'Question with the same version' }
$launcher.IsActive = $false
$null = Get-Label "$page/tag/v1.54" 600 $launcher; if ([Question]::Asked) { throw 'Question over another window' }
$launcher.IsActive = $true
$null = Get-Label '' 600; if (-not [Question]::Asked) { throw 'No question once the launcher is back in front' }
'Version: number, notice for newer releases only, no internet, download link and question in the launcher OK'
