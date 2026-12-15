Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
$ErrorActionPreference = 'Stop'
$root = Join-Path $PSScriptRoot '..'
$tokens = $null; $errors = $null
$ast = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $root 'LiveOverlay-RivalPreview-candidate.ps1'), [ref]$tokens, [ref]$errors)
if ($errors.Count) { throw $errors[0] }
$x = $ast.Find({ param($n) $n -is [System.Management.Automation.Language.AssignmentStatementAst] -and $n.Left.Extent.Text.EndsWith('$xaml') }, $true)
Invoke-Expression $x.Extent.Text
$f = $ast.Find({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Set-StarterPreview' }, $true)
Invoke-Expression $f.Extent.Text
$window = [Windows.Markup.XamlReader]::Load([System.Xml.XmlNodeReader]::new($xaml))
$controls = @{StarterPreview=$window.FindName('StarterPreview')}
Set-StarterPreview '2:VESPIQUEN' ''
if ($controls.StarterPreview.Text -notlike '*RIGHT*VESPIQUEN*' -or $controls.StarterPreview.Text -like '*RIVAL*') { throw 'Starter or hidden rival incorrect' }
Set-StarterPreview '2:VESPIQUEN' '0:SCOLIPEDE'
if ($controls.StarterPreview.Text -notlike '*RIGHT*VESPIQUEN*RIVAL*LEFT*SCOLIPEDE*') { throw 'Rival presentation incorrect' }
Set-StarterPreview '2:VESPIQUEN' '?:SCOLIPEDE'
if ($controls.StarterPreview.Text -notlike '*RIVAL: SCOLIPEDE*') { throw 'Duplicate species name missing' }
Set-StarterPreview '1:FLABÉBÉ' '2:TYPE NULL'
if ($controls.StarterPreview.Text -notlike '*CENTER*FLABÉBÉ*RIGHT*TYPE NULL*') { throw 'Unicode or order incorrect' }
Set-StarterPreview '2:VESPIQUEN' "0:SCOLIPEDE`ninjection"
if ($controls.StarterPreview.Text -like '*RIVAL*') { throw 'Invalid rival accepted' }
Set-StarterPreview '' '0:SCOLIPEDE'
if ($controls.StarterPreview.Visibility -ne 'Collapsed') { throw 'Rival without starter accepted' }
Write-Output 'Rival preview rendering, order, UTF-8 and malformed payload checks OK'
