"""Build a separate WPF overlay variant with the tracker navigation panels."""
from __future__ import annotations

from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / 'LiveOverlay.ps1'
DESTINATION = ROOT / 'LiveOverlay-Extras.ps1'


def replace_once(text: str, old: str, new: str) -> str:
    if text.count(old) != 1:
        raise ValueError(f'Expected exactly one insertion point: {old[:80]!r}')
    return text.replace(old, new, 1)


def build(source: str) -> str:
    result = replace_once(source,
        '<Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/><RowDefinition Height="*"/><RowDefinition Height="Auto"/></Grid.RowDefinitions>',
        '<Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/><RowDefinition Height="*"/><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/></Grid.RowDefinitions>')
    result = replace_once(result,
        '      <Grid Grid.Row="2">\n        <Grid.RowDefinitions>\n          <RowDefinition Height="0.55*"/>',
        '      <Grid x:Name="MainContent" Grid.Row="2">\n        <Grid.RowDefinitions>\n          <RowDefinition Height="0.55*"/>')
    result = replace_once(result,
        '      <DockPanel Grid.Row="3" Margin="0,10,0,0">',
        '      <ContentControl x:Name="ExtrasNavigation" Grid.Row="3" Margin="0,6,0,0"/>\n      <DockPanel Grid.Row="4" Margin="0,10,0,0">')
    result = replace_once(result,
        "@('MoveDescriptionName','MoveDescriptionText','MoveDescriptionScroll') | ForEach-Object { $controls[$_] = $window.FindName($_) }",
        "@('MoveDescriptionName','MoveDescriptionText','MoveDescriptionScroll','MainContent','ExtrasNavigation') | ForEach-Object { $controls[$_] = $window.FindName($_) }")
    result = replace_once(result,
        "function Update-Overlay {\n    if (-not (Test-Path -LiteralPath $livePath)) {",
        "function Update-Overlay {\n    if (-not (Test-Path -LiteralPath $livePath)) {\n        Sync-TrackerExtrasCoverage $null ''")
    result = replace_once(result,
        "        if (([DateTime]::UtcNow - $liveFile.LastWriteTimeUtc).TotalSeconds -gt $bridgeStaleAfterSeconds) {\n            Set-StarterPreview ''",
        "        if (([DateTime]::UtcNow - $liveFile.LastWriteTimeUtc).TotalSeconds -gt $bridgeStaleAfterSeconds) {\n            Sync-TrackerExtrasCoverage $null ''\n            Set-StarterPreview ''")
    result = replace_once(result,
        "        $playerTypes = if ($player -and $data.ContainsKey('playertypes')) { [string]$data.playertypes } else { '' }",
        "        $playerTypes = if ($player -and $data.ContainsKey('playertypes')) { [string]$data.playertypes } else { '' }\n        Sync-TrackerExtrasCoverage $player $playerTypes")
    setup = r'''
# Additional pages are modular: the active bridge and ROM are unchanged.
. (Join-Path $PSScriptRoot 'TrackerExtras.ps1')
. (Join-Path $PSScriptRoot 'CoverageFeature.ps1')
. (Join-Path $PSScriptRoot 'TrackerInventory.ps1')
. (Join-Path $PSScriptRoot 'TrackerCollections.ps1')
$script:latestCoverageMoves = @()
$script:trackerExtras = New-TrackerExtrasPanel -OnMon { }
$controls.ExtrasNavigation.Content = $script:trackerExtras.Navigation
[System.Windows.Controls.Grid]::SetRow($script:trackerExtras.Content, 0)
[System.Windows.Controls.Grid]::SetRowSpan($script:trackerExtras.Content, 3)
[System.Windows.Controls.Panel]::SetZIndex($script:trackerExtras.Content, 50)
[void]$controls.MainContent.Children.Add($script:trackerExtras.Content)
$coverageResolver = {
    param($move, $defender)
    Get-MoveEffectiveness -MoveType $move.Type -DefenderTypes $defender -MoveKey $move.Key -Category $move.Category -UserItem $move.UserItem -UserTypes $move.UserTypes
}
$script:coveragePanel = New-CoveragePanel -TypeMatchups $typeMatchups -ResolveEffectiveness $coverageResolver -PokemonTypeByKey $pokemonTypeByKey
Register-TrackerExtrasProvider -State $script:trackerExtras -Key 'clipboard' -Provider {
    param($State)
    Update-CoveragePanel -Panel $script:coveragePanel -Moves @($script:latestCoverageMoves)
    return $script:coveragePanel.Element
}
$manualInventoryPath = Join-Path $appRoot 'manual-healing-inventory.json'
Register-TrackerExtrasProvider -State $script:trackerExtras -Key 'heals' -Provider ({
    param($State)
    New-TrackerManualInventoryPanel -DataPath $manualInventoryPath
}.GetNewClosure())
Register-TrackerCollections -State $script:trackerExtras -DataDirectory $PSScriptRoot -StorePath (Join-Path $appRoot 'tracker-collections.json')

function Sync-TrackerExtrasCoverage {
    param($Player, [string]$PlayerTypes)
    try {
        $script:latestCoverageMoves = if ($null -eq $Player) { @() } else {
            @(ConvertTo-CoverageMoves -SnapshotMoves $Player.Moves -TypeByKey $moveTypeByKey -CategoryByKey $moveCategoryByKey -CategoryNames $moveCategoryNames -UserItem $Player.Item -UserTypes $PlayerTypes)
        }
        if ($script:trackerExtras.ActiveView -eq 'clipboard') {
            Update-CoveragePanel -Panel $script:coveragePanel -Moves @($script:latestCoverageMoves)
        }
    } catch {
        $script:latestCoverageMoves = @()
        if ($script:trackerExtras.ActiveView -eq 'clipboard') { Update-CoveragePanel -Panel $script:coveragePanel -Moves @() }
    }
}

'''
    result = replace_once(result, '\nRegister-MoveSelectionHandlers\n', '\n' + setup + 'Register-MoveSelectionHandlers\n')
    return result


if __name__ == '__main__':
    DESTINATION.write_text(build(SOURCE.read_text(encoding='utf-8-sig')), encoding='utf-8-sig', newline='')
    print('Overlay variant created:', DESTINATION)
