Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
$ErrorActionPreference = 'Stop'
$overlay = Join-Path $PSScriptRoot '..\LiveOverlay.ps1'
. (Join-Path $PSScriptRoot '..\TrackerLanguage.ps1'); $global:TrackerLanguage = 'en'   # la prova controlla i testi in inglese
$tokens = $null; $errors = $null
$ast = [System.Management.Automation.Language.Parser]::ParseFile($overlay, [ref]$tokens, [ref]$errors)
if ($errors.Count) { throw $errors[0] }
$fn = $ast.Find({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Set-StatusIndicator' }, $true)
if ($null -eq $fn) { throw 'Status renderer not found' }
Invoke-Expression $fn.Extent.Text
$controls = @{}
$panels = @{}
foreach ($side in @('Player', 'Enemy')) {
    $panel = [System.Windows.Controls.StackPanel]::new()
    $header = [System.Windows.Controls.TextBlock]::new()
    $header.Text = 'STATUS'; $header.FontFamily = 'Consolas'; $header.FontSize = 9
    $badge = [System.Windows.Controls.Border]::new()
    $badge.Width = 29; $badge.Height = 29; $badge.Margin = [System.Windows.Thickness]::new(0,2,0,1)
    $icon = [System.Windows.Controls.TextBlock]::new()
    $icon.FontFamily = 'Consolas'; $icon.FontSize = 10; $icon.FontWeight = [System.Windows.FontWeights]::Bold
    $badge.Child = $icon
    $name = [System.Windows.Controls.TextBlock]::new()
    $name.FontFamily = 'Consolas'; $name.FontSize = 9; $name.MaxWidth = 68
    $name.TextWrapping = [System.Windows.TextWrapping]::Wrap
    [void]$panel.Children.Add($header); [void]$panel.Children.Add($badge); [void]$panel.Children.Add($name)
    $controls[$side + 'StatusBadge'] = $badge
    $controls[$side + 'StatusIcon'] = $icon
    $controls[$side + 'StatusName'] = $name
    $panels[$side] = $panel
}
$cases = @{
    'poison' = @('PSN', 'Poison'); 'paralysis' = @('PAR', 'Paralysis');
    'frozen' = @('FRZ', 'Frozen'); 'sleeping' = @('SLP', 'Sleeping'); 'burn' = @('BRN', 'Burn')
}
foreach ($side in @('Player', 'Enemy')) {
    foreach ($entry in $cases.GetEnumerator()) {
        $enemy = $side -eq 'Enemy'
        Set-StatusIndicator -Value ($entry.Key + ':confusion') -Available $true -Enemy:$enemy
        if ($controls[$side + 'StatusIcon'].Text -ne ($entry.Value[0] + '+CNF')) { throw "Missing combined icon: $side $($entry.Key)" }
        if ($controls[$side + 'StatusName'].Text -ne ($entry.Value[1] + "`nConfusion")) { throw "Missing combined label: $side $($entry.Key)" }
        $panels[$side].Measure([System.Windows.Size]::new(68, [double]::PositiveInfinity))
        if ($panels[$side].DesiredSize.Height -gt 75) { throw "Status covers name: $side $($entry.Key) ($($panels[$side].DesiredSize.Height))" }
        Set-StatusIndicator -Value $entry.Key -Available $true -Enemy:$enemy
        if ($controls[$side + 'StatusIcon'].Text -ne $entry.Value[0] -or $controls[$side + 'StatusBadge'].Width -ne 29) { throw 'Confusion did not clear' }
    }
    Set-StatusIndicator -Value 'confusion' -Available $true -Enemy:($side -eq 'Enemy')
    if ($controls[$side + 'StatusIcon'].Text -ne 'CNF') { throw 'Confusion-only indicator missing' }
    Set-StatusIndicator -Value '' -Available $true -Enemy:($side -eq 'Enemy')
    if ($controls[$side + 'StatusName'].Text -ne 'None' -or $null -ne $controls[$side + 'StatusBadge'].ToolTip) { throw 'Cleared status retained' }
}
Write-Host 'WPF status indicators: all combinations, both sides, clearing and layout OK'
