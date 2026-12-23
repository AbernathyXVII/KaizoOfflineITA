Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
. (Join-Path $root 'TrackerExtras.ps1')
. (Join-Path $PSScriptRoot '..\TrackerLanguage.ps1'); $global:TrackerLanguage = 'it'   # la prova controlla i testi in italiano
. (Join-Path $root 'TrackerHistoryView.ps1')
$testRoot=Join-Path $root 'history-view-test-data'
[void](New-Item -ItemType Directory -Force -Path $testRoot)
$path=Join-Path $testRoot ('history-'+[guid]::NewGuid().ToString('N')+'.jsonl')
try {
 $empty=Read-TrackerHistoryViewData -Path $path
 if (@($empty.Runs).Count -ne 0 -or @($empty.Shinies).Count -ne 0) {throw 'Empty archive incorrect'}
 $lines=@(
  '{"version":1,"kind":"run","runId":"run-1","ts":"2026-12-07T10:00:00Z","seed":"123"}',
  '{"version":1,"kind":"starter","runId":"run-1","ts":"2026-12-07T10:01:00Z","name":"Eelektross","speciesId":604}',
  '{"version":1,"kind":"shiny","runId":"run-1","ts":"2026-12-07T10:02:00Z","name":"Pikachu","speciesId":25,"personality":"1234abcd","source":"enemy","level":8}',
  '{"version":1,"kind":"shiny","runId":"run-1","ts":"2026-12-07T10:02:00Z","name":"Pikachu","speciesId":25,"personality":"1234abcd","source":"enemy","level":8}',
  '{"version":1,"kind":"shiny","runId":"run-1","ts":"2026-12-07T10:02:10Z","name":"Pikachu","speciesId":25,"personality":"1234abcd","source":"player","level":8}',
  '{"version":1,"kind":"shiny","runId":"run-1","ts":"2026-12-07T10:02:20Z","name":"Raichu","speciesId":26,"personality":"1234abcd","source":"player","level":9}',
  'NON JSON',
  '{"version":1,"kind":"finish","runId":"run-1","ts":"2026-12-07T10:03:00Z","reason":"ko"}',
  '{"version":1,"kind":"run","runId":"run-2","ts":"2026-12-07T11:00:00Z"}',
  '{"version":1,"kind":"shiny","runId":"run-2","ts":"2026-12-07T11:02:00Z","name":"Pikachu","speciesId":25,"personality":"1234abcd","source":"enemy"}'
 )
 [IO.File]::WriteAllLines($path,$lines,[Text.UTF8Encoding]::new($false))
 $before=[IO.File]::ReadAllBytes($path)
 $data=Read-TrackerHistoryViewData -Path $path
 if (@($data.Runs).Count -ne 2 -or @($data.Shinies).Count -ne 2 -or $data.Invalid -ne 1) {throw "Aggregation incorrect: $(@($data.Runs).Count) / $(@($data.Shinies).Count) / $($data.Invalid)"}
 $r=@($data.Runs|Where-Object RunId -eq 'run-1')[0]
 if($r.Starter -ne 'Eelektross' -or $r.Outcome -ne 'KO' -or $r.ShinyCount -ne 1) {throw 'Run details incorrect'}
 $view=New-TrackerHistoryView -Path $path
 if($view.Tag.Rate.Text -notlike '*Non verificato*' -or $view.Tag.Summary.Text -notlike '*2 run*2 shiny*non completo*') {throw 'View rate or summary incorrect'}
 [IO.File]::WriteAllText("$path.one",'{"version":1,"kind":"run","runId":"run-1","ts":"2026-12-07T10:00:00Z"}')
 $global:TrackerLanguage='en'
 $plural=(New-TrackerHistoryView -Path $path).Tag.Summary.Text; $single=(New-TrackerHistoryView -Path "$path.one").Tag.Summary.Text
 $global:TrackerLanguage='it'
 if($plural -notlike '2 runs *' -or $single -notlike '1 run *') {throw "English run count incorrect: $plural / $single"}
 if(@($view.Tag.Runs.ItemsSource).Count -ne 2 -or @($view.Tag.Shinies.ItemsSource).Count -ne 2) {throw 'View tables incorrect'}
 $view.Tag.RefreshButton.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
 if(([Convert]::ToBase64String($before)) -ne ([Convert]::ToBase64String([IO.File]::ReadAllBytes($path)))) {throw 'Read-only view changed history'}
 $withRate=New-TrackerHistoryView -Path $path -ShinyRateText '1 su 4096 (verificato)'
 if($withRate.Tag.Rate.Text -notlike '*1 su 4096*') {throw 'Verified odds text missing'}
 # Simulate a partially written or damaged final line and append a manual
 # entry; the damaged bytes must remain intact, then get their own newline.
 [IO.File]::AppendAllText($path,'{partial',[Text.UTF8Encoding]::new($false))
 $prior=[IO.File]::ReadAllText($path,[Text.Encoding]::UTF8)
 $view.Tag.MonName.Text='Ponyta';$view.Tag.LevelBox.Text='7'
 $view.Tag.AddButton.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
 $after=[IO.File]::ReadAllText($path,[Text.Encoding]::UTF8)
 if(-not $after.StartsWith($prior+"`n") -or $after -notlike '*"kind":"manual_shiny"*') {throw 'Manual append did not preserve partial data'}
 $fresh=Read-TrackerHistoryViewData -Path $path
 if(@($fresh.Shinies).Count -ne 3 -or $fresh.Invalid -ne 2) {throw 'Manual shiny or malformed line not handled'}
 $manual=@($fresh.Shinies | Where-Object Pokemon -eq 'Ponyta')[0]
 if($manual.Origin -notlike '*manuale*' -or $manual.Level -ne '7') {throw 'Manual source/level not visible'}
 $last=[IO.File]::ReadAllText($path,[Text.Encoding]::UTF8)
 $view.Tag.MonName.Text='';$view.Tag.LevelBox.Text='999'
 $view.Tag.AddButton.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
 if([IO.File]::ReadAllText($path,[Text.Encoding]::UTF8) -ne $last) {throw 'Invalid manual entry modified data'}
 Write-Output 'History UI: isolated runs, duplicates, corruption, rate, read-only refresh and safe manual append OK'
} finally { Remove-Item -LiteralPath $path,"$path.one" -ErrorAction SilentlyContinue }
