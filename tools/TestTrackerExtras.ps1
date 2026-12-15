Add-Type -AssemblyName PresentationFramework,PresentationCore,WindowsBase
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '../TrackerExtras.ps1')
$script:returnedToMon = 0
$state = New-TrackerExtrasPanel -OnMon { $script:returnedToMon++ }
if ($state.Buttons.Count -ne 10) { throw 'Expected ten navigation buttons' }
foreach ($key in @('guide','evo','mega','points','tracker')) {
    if (-not $state.Buttons[$key].IsEnabled) { throw "$key should be available" }
}
foreach ($key in @('pokedex','eggs','eggBag','clipboard','heals')) {
    if ($state.Buttons[$key].IsEnabled) { throw "$key should wait for a provider" }
}
$window = [Windows.Window]::new()
$window.Width=1100; $window.Height=850; $window.ShowInTaskbar=$false
$window.WindowStartupLocation='Manual'; $window.Left=-30000; $window.Top=-30000; $window.Opacity=0
$dock = [Windows.Controls.DockPanel]::new()
[Windows.Controls.DockPanel]::SetDock($state.Navigation,[Windows.Controls.Dock]::Top)
[void]$dock.Children.Add($state.Navigation); [void]$dock.Children.Add($state.Content)
$window.Content=$dock
$window.Show(); $window.UpdateLayout()
function Click-Extra([string]$key) { $state.Buttons[$key].RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent)) }
Click-Extra 'mega'
if ($state.ActiveView -ne 'mega' -or $state.Content.Visibility -ne 'Visible') { throw 'Mega view did not open' }
$megaRoot=$state.Content.Child; $megaToolbar=$megaRoot.Children[1]; $town=$megaToolbar.Children[0]; $search=$megaToolbar.Children[1]; $list=$megaRoot.Children[2]
if (@($list.ItemsSource).Count -ne 81) { throw 'Mega catalogue should have 81 entries' }
$search.Text='Mewtwo'
if (@($list.ItemsSource).Count -ne 2 -or @($list.ItemsSource | Where-Object City -ne 'Zafferanopoli').Count -ne 0) { throw 'Mega search is incorrect' }
$search.Text=''; $town.SelectedIndex=1
if (@($list.ItemsSource).Count -ne 6) { throw 'Pewter should list six stones' }
Click-Extra 'evo'
$evoRoot=$state.Content.Child; $evoToolbar=$evoRoot.Children[1]; $evoSearch=$evoToolbar.Children[1]; $evoList=$evoRoot.Children[2]
$evoSearch.Text='Seadra'
if (@($evoList.ItemsSource).Count -ne 1 -or @($evoList.ItemsSource)[0].Evolution -ne 'Kingdra') { throw 'Evolution lookup failed' }
Click-Extra 'points'
$points=$state.Content.Child; $pointsBar=$points.Children[1]; $bst=$pointsBar.Children[1]; $pointsList=$points.Children[3]
$bst.Text='400'
$brock=@($pointsList.ItemsSource | Where-Object Event -eq 'Brock')
if ($brock.Count -ne 1 -or $brock[0].Points -ne '140') { throw 'BST multiplier not applied correctly' }
$forest=@($pointsList.ItemsSource | Where-Object Event -eq 'Bosco  Smeraldo')
if ($forest.Count -ne 1 -or $forest[0].Fc -ne '50') { throw 'Completion bonus not included' }
$bst.Text='600'
$brock=@($pointsList.ItemsSource | Where-Object Event -eq 'Brock')
if ($brock[0].Points -ne '53') { throw 'Fractional points must round like the original' }
$bst.Text=''
$brock=@($pointsList.ItemsSource | Where-Object Event -eq 'Brock')
if ($brock[0].Points -ne '—') { throw 'Unknown BST must not display invented points' }
Click-Extra 'guide'
if ($state.ActiveView -ne 'guide' -or $state.Content.Child.Children.Count -lt 2) { throw 'Guide did not open' }
Register-TrackerExtrasProvider -State $state -Key 'pokedex' -Provider { param($State) [Windows.Controls.TextBlock]::new() }
Click-Extra 'pokedex'
if ($state.ActiveView -ne 'pokedex') { throw 'Registered provider did not open' }
Click-Extra 'tracker'
if ($state.Content.Visibility -ne 'Collapsed' -or $script:returnedToMon -ne 1) { throw 'Mon did not restore the primary panel' }
foreach ($width in @(980,1100,1400)) {
    $window.Width=$width; $window.UpdateLayout()
    if ($state.Navigation.ActualWidth -le 0 -or $state.Navigation.ActualHeight -le 0) { throw "Navigation missing at $width" }
}
$window.Close()
Write-Output 'Tracker extras: navigation, Mega, evolutions, scoring, guide and provider integration OK'
