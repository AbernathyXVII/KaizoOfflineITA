Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
$ErrorActionPreference = 'Stop'
$root = Join-Path $PSScriptRoot '..'
. (Join-Path $PSScriptRoot '..\TrackerLanguage.ps1'); $global:TrackerLanguage = 'en'   # la prova controlla i testi in inglese
$tokens = $null; $errors = $null
$ast = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $root 'LiveOverlay.ps1'), [ref]$tokens, [ref]$errors)
if ($errors.Count) { throw $errors[0] }
foreach ($variable in @('$typeMatchups','$xaml','$moveNames','$moveTypeColors','$moveCategoryNames','$moveCategoryColors')) {
    $assignment = $ast.Find({ param($node) $node -is [System.Management.Automation.Language.AssignmentStatementAst] -and $node.Left.Extent.Text.EndsWith($variable) }, $true)
    if ($null -eq $assignment) { throw "Missing $variable" }
    Invoke-Expression $assignment.Extent.Text
}
foreach ($name in @('Get-MoveActualType','Test-MoveStab','Get-MoveEffectiveness','Clear-MoveSelection','Select-MoveDescription','Register-MoveSelectionHandlers','Set-MoveRow')) {
    $fn = $ast.Find({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $name }, $true)
    if ($null -eq $fn) { throw "Missing $name" }
    Invoke-Expression $fn.Extent.Text
}
. (Join-Path $root 'MoveTypeData.ps1')
. (Join-Path $root 'MoveCategoryData.ps1')
$moveDescriptions = [string[]]::new(1000)
$moveDescriptions[10] = 'A hard, full-body attack.'
$moveDescriptions[20] = ('A complete move effect. ' * 45)
$script:selectedMove = $null
$window = [Windows.Markup.XamlReader]::Load([System.Xml.XmlNodeReader]::new($xaml))
$window.WindowStartupLocation = 'Manual'; $window.Left = -30000; $window.Top = -30000
$window.ShowInTaskbar = $false; $window.Opacity = 0
$controls = @{}
foreach ($index in 1..4) {
    foreach ($prefix in @('Move','MoveType','MoveClass','MoveData','MovePp','MoveEffect','EnemyMove','EnemyMoveType','EnemyMoveClass','EnemyMoveData','EnemyMovePp')) {
        $key = $prefix + $index
        $controls[$key] = $window.FindName($key)
        if ($null -eq $controls[$key]) { throw "Missing $key" }
    }
}
foreach ($key in @('MoveDescriptionName','MoveDescriptionText','MoveDescriptionScroll','LevelUpSchedule','LevelUpScheduleHint')) {
    $controls[$key] = $window.FindName($key)
    if ($null -eq $controls[$key]) { throw "Missing $key" }
}
Register-MoveSelectionHandlers
$window.Show(); $window.UpdateLayout()
function Click-Move([object]$control) {
    $eventArgs = [System.Windows.Input.MouseButtonEventArgs]::new([System.Windows.Input.Mouse]::PrimaryDevice, 0, [System.Windows.Input.MouseButton]::Left)
    $eventArgs.RoutedEvent = [System.Windows.UIElement]::MouseLeftButtonUpEvent
    $control.RaiseEvent($eventArgs)
}
Set-MoveRow 1 '10:10:10:TACKLE:0' -OwnerName 'PLAYER'
Click-Move $controls.Move1
if ($controls.MoveDescriptionText.Text -ne $moveDescriptions[10] -or $controls.MoveDescriptionName.Text -ne 'TACKLE') { throw 'Player click did not show description' }
if ($controls.Move1.FontWeight -ne [System.Windows.FontWeights]::Bold) { throw 'Selection is not visible' }
Set-MoveRow 1 '10:9:10:TACKLE:0' -OwnerName 'PLAYER'
if ($controls.MoveDescriptionText.Text -ne $moveDescriptions[10]) { throw 'Description lost during ordinary refresh' }
Set-MoveRow 1 '20:5:5:FLAMETHROWER:0' -OwnerName 'PLAYER'
if ($null -ne $script:selectedMove -or $controls.MoveDescriptionName.Text -ne 'Select a move') { throw 'Old selection survived move replacement' }
Click-Move $controls.Move1
if ($controls.MoveDescriptionText.Text -ne $moveDescriptions[20]) { throw 'Replacement move did not show full description' }
Set-MoveRow 1 '20:5:5:FLAMETHROWER:0' -OwnerName 'ANOTHER POKEMON'
if ($null -ne $script:selectedMove) { throw 'Selection survived a Pokemon change' }
Set-MoveRow 1 '10:10:10:TACKLE:0' 'EnemyMove' -OwnerName 'ENEMY'
Click-Move $controls.EnemyMove1
if ($controls.MoveDescriptionText.Text -ne $moveDescriptions[10]) { throw 'Enemy click did not show description' }
Set-MoveRow 1 '' 'EnemyMove'
if ($null -ne $script:selectedMove -or $controls.MoveDescriptionName.Text -ne 'Select a move') { throw 'Enemy selection survived clearing' }
Set-MoveRow 2 '30:10:10:TACKLE:1' -OwnerName 'PLAYER'
Click-Move $controls.Move2
if ($controls.MoveDescriptionText.Text -ne 'Description not available.') { throw 'Missing description fallback failed' }
Set-MoveRow 3 '20:5:5:FLAMETHROWER:2' -OwnerName 'PLAYER'
Click-Move $controls.Move3
foreach ($width in @(980,1100,1400)) {
    $window.Width = $width; $window.Height = 740; $window.UpdateLayout()
    $left = $controls.MoveDescriptionScroll.TransformToAncestor($window).Transform([System.Windows.Point]::new(0,0))
    $right = $controls.LevelUpSchedule.TransformToAncestor($window).Transform([System.Windows.Point]::new(0,0))
    if ($left.X + $controls.MoveDescriptionScroll.ActualWidth -gt $right.X) { throw "Details overlap schedule at width $width" }
    if ($controls.MoveDescriptionScroll.ActualHeight -le 0 -or $controls.LevelUpSchedule.ActualWidth -le 0) { throw "Missing layout at width $width" }
    if ($controls.MoveDescriptionScroll.ScrollableHeight -le 0) { throw "Long description cannot scroll at width $width" }
}
# Nome moderno della ROM (VISE GRIP) e mossa assente dai dati: la riga resta leggibile e non svuota le altre.
Set-MoveRow 1 '11:29:30:VISE GRIP:0:55:100' -DefenderTypes 'Water|Ground'
if ($controls.MoveType1.Text -ne 'NORMAL' -or $controls.MoveData1.Text -ne '55 / 100%') { throw "VISE GRIP not recognized: $($controls.MoveType1.Text)" }
Set-MoveRow 2 '849:1:1:ALL-OUT PUMMELING:1' -DefenderTypes 'Water|Ground'
if ($controls.Move2.Text -ne 'ALL-OUT PUMMELING' -or $controls.MoveType2.Text -ne '—' -or $controls.MoveData2.Text -ne '— / —') { throw 'Unknown move broke its row' }
# Potenza e precisione arrivano dal bridge, che le legge dalla ROM: Lanciafiamme qui vale 95. Vuote dove il gioco mette i trattini.
foreach ($case in @(@('53:15:15:FLAMETHROWER:0:95:100', '95 / 100%'), @('237:15:15:HIDDEN POWER:0::100', '— / 100%'), @('396:20:20:AURA SPHERE:0:90:', '90 / —'), @('45:40:40:GROWL:0::', '— / —'))) {
    Set-MoveRow 3 $case[0] 'EnemyMove'
    if ($controls.EnemyMoveData3.Text -ne $case[1]) { throw "$($case[0]) shown as $($controls.EnemyMoveData3.Text)" }
}
# In italiano nome tradotto, ma tipo, classe e potenza presi dal nome della ROM.
$global:TrackerLanguage = 'it'
Set-MoveRow 1 '11:29:30:VISE GRIP:0:55:100' -DefenderTypes 'Water|Ground'
if ($controls.Move1.Text -ne 'PRESA' -or $controls.MoveType1.Text -ne 'NORMALE' -or $controls.MoveClass1.Text -ne 'FISICA' -or $controls.MoveData1.Text -ne '55 / 100%') { throw "Italian row wrong: $($controls.Move1.Text) $($controls.MoveType1.Text) $($controls.MoveClass1.Text) $($controls.MoveData1.Text)" }
$global:TrackerLanguage = 'en'
$window.Close()
Write-Output 'Move descriptions: modern and unknown move names, ROM power and accuracy, player/enemy clicks, refresh, replacement, clearing, missing data and responsive scrolling OK'
