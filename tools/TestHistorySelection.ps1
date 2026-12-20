Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
$ErrorActionPreference='Stop'
$root=Split-Path -Parent $PSScriptRoot
. (Join-Path $root 'TrackerExtras.ps1')
. (Join-Path $root 'TrackerLanguage.ps1')
. (Join-Path $root 'TrackerHistoryView.ps1')
$path=Join-Path ([IO.Path]::GetTempPath()) ('history-selection-'+[guid]::NewGuid().ToString('N')+'.jsonl')
$window=$null
try {
    [IO.File]::WriteAllLines($path, @(
        '{"version":1,"kind":"run","runId":"run-1","ts":"2026-12-19T10:00:00Z","starter":"FLYGON"}',
        '{"version":1,"kind":"shiny","runId":"run-1","ts":"2026-12-19T10:01:00Z","name":"PIKACHU","speciesId":25,"personality":"1234abcd","source":"enemy","level":8}'
    ), [Text.UTF8Encoding]::new($false))
    $window=[Windows.Window]::new(); $window.Title='History selection test'; $window.Width=950; $window.Height=750
    $window.Left=-16000; $window.Top=-16000; $window.ShowActivated=$false; $window.ShowInTaskbar=$false
    foreach ($language in @('it','en')) {
      $global:TrackerLanguage=$language
      $view=New-TrackerHistoryView -Path $path
      $window.Content=$view
      if (-not $window.IsVisible) { $window.Show() }
      $window.UpdateLayout()
      $tabs=@($view.Children | Where-Object { $_ -is [Windows.Controls.TabControl] })[0]
      foreach ($case in @(@($view.Tag.Runs,0,'FLYGON'), @($view.Tag.Shinies,1,'PIKACHU'))) {
        $list=$case[0]; $tabs.SelectedIndex=$case[1]; $list.SelectedIndex=0; $window.UpdateLayout()
        $item=$list.ItemContainerGenerator.ContainerFromIndex(0)
        if (-not $item) { throw 'Selected row not generated' }
        $border=$item.Template.FindName('RowBorder',$item)
        if (-not $border -or $border.Background.Color.ToString() -ne '#FF304C6C') { throw 'Selected row background is not dark blue' }
        if ($item.Foreground.Color.ToString() -ne '#FFFFFFFF') { throw 'Selected row foreground is not white' }
        $presenter=[Windows.Media.VisualTreeHelper]::GetChild($border,0)
        $text=@(for ($i=0; $i -lt [Windows.Media.VisualTreeHelper]::GetChildrenCount($presenter); $i++) {
            $child=[Windows.Media.VisualTreeHelper]::GetChild($presenter,$i)
            if ($child -is [Windows.Controls.TextBlock]) {
                if ($child.Foreground.Color.ToString() -ne '#FFFFFFFF') { throw 'Cell text did not inherit the selected foreground' }
                $child.Text
            }
        }) -join ' '
        if ($text -notlike "*$($case[2])*") { throw "Selected row text missing: $text" }
      }
    }
    'History run and shiny selections remain legible on dark backgrounds.'
} finally {
    if ($window) { $window.Close() }
    Remove-Item -LiteralPath $path -ErrorAction SilentlyContinue
}
