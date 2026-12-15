Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
$ErrorActionPreference='Stop'
$root=Join-Path $PSScriptRoot '..'
$tok=$null;$err=$null
$ast=[System.Management.Automation.Language.Parser]::ParseFile((Join-Path $root 'LiveOverlay-Schedule-candidate.ps1'),[ref]$tok,[ref]$err)
if($err.Count){throw $err[0]}
$x=$ast.Find({param($n) $n -is [System.Management.Automation.Language.AssignmentStatementAst] -and $n.Left.Extent.Text.EndsWith('$xaml')},$true)
Invoke-Expression $x.Extent.Text
$f=$ast.Find({param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Set-LevelUpSchedule'},$true)
Invoke-Expression $f.Extent.Text
$win=[Windows.Markup.XamlReader]::Load([System.Xml.XmlNodeReader]::new($xaml))
$controls=@{LevelUpSchedule=$win.FindName('LevelUpSchedule');LevelUpScheduleHint=$win.FindName('LevelUpScheduleHint')}
Set-LevelUpSchedule -Levels @()
$text=[string]::Join('',@($controls.LevelUpSchedule.Inlines|ForEach-Object {$_.Text}))
if($text -ne 'LEVEL-UP DATA UNAVAILABLE' -or $controls.LevelUpScheduleHint.Text -like '*has no level-up*'){throw 'Unresolved data described as definite absence'}
Set-LevelUpSchedule -Levels @(5,9,14) -CurrentLevel 8
$text=[string]::Join('',@($controls.LevelUpSchedule.Inlines|ForEach-Object {$_.Text}))
if($text -notlike '*LV.5*LV.9*LV.14*'){throw 'Valid schedule not displayed'}
Write-Output 'Overlay schedule: neutral unknown state and valid levels OK'
