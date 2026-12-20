Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
. (Join-Path $root 'TrackerExtras.ps1')
. (Join-Path $root 'TrackerLanguage.ps1'); $global:TrackerLanguage='it'
. (Join-Path $root 'TrackerHistoryView.ps1')
$path=Join-Path $root ('history-refresh-'+[guid]::NewGuid().ToString('N')+'.jsonl')
$window=$null
try {
    [IO.File]::WriteAllText($path,'{"version":1,"kind":"run","runId":"run-1","ts":"2026-12-07T10:00:00Z"}'+"`n",[Text.UTF8Encoding]::new($false))
    [IO.File]::AppendAllText($path,'{"version":1,"kind":"shiny","runId":"run-1","ts":"2026-12-07T10:01:00Z","name":"Meowth","speciesId":52,"personality":"00001234","source":"enemy"}'+"`n",[Text.UTF8Encoding]::new($false))
    $view=New-TrackerHistoryView -Path $path
    $window=[Windows.Window]::new(); $window.ShowInTaskbar=$false; $window.ShowActivated=$false; $window.Left=-32000; $window.Top=-32000; $window.Width=500; $window.Height=500; $window.Content=$view; $window.Show()
    $view.Tag.Runs.SelectedIndex=0; $view.Tag.Shinies.SelectedIndex=0
    [IO.File]::AppendAllText($path,'{"version":1,"kind":"shiny","runId":"run-1","ts":"2026-12-07T10:02:00Z","name":"Pikachu","speciesId":25,"personality":"1234abcd","source":"enemy"}'+"`n",[Text.UTF8Encoding]::new($false))
    $frame=[Windows.Threading.DispatcherFrame]::new(); $stop=[Windows.Threading.DispatcherTimer]::new(); $stop.Interval=[TimeSpan]::FromSeconds(3)
    $stop.Add_Tick({$stop.Stop(); $frame.Continue=$false}.GetNewClosure()); $stop.Start(); [Windows.Threading.Dispatcher]::PushFrame($frame)
    if (@($view.Tag.Shinies.ItemsSource).Count -ne 2 -or @($view.Tag.Runs.ItemsSource)[0].ShinyCount -ne 2) {throw 'History did not refresh automatically'}
    if ($view.Tag.Runs.SelectedItem.RunId -ne 'run-1' -or $view.Tag.Shinies.SelectedItem.Pokemon -ne 'Meowth') {throw 'Selected rows changed during automatic refresh'}
    $lock=[IO.File]::Open($path,[IO.FileMode]::Open,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)
    try { & $view.Tag.Refresh; if (-not $view.Tag.Status.Text) {throw 'File lock did not report an error'} } finally { $lock.Dispose() }
    $frame=[Windows.Threading.DispatcherFrame]::new(); $stop=[Windows.Threading.DispatcherTimer]::new(); $stop.Interval=[TimeSpan]::FromSeconds(3)
    $stop.Add_Tick({$stop.Stop(); $frame.Continue=$false}.GetNewClosure()); $stop.Start(); [Windows.Threading.Dispatcher]::PushFrame($frame)
    if ($view.Tag.Status.Text) {throw 'Error was not cleared after the file became readable'}
    if ($view.Tag.Runs.SelectedItem.RunId -ne 'run-1' -or $view.Tag.Shinies.SelectedItem.Pokemon -ne 'Meowth') {throw 'Selected rows changed during error recovery'}
    Write-Output 'History view refreshes automatically after a shiny event.'
} finally { if ($window) {$window.Close()}; Remove-Item -LiteralPath $path -ErrorAction SilentlyContinue }
