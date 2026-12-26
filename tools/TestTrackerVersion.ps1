# Numero in basso a sinistra nella beta: il suo, l'avviso solo se è uscita una beta più nuova, niente senza internet e lo ZIP al clic. Nel launcher, anche la domanda.
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
. (Join-Path $PSScriptRoot '..\TrackerLanguage.ps1'); $global:TrackerLanguage = 'it'   # la prova controlla i testi in italiano
# La domanda del launcher risponde da sola: qui non si aprono finestre.
Add-Type 'public static class Question { public static string Answer = "No"; public static object[] Asked; public static string Show(params object[] a) { Asked = a; return Answer; } }'
. ([scriptblock]::Create([IO.File]::ReadAllText((Join-Path $PSScriptRoot '..\TrackerVersion.ps1')).Replace('[System.Windows.MessageBox]', '[Question]')))
if ($global:TrackerVersion -notmatch '^\d+\.\d+$') { throw "Not a version with two numbers: $global:TrackerVersion" }
if ($global:TrackerBeta -notmatch '^\d+$') { throw "Not a beta number: $global:TrackerBeta" }
$global:TrackerBeta = '9'

# Un GitHub finto che risponde una volta sola coi tag indicati; senza niente non risponde nessuno, come quando manca internet.
# Aspetta l'avviso al massimo $Wait millisecondi.
function Get-Label([string]$Tags, [int]$Wait, $Window) {
    $server = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback, 0); $server.Start()
    $global:TrackerBetas = "http://127.0.0.1:$($server.LocalEndpoint.Port)/tags"
    if (-not $Tags) { $server.Stop() }
    $label = [Windows.Controls.TextBlock]::new()
    $watch = [Diagnostics.Stopwatch]::StartNew()
    Show-TrackerVersion $label $Window
    if ($watch.Elapsed.TotalSeconds -gt 2) { throw 'The window waits for the network' }
    if ($label.Text -cne 'Beta 9') { throw "The number is not shown at once: $($label.Text)" }
    if ($Tags) {
        $connection = $server.AcceptTcpClient(); $stream = $connection.GetStream(); $asked = New-Object byte[] 4096
        if ([Text.Encoding]::ASCII.GetString($asked, 0, $stream.Read($asked, 0, 4096)) -notmatch 'User-Agent: \w') { throw 'GitHub refuses requests without a name' }
        $body = if ($Tags -eq '403') { 'rate limit' } else { '[' + (($Tags -split ' ' | ForEach-Object { "{`"ref`":`"refs/tags/$_`",`"url`":`"https://x/refs/tags/$_`"}" }) -join ',') + ']' }
        $answer = [Text.Encoding]::ASCII.GetBytes("HTTP/1.1 $(if ($Tags -eq '403') { '403 Forbidden' } else { '200 OK' })`r`nContent-Length: $($body.Length)`r`nConnection: close`r`n`r`n$body")
        $stream.Write($answer, 0, $answer.Length); $connection.Close(); $server.Stop()
    }
    $frame = [Windows.Threading.DispatcherFrame]::new(); $until = [DateTime]::Now.AddMilliseconds($Wait)
    $stop = [Windows.Threading.DispatcherTimer]::new(); $stop.Interval = [TimeSpan]::FromMilliseconds(50)
    $stop.Add_Tick({ if ($label.Inlines.Count -gt 1 -or [DateTime]::Now -gt $until) { $stop.Stop(); $frame.Continue = $false } }.GetNewClosure()); $stop.Start()
    [Windows.Threading.Dispatcher]::PushFrame($frame)
    return $label
}
function Get-Text($Label) { -join ($Label.Inlines | ForEach-Object { if ($_ -is [Windows.Documents.Hyperlink]) { $_.Inlines.FirstInline.Text } else { $_.Text } }) }

foreach ($case in @('beta-01 beta-09', 'the same beta'), @('beta-01 beta-08', 'older ones'), @('beta-99x v1.99 beta-', 'other tags'), @('403', 'too many requests'), @('', 'no internet')) {
    $text = Get-Text (Get-Label $case[0] 600)
    if ($text -cne 'Beta 9') { throw "Notice with $($case[1]): $text" }
}
# Conta il numero, non l'ordine: 100 viene dopo 12.
foreach ($case in @('beta-09 beta-10', 10), @('beta-01 beta-100 beta-12', 100)) {
    $label = Get-Label $case[0] 10000
    if ((Get-Text $label) -cne "Beta 9 · Scarica la Beta $($case[1])") { throw "No notice for $($case[0]): $(Get-Text $label)" }
}
# Il clic scarica lo ZIP di quella beta.
$download = 'https://github.com/AbernathyXVII/KaizoOfflineITA/releases/download'
function global:Start-Process { $global:opened = $args -join ' ' }
$label.Inlines.LastInline.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Documents.Hyperlink]::ClickEvent))
if ($global:opened -cne "$download/beta-100/KaizoBeta.zip") { throw "The link opens $global:opened" }
if ([Question]::Asked) { throw 'The tracker asks too' }

# Il launcher, che passa la sua finestra, lo chiede: con No si va avanti, con Sì si scarica. Se non è in primo piano aspetta.
$launcher = [pscustomobject]@{ IsActive = $true }
foreach ($answer in 'No', 'Yes') {
    [Question]::Answer = $answer; [Question]::Asked = $null; $global:opened = $null
    $label = Get-Label 'beta-12' 10000 $launcher
    if ([Question]::Asked[0] -ne $launcher -or [Question]::Asked[1] -notlike 'È uscita una beta nuova, la Beta 12 (questa è la Beta 9). Vuoi scaricarla?*' -or (Get-Text $label) -cne 'Beta 9 · Scarica la Beta 12') { throw "Question: $([Question]::Asked[1])" }
    if ($global:opened -cne $(if ($answer -eq 'Yes') { "$download/beta-12/KaizoBeta.zip" })) { throw "$answer opens $global:opened" }
}
[Question]::Asked = $null
$null = Get-Label 'beta-09' 600 $launcher; if ([Question]::Asked) { throw 'Question with the same version' }
$launcher.IsActive = $false
$null = Get-Label 'beta-12' 600 $launcher; if ([Question]::Asked) { throw 'Question over another window' }
$launcher.IsActive = $true
$null = Get-Label '' 600; if (-not [Question]::Asked) { throw 'No question once the launcher is back in front' }
'Version: the beta shows its own number, notice for newer betas only, no internet, download link and question in the launcher OK'
