# An explicitly manual, local inventory for healing items and berries.
# No game memory or StartAB account is read or modified by this panel.

function Read-TrackerManualInventory {
    param([Parameter(Mandatory)][string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) { return @() }
    $raw = Get-Content -LiteralPath $Path -Raw -Encoding UTF8 -ErrorAction Stop
    if ([string]::IsNullOrWhiteSpace($raw)) { throw (L 'Il file della borsa manuale è vuoto.' 'The manual bag file is empty.')  }
    try { $parsed = ConvertFrom-Json -InputObject $raw -ErrorAction Stop } catch { throw (L 'Impossibile leggere la borsa manuale; il file esistente è stato conservato.' 'Unable to read the manual bag; the existing file was kept.')  }
    if ($null -eq $parsed -or $parsed.version -ne 1 -or $null -eq $parsed.items) { throw (L 'Formato della borsa manuale non riconosciuto; il file esistente è stato conservato.' 'Unknown manual bag format; the existing file was kept.')  }
    $result = [System.Collections.Generic.List[object]]::new()
    foreach ($item in @($parsed.items)) {
        $count = 0
        if ([string]::IsNullOrWhiteSpace([string]$item.name) -or
            ([string]$item.category -notin @('Cure', 'Stato', 'Bacche', 'Altro')) -or
            -not [int]::TryParse([string]$item.count, [ref]$count) -or $count -lt 0 -or $count -gt 9999) {
            throw (L 'Dati della borsa manuale non validi; il file esistente è stato conservato.' 'Invalid manual bag data; the existing file was kept.') 
        }
        $result.Add([pscustomobject]@{ name = [string]$item.name; category = [string]$item.category; count = $count })
    }
    return @($result)
}

function Write-TrackerManualInventory {
    param([Parameter(Mandatory)][string]$Path, [AllowEmptyCollection()][object[]]$Items)
    $parent = Split-Path -Parent $Path
    if (-not (Test-Path -LiteralPath $parent)) { New-Item -ItemType Directory -Path $parent -Force -ErrorAction Stop | Out-Null }
    $payload = @{ version = 1; items = @($Items) } | ConvertTo-Json -Depth 5
    $tempPath = Join-Path $parent ('.inventory-' + [guid]::NewGuid().ToString('N') + '.tmp')
    try {
        [System.IO.File]::WriteAllText($tempPath, $payload, [System.Text.UTF8Encoding]::new($true))
        Move-Item -LiteralPath $tempPath -Destination $Path -Force -ErrorAction Stop
    } finally {
        if (Test-Path -LiteralPath $tempPath) { Remove-Item -LiteralPath $tempPath -Force -ErrorAction SilentlyContinue }
    }
}

function New-TrackerManualInventoryPanel {
    param([Parameter(Mandatory)][string]$DataPath)
    Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
    [xml]$xml = @'
<Grid xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" Background="{DynamicResource BgPanel}" Margin="10">
  <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/><RowDefinition Height="*"/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
  <TextBlock Text="BORSA: CURE, STATI E BACCHE" Foreground="#FFCF4A" FontSize="17" FontWeight="Bold"/>
  <TextBlock Grid.Row="1" Margin="0,6,0,10" Foreground="#B9C6DE" TextWrapping="Wrap" Text="Registro manuale locale: quantità inserite da te, non sincronizzate con il gioco."/>
  <WrapPanel Grid.Row="2" Margin="0,0,0,8">
    <ComboBox x:Name="Category" Width="100" Margin="0,0,6,4" SelectedIndex="0"><ComboBoxItem Content="Cure" Tag="Cure"/><ComboBoxItem Content="Stato" Tag="Stato"/><ComboBoxItem Content="Bacche" Tag="Bacche"/><ComboBoxItem Content="Altro" Tag="Altro"/></ComboBox>
    <TextBox x:Name="ItemName" Width="180" Margin="0,0,6,4" ToolTip="Nome dello strumento"/>
    <TextBox x:Name="Quantity" Width="65" Margin="0,0,6,4" Text="1" ToolTip="Quantità"/>
    <Button x:Name="Save" Content="Salva" Padding="10,4" Margin="0,0,6,4"/>
    <Button x:Name="Remove" Content="Rimuovi selezionato" Padding="10,4" Margin="0,0,0,4"/>
  </WrapPanel>
  <ListBox x:Name="Entries" Grid.Row="3" Background="{DynamicResource Bg}" Foreground="#D4E5FF" BorderBrush="#35445D" ScrollViewer.VerticalScrollBarVisibility="Auto"/>
  <TextBlock x:Name="Message" Grid.Row="4" Margin="0,6,0,0" Foreground="#B9C6DE" TextWrapping="Wrap"/>
</Grid>
'@
    Convert-TrackerXaml $xml @{
        'BORSA: CURE, STATI E BACCHE' = @('BORSA: CURE, STATI E BACCHE', 'BAG: HEALS, STATUS AND BERRIES')
        'Registro manuale locale: quantità inserite da te, non sincronizzate con il gioco.' = @('Registro manuale locale: quantità inserite da te, non sincronizzate con il gioco.', 'Local manual record: quantities you enter, not synced with the game.')
        'Cure' = @('Cure', 'Heals'); 'Stato' = @('Stato', 'Status'); 'Bacche' = @('Bacche', 'Berries'); 'Altro' = @('Altro', 'Other')
        'Nome dello strumento' = @('Nome dello strumento', 'Item name'); 'Quantità' = @('Quantità', 'Quantity')
        'Salva' = @('Salva', 'Save'); 'Rimuovi selezionato' = @('Rimuovi selezionato', 'Remove selected')
    }
    $categoryNames = @{ Cure = (L 'Cure' 'Heals'); Stato = (L 'Stato' 'Status'); Bacche = (L 'Bacche' 'Berries'); Altro = (L 'Altro' 'Other') }
    $panel = [Windows.Markup.XamlReader]::Load([System.Xml.XmlNodeReader]::new($xml))
    $category = $panel.FindName('Category'); $nameBox = $panel.FindName('ItemName')
    $quantity = $panel.FindName('Quantity'); $entries = $panel.FindName('Entries')
    $message = $panel.FindName('Message'); $saveButton = $panel.FindName('Save'); $removeButton = $panel.FindName('Remove')
    $context = @{ Path = $DataPath; Items = [System.Collections.Generic.List[object]]::new(); Readable = $true }
    try { foreach ($entry in @(Read-TrackerManualInventory -Path $DataPath)) { $context.Items.Add($entry) } } catch { $context.Readable = $false; $message.Text = $_.Exception.Message }
    $refresh = {
        $entries.Items.Clear()
        foreach ($entry in @($context.Items | Sort-Object category, name)) {
            $row = [System.Windows.Controls.ListBoxItem]::new()
            $row.Content = '{0}  ·  {1}  × {2}' -f $categoryNames[$entry.category], $entry.name, $entry.count
            $row.Tag = $entry
            [void]$entries.Items.Add($row)
        }
        if ($context.Readable -and $context.Items.Count -eq 0) { $message.Text = L 'Nessuno strumento registrato manualmente.' 'No items recorded manually.' }
    }.GetNewClosure()
    $entries.Add_SelectionChanged({
        $selected = $entries.SelectedItem
        if ($null -eq $selected -or $null -eq $selected.Tag) { return }
        $item = $selected.Tag; $nameBox.Text = $item.name; $quantity.Text = [string]$item.count
        for ($i = 0; $i -lt $category.Items.Count; $i++) { if ([string]$category.Items[$i].Tag -eq [string]$item.category) { $category.SelectedIndex = $i; break } }
    }.GetNewClosure())
    $saveButton.Add_Click({
        if (-not $context.Readable) { return }
        $itemName = $nameBox.Text.Trim(); $count = 0
        if ([string]::IsNullOrWhiteSpace($itemName) -or $itemName.Length -gt 80 -or -not [int]::TryParse($quantity.Text, [ref]$count) -or $count -lt 0 -or $count -gt 9999) {
            $message.Text = L 'Inserisci un nome e una quantità intera tra 0 e 9999.' 'Enter a name and a whole quantity from 0 to 9999.'; return
        }
        $cat = [string]$category.SelectedItem.Tag
        $next = [System.Collections.Generic.List[object]]::new()
        foreach ($item in $context.Items) { if (-not ($item.name -ieq $itemName -and $item.category -eq $cat)) { $next.Add($item) } }
        $next.Add([pscustomobject]@{ name = $itemName; category = $cat; count = $count })
        try { Write-TrackerManualInventory -Path $context.Path -Items @($next); $context.Items = $next; & $refresh; $message.Text = L 'Registro manuale salvato.' 'Manual record saved.' }
        catch { $message.Text = (L 'Salvataggio non riuscito: ' 'Saving failed: ') + $_.Exception.Message }
    }.GetNewClosure())
    $removeButton.Add_Click({
        if (-not $context.Readable -or $null -eq $entries.SelectedItem) { return }
        $selected = $entries.SelectedItem.Tag
        $next = [System.Collections.Generic.List[object]]::new()
        foreach ($item in $context.Items) { if (-not ($item.name -ieq $selected.name -and $item.category -eq $selected.category)) { $next.Add($item) } }
        try { Write-TrackerManualInventory -Path $context.Path -Items @($next); $context.Items = $next; & $refresh; $message.Text = L 'Voce rimossa dal registro manuale.' 'Entry removed from the manual record.' }
        catch { $message.Text = (L 'Salvataggio non riuscito: ' 'Saving failed: ') + $_.Exception.Message }
    }.GetNewClosure())
    & $refresh
    return $panel
}
