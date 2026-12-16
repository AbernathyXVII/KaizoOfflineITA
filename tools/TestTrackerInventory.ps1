$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
. (Join-Path $PSScriptRoot '..\TrackerInventory.ps1')
. (Join-Path $PSScriptRoot '..\TrackerLanguage.ps1'); $global:TrackerLanguage = 'it'   # la prova controlla i testi in italiano
$path = Join-Path $PSScriptRoot ('inventory-test-' + [guid]::NewGuid().ToString('N') + '.json')
try {
    $panel = New-TrackerManualInventoryPanel -DataPath $path
    $panel.FindName('ItemName').Text = 'Potion'
    $panel.FindName('Quantity').Text = '3'
    $panel.FindName('Save').RaiseEvent([System.Windows.RoutedEventArgs]::new([System.Windows.Controls.Button]::ClickEvent))
    $items = @(Read-TrackerManualInventory -Path $path)
    if ($items.Count -ne 1 -or $items[0].name -ne 'Potion' -or $items[0].count -ne 3) { throw 'Inventory save failed.' }
    $second = New-TrackerManualInventoryPanel -DataPath $path
    if ($second.FindName('Entries').Items.Count -ne 1) { throw 'Inventory did not persist.' }
    $second.FindName('Entries').SelectedIndex = 0
    $second.FindName('Remove').RaiseEvent([System.Windows.RoutedEventArgs]::new([System.Windows.Controls.Button]::ClickEvent))
    if (@(Read-TrackerManualInventory -Path $path).Count -ne 0) { throw 'Inventory removal failed.' }
    [System.IO.File]::WriteAllText($path, '{broken')
    $third = New-TrackerManualInventoryPanel -DataPath $path
    $third.FindName('ItemName').Text = 'Do not overwrite'
    $third.FindName('Save').RaiseEvent([System.Windows.RoutedEventArgs]::new([System.Windows.Controls.Button]::ClickEvent))
    if ([System.IO.File]::ReadAllText($path) -ne '{broken') { throw 'Invalid inventory was overwritten.' }
    Write-Output 'Manual inventory WPF: save, reload, delete and invalid-file protection OK'
} finally {
    Remove-Item -LiteralPath $path -ErrorAction SilentlyContinue
}
