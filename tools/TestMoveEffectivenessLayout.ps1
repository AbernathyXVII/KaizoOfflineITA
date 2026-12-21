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
foreach ($name in @('Get-MoveActualType','Test-MoveStab','Get-MoveEffectiveness','Set-MoveRow')) {
    $fn = $ast.Find({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $name }, $true)
    if ($null -eq $fn) { throw "Missing $name" }
    Invoke-Expression $fn.Extent.Text
}
$window = [Windows.Markup.XamlReader]::Load([System.Xml.XmlNodeReader]::new($xaml))
$window.WindowStartupLocation = 'Manual'
$window.Left = -32000
$window.Top = -32000
$window.ShowInTaskbar = $false
$window.ShowActivated = $false
$window.Opacity = 0
$window.Show()
$controls = @{}
foreach ($index in 1..4) {
    foreach ($prefix in @('Move','MoveType','MoveClass','MoveData','MovePp','MoveEffect')) {
        $key = $prefix + $index
        $controls[$key] = $window.FindName($key)
        if ($null -eq $controls[$key]) { throw "Missing $key" }
    }
}
Set-MoveRow 1 '1:10:10:FLAMETHROWER:0:95:100:Fire:Special' -DefenderTypes 'Grass|Bug'
if ($controls.MoveEffect1.Text -cne '(x4)') { throw 'Wrong rendered multiplier' }
Set-MoveRow 2 '1:10:10:FREEZE-DRY:0:70:100:Ice:Special' -DefenderTypes 'Water|Dragon'
if ($controls.MoveEffect2.Text -cne '(x4)') { throw 'Wrong rendered Freeze-Dry multiplier' }
Set-MoveRow 3 '1:10:10:GROWL:0::100:Normal:Status' -DefenderTypes 'Water'
if ($controls.MoveEffect3.Text -cne '') { throw 'Status move has damage multiplier' }
Set-MoveRow 4 '672:10:10:MULTI-ATTACK:2:90:100:Normal:Physical' -DefenderTypes 'Fire|Ghost' -UserItem 0
if ($controls.MoveEffect4.Text -cne '(x0)') { throw 'Multi-Attack without held item must show Ghost immunity' }
Set-MoveRow 4 '649:10:10:REVELATION DANCE:2:90:100:Normal:Special' -DefenderTypes 'Water|Ground' -UserTypes 'Grass'
if ($controls.MoveEffect4.Text -cne '(x4)' -or $controls.MoveType4.Text -cne 'GRASS') { throw 'Revelation Dance must show its live type and multiplier' }
Set-MoveRow 1 '1:10:10:FLAMETHROWER:0:95:100:Fire:Special' -DefenderTypes ''
if ($controls.MoveEffect1.Text -cne '') { throw 'Multiplier retained after opponent disappears' }
Set-MoveRow 1 '1:10:10:FLAMETHROWER:0:95:100:Fire:Special' -DefenderTypes 'Grass|Bug'
$window.Width = 980
$window.Height = 740
$window.UpdateLayout()
foreach ($index in 1..2) {
    $effect = $controls[('MoveEffect' + $index)]
    if ($effect.ActualWidth -lt $effect.DesiredSize.Width - $effect.Margin.Left - $effect.Margin.Right - 0.1) { throw "Multiplier clipped on row $index" }
}
# A short move must not stretch its name cell to the far edge: the multiplier
# belongs directly after the rendered text. A long name may be trimmed, but the
# multiplier must remain inside the move column at minimum and default widths.
Set-MoveRow 1 '1:10:10:TACKLE:0:50:100:Normal:Physical' -DefenderTypes 'Normal'
Set-MoveRow 2 '1:10:10:HYPERSPACE FURY:0:100::Dark:Physical' -DefenderTypes 'Ghost'
foreach ($width in @(980, 1100, 1400)) {
    $window.Width = $width
    $window.UpdateLayout()
    $name = $controls.Move1
    $intrinsic = [System.Windows.Controls.TextBlock]::new()
    $intrinsic.Text = $name.Text
    $intrinsic.FontFamily = $name.FontFamily
    $intrinsic.FontSize = $name.FontSize
    $intrinsic.FontWeight = $name.FontWeight
    $intrinsic.Measure([System.Windows.Size]::new([double]::PositiveInfinity,[double]::PositiveInfinity))
    if ([Math]::Abs($name.ActualWidth - $intrinsic.DesiredSize.Width) -gt 1) { throw "Short name cell stretched at width $width (actual $($name.ActualWidth), intrinsic $($intrinsic.DesiredSize.Width), effect $($controls.MoveEffect1.ActualWidth), parent $($name.Parent.ActualWidth), window $($window.ActualWidth))" }
    foreach ($index in 1..2) {
        $move = $controls[('Move' + $index)]
        $effect = $controls[('MoveEffect' + $index)]
        $moveX = $move.TranslatePoint([System.Windows.Point]::new(0,0),$window).X
        $effectX = $effect.TranslatePoint([System.Windows.Point]::new(0,0),$window).X
        if ($effect.Text -eq '' -or $effect.ActualWidth -lt $effect.DesiredSize.Width - $effect.Margin.Left - $effect.Margin.Right - 0.1) { throw "Multiplier clipped or missing for row $index at width $width" }
        if ($effectX -lt ($moveX + $move.ActualWidth) -or $effectX -gt ($moveX + $move.ActualWidth + 4)) { throw "Multiplier separated from move on row $index at width $width" }
        $class = $controls[('MoveClass' + $index)]
        $classX = $class.TranslatePoint([System.Windows.Point]::new(0,0),$window).X
        if ($effectX + $effect.ActualWidth -gt $classX + 0.1) { throw "Multiplier overlaps move class on row $index at width $width" }
    }
}
$window.Close()
Write-Host 'WPF move multipliers: adjacent to short and long moves, without clipping or overlap OK'
