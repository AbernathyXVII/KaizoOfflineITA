Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
. (Join-Path $root 'TrackerExtras.ps1')
. (Join-Path $root 'TrackerHistoryView.ps1')
$data=Join-Path $root 'history-view-test-data\render.jsonl'
$events=@(
'{"version":1,"kind":"run","runId":"run-1","ts":"2026-12-07T10:00:00Z"}',
'{"version":1,"kind":"starter","runId":"run-1","ts":"2026-12-07T10:01:00Z","name":"Eelektross"}',
'{"version":1,"kind":"shiny","runId":"run-1","ts":"2026-12-07T10:02:00Z","name":"Pikachu","personality":"1234abcd","source":"enemy","level":8}',
'{"version":1,"kind":"finish","runId":"run-1","ts":"2026-12-07T10:03:00Z","reason":"ko"}',
'{"version":1,"kind":"run","runId":"run-2","ts":"2026-12-07T11:00:00Z"}'
)
[IO.File]::WriteAllLines($data,$events,[Text.UTF8Encoding]::new($false))
$view=New-TrackerHistoryView -Path $data -ShinyRateText 'Non verificato'
$window=[Windows.Window]::new();$window.Width=950;$window.Height=650;$window.Left=-30000;$window.Top=-30000;$window.ShowInTaskbar=$false;$window.Background=New-TrackerExtrasBrush '#101723';$window.Content=$view
$window.Show();$window.UpdateLayout()
$bitmap=[Windows.Media.Imaging.RenderTargetBitmap]::new([int]$view.ActualWidth,[int]$view.ActualHeight,96,96,[Windows.Media.PixelFormats]::Pbgra32)
$bitmap.Render($view);$encoder=[Windows.Media.Imaging.PngBitmapEncoder]::new();$encoder.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($bitmap));$output=[IO.File]::Create((Join-Path $root 'history-view-test-data\history-view.png'))
try {$encoder.Save($output)} finally {$output.Dispose();$window.Close()}
Write-Output 'History screenshot rendered.'
