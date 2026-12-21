$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
$root = Split-Path -Parent $PSScriptRoot
. (Join-Path $root 'CoverageFeature.ps1')
. (Join-Path $PSScriptRoot '..\TrackerLanguage.ps1'); $global:TrackerLanguage = 'it'   # la prova controlla i testi in italiano
$tokens = $null; $errors = $null
$ast = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $root 'LiveOverlay.ps1'), [ref]$tokens, [ref]$errors)
if ($errors.Count) { throw $errors[0] }
$chart = $ast.Find({ param($n) $n -is [System.Management.Automation.Language.AssignmentStatementAst] -and $n.Left.Extent.Text -eq '$typeMatchups' }, $true)
$fn = $ast.FindAll({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -in 'Get-MoveActualType','Get-MoveEffectiveness' }, $true)
if (-not $chart -or @($fn).Count -ne 2) { throw 'Existing chart or move resolver not found' }
Invoke-Expression $chart.Extent.Text
$fn | ForEach-Object { Invoke-Expression $_.Extent.Text }
$resolver = { param($move, $defender)
    Get-MoveEffectiveness -MoveType $move.Type -DefenderTypes $defender -MoveKey $move.Key -Category $move.Category -UserItem $move.UserItem -UserTypes $move.UserTypes
}
$moves = @(ConvertTo-CoverageMoves -SnapshotMoves '53:15:15:FLAMETHROWER:0:95:100:Fire:Special;45:40:40:GROWL:1::100:Normal:Status;85:15:15:THUNDERBOLT:2:95:100:Electric:Special')
if ($moves.Count -ne 2) { throw 'Status moves should not be included' }
$report = @(Get-CoverageReport -Moves $moves -TypeMatchups $typeMatchups -ResolveEffectiveness $resolver)
if ($report.Count -ne 18) { throw 'Expected all 18 defending types' }
foreach ($test in @(@('Grass','x2'), @('Water','x2'), @('Ground','x1'), @('Dragon','x0.5'))) {
    $row = $report | Where-Object Type -eq $test[0]
    if ($row.Display -ne $test[1] -or $row.Uncertain) { throw "Unexpected coverage for $($test[0]): $($row.Display)" }
}
$normal = @(ConvertTo-CoverageMoves -SnapshotMoves '33:35:35:TACKLE:0:50:100:Normal:Physical')
$report = @(Get-CoverageReport -Moves $normal -TypeMatchups $typeMatchups -ResolveEffectiveness $resolver)
if (($report | Where-Object Type -eq 'Ghost').Display -ne 'x0') { throw 'Normal attacks must be immune against Ghost' }
$report = @(Get-CoverageReport -Moves @() -ManualTypes @('Fire','Electric','Fire','NotAType') -TypeMatchups $typeMatchups -ResolveEffectiveness $resolver)
if (($report | Where-Object Type -eq 'Water').Display -ne 'x2') { throw 'Manual coverage must use the best selected type' }
# Tipo che dipende dal meteo, e riga di un bridge più vecchio senza tipo né classe: restano sconosciuti.
foreach ($raw in '311:10:10:WEATHER BALL:0:50:100:Normal:Special', '33:35:35:TACKLE:0') {
    $unknown = @(ConvertTo-CoverageMoves -SnapshotMoves $raw)
    $report = @(Get-CoverageReport -Moves $unknown -ManualTypes @('Fire') -TypeMatchups $typeMatchups -ResolveEffectiveness $resolver)
    $grass = $report | Where-Object Type -eq 'Grass'
    if ($grass.Display -ne 'x2' -or -not $grass.Uncertain) { throw "$raw must mark the best result as incomplete" }
}
$noData = @(Get-CoverageReport -Moves @() -TypeMatchups $typeMatchups -ResolveEffectiveness $resolver)
if (@($noData | Where-Object { $_.Display -ne '—' }).Count -ne 0) { throw 'No data must not fabricate coverage' }
$sampleSpecies = @{ DRAGONITE = 'Dragon|Flying'; SWAMPERT = 'Water|Ground'; LOTAD = 'Water|Grass'; BADTYPE = 'NotAType' }
$species = @(Get-CoverageSpecies -PokemonTypeByKey $sampleSpecies -ManualTypes @('Ice') -TypeMatchups $typeMatchups -ResolveEffectiveness $resolver)
if ($species.Count -ne 3 -or ($species | Where-Object Name -eq 'DRAGONITE').Display -ne 'x4') { throw 'Dual-type species coverage should multiply both type factors' }
$species = @(Get-CoverageSpecies -PokemonTypeByKey $sampleSpecies -ManualTypes @('Fire','Electric') -TypeMatchups $typeMatchups -ResolveEffectiveness $resolver)
if (($species | Where-Object Name -eq 'LOTAD').Display -ne 'x1') { throw 'Do not multiply the best move against each type independently' }
$species = @(Get-CoverageSpecies -PokemonTypeByKey $sampleSpecies -ManualTypes @('Ground') -TypeMatchups $typeMatchups -ResolveEffectiveness $resolver)
if (($species | Where-Object Name -eq 'DRAGONITE').Display -ne 'x0') { throw 'Ground should not hit a Dragon/Flying defender on type chart' }
$panel = New-CoveragePanel -TypeMatchups $typeMatchups -ResolveEffectiveness $resolver -PokemonTypeByKey $sampleSpecies
Update-CoveragePanel -Panel $panel -Moves $normal
if ($panel.Rows.Ghost.Text -notmatch 'x0') { throw 'Panel did not display immunity' }
$panel.ShowSpecies.IsChecked = $true
if ($panel.SpeciesList.Items.Count -ne 3) { throw 'Optional Pokémon list did not populate' }
$cached = $panel.SpeciesCache
$panel.SpeciesSearch.Text = 'dragon'
if ($panel.SpeciesList.Items.Count -ne 1 -or $panel.SpeciesList.Items[0] -notmatch 'DRAGONITE') { throw 'Pokémon search filter failed' }
if (-not [object]::ReferenceEquals($cached, $panel.SpeciesCache)) { throw 'Search should not recalculate Pokémon coverage' }
Update-CoveragePanel -Panel $panel -Moves $normal
if (-not [object]::ReferenceEquals($cached, $panel.SpeciesCache)) { throw 'Repeated snapshot should reuse coverage cache' }
$panel.SpeciesSearch.Text = ''
$panel.Checks.Fire.IsChecked = $true
if ($panel.Rows.Grass.Text -notmatch 'x2') { throw 'Selecting a manual type did not refresh the panel' }
if ([object]::ReferenceEquals($cached, $panel.SpeciesCache)) { throw 'Changing selected attack types should invalidate species coverage cache' }
Update-CoveragePanel -Panel $panel -Moves @()
if ($panel.Rows.Grass.Text -notmatch 'x2') { throw 'Manual selection was lost on snapshot change' }
$panel.Checks.Fire.IsChecked = $false
if ($panel.Rows.Grass.Text -notmatch '—') { throw 'Clearing the last selection must show no data' }
$panel.ShowSpecies.IsChecked = $false
if ($null -ne $panel.SpeciesList.ItemsSource -or $panel.SpeciesSearch.IsEnabled) { throw 'Optional Pokémon list should be hidden' }
Write-Output 'Coverage: snapshots, manual types, dual-type species, filtering, cache, unknowns and WPF refresh OK'
