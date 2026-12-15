$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationFramework,PresentationCore,WindowsBase
$root = Split-Path -Parent $PSScriptRoot
. (Join-Path $root 'TrackerExtras.ps1')
. (Join-Path $root 'TrackerCollections.ps1')
$path = Join-Path $PSScriptRoot ('collections-test-' + [guid]::NewGuid().ToString('N') + '.json')
try {
    $extra = New-TrackerExtrasPanel -OnMon {}
    Register-TrackerCollections -State $extra -DataDirectory $root -StorePath $path
    foreach ($key in @('pokedex','eggs','eggBag')) {
        if (-not $extra.Buttons[$key].IsEnabled) { throw "Not enabled: $key" }
        Show-TrackerExtrasView -State $extra -Key $key
        if ($extra.Content.Child -isnot [Windows.FrameworkElement]) { throw "Invalid view: $key" }
    }
    # Exercise the actual egg form and bag controls, including provider closures.
    Show-TrackerExtrasView -State $extra -Key 'eggs'
    $grid = $extra.Content.Child.Children[1]
    $form = $grid.Children[1]
    $form.Children[1].Text = 'Uovo interfaccia'
    $form.Children[3].SelectedItem = 'Extra'
    $form.Children[5].Text = 'Appunti'
    $form.Children[6].Children[1].RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
    $checkUi = Read-TrackerCollectionStore $path
    if ($checkUi.ReadOnly -or @($checkUi.Eggs).Count -ne 1 -or $checkUi.Eggs[0].Name -ne 'Uovo interfaccia') { throw 'Egg form did not save' }
    Show-TrackerExtrasView -State $extra -Key 'eggBag'
    $top = $extra.Content.Child.Children[0]
    $top.Children[2].SelectedIndex = 0
    $top.Children[3].Children[0].Text = '2'
    $top.Children[3].Children[1].RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent))
    $checkUi = Read-TrackerCollectionStore $path
    if ($checkUi.Eggs[0].Quantity -ne 2) { throw 'Egg bag did not save' }
    [IO.File]::Delete($path)
    $extra = New-TrackerExtrasPanel -OnMon {}
    Register-TrackerCollections -State $extra -DataDirectory $root -StorePath $path
    Show-TrackerExtrasView -State $extra -Key 'pokedex'
    $view = $extra.Content.Child
    $view.Measure([Windows.Size]::new(700,600))
    $view.Arrange([Windows.Rect]::new(0,0,700,600))
    $view.UpdateLayout()
    $list = $view.Children[1]
    $container = $list.ItemContainerGenerator.ContainerFromIndex(0)
    function Find-TestCheckBox($node) {
        if ($node -is [Windows.Controls.CheckBox]) { return $node }
        for ($i = 0; $i -lt [Windows.Media.VisualTreeHelper]::GetChildrenCount($node); $i++) {
            $result = Find-TestCheckBox ([Windows.Media.VisualTreeHelper]::GetChild($node,$i))
            if ($result) { return $result }
        }
    }
    $box = Find-TestCheckBox $container
    if (-not $box) { throw 'Pokédex checkbox not realized' }
    $box.IsChecked = $true
    $checkUi = Read-TrackerCollectionStore $path
    if (-not $checkUi.Pokedex.ContainsKey([string]$box.DataContext.SpeciesId)) { throw 'Pokédex checkbox did not save' }
    $view.Children[0].Children[3].IsChecked = $true
    $view.UpdateLayout()
    if ($list.Items.Count -ne 1) { throw 'Pokédex registered filter failed' }
    $box = Find-TestCheckBox ($list.ItemContainerGenerator.ContainerFromIndex(0))
    $box.IsChecked = $false
    $checkUi = Read-TrackerCollectionStore $path
    if ($checkUi.Pokedex.Count -ne 0) { throw 'Pokédex uncheck did not save' }
    if ($list.Items.Count -ne 0) { throw 'Pokédex registered filter did not refresh after uncheck' }
    [IO.File]::Delete($path)
    $failureStore = @{ Version = 1; Pokedex = @{}; Eggs = @(); ReadOnly = $false; Error = '' }
    $failureView = New-TrackerPokedexView -Store $failureStore -Path (Join-Path $PSScriptRoot 'invalid?.json') -Species @([pscustomobject]@{ id=1; name='BULBASAUR' })
    $failureView.Measure([Windows.Size]::new(700,600))
    $failureView.Arrange([Windows.Rect]::new(0,0,700,600))
    $failureView.UpdateLayout()
    $failureList = $failureView.Children[1]
    $failureBox = Find-TestCheckBox ($failureList.ItemContainerGenerator.ContainerFromIndex(0))
    $failureBox.IsChecked = $true
    if ($failureBox.IsChecked -or $failureStore.Pokedex.Count -ne 0) { throw 'Failed Pokédex save was not rolled back visibly' }
    if (-not $failureView.Children[0].Children[5].Text) { throw 'Failed Pokédex save was not reported' }
    $store = Read-TrackerCollectionStore $path
    Set-TrackerPokedexMark $store $path 896 $true
    $again = Read-TrackerCollectionStore $path
    if ($again.ReadOnly -or -not $again.Pokedex.ContainsKey('896')) { throw 'Pokédex not persisted' }
    Set-TrackerPokedexMark $store $path 896 $false
    $id = Set-TrackerCollectionEgg $store $path '' 'Uovo speciale' 'Speciale' 'Possibile Pokémon'
    Add-TrackerCollectionEggQuantity $store $path $id 2
    Add-TrackerCollectionEggQuantity $store $path $id -1
    $again = Read-TrackerCollectionStore $path
    if ($again.ReadOnly -or $again.Pokedex.Count -ne 0 -or @($again.Eggs).Count -ne 1 -or $again.Eggs[0].Quantity -ne 1 -or $again.Eggs[0].Notes -ne 'Possibile Pokémon') { throw 'Egg persistence failed' }
    try { Add-TrackerCollectionEggQuantity $store $path $id -2; throw 'Negative quantity accepted' } catch { if ($_.Exception.Message -eq 'Negative quantity accepted') { throw } }
    [IO.File]::WriteAllText($path, '{invalid', [Text.UTF8Encoding]::new($false))
    $invalid = Read-TrackerCollectionStore $path
    if (-not $invalid.ReadOnly) { throw 'Malformed file accepted' }
    try { Set-TrackerPokedexMark $invalid $path 1 $true; throw 'Corrupt file overwritten' } catch { if ($_.Exception.Message -eq 'Corrupt file overwritten') { throw } }
    if ([IO.File]::ReadAllText($path) -ne '{invalid') { throw 'Malformed file changed' }
    Write-Output 'Collections WPF and persistence checks passed.'
} finally {
    if ([IO.File]::Exists($path)) { [IO.File]::Delete($path) }
}
