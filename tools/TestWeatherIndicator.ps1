$ErrorActionPreference = 'Stop'
$path = Join-Path $PSScriptRoot '..\LiveOverlay.ps1'
. (Join-Path $PSScriptRoot '..\TrackerLanguage.ps1'); $global:TrackerLanguage = 'en'   # la prova controlla i testi in inglese
$tokens = $null; $errors = $null
$ast = [System.Management.Automation.Language.Parser]::ParseFile($path, [ref]$tokens, [ref]$errors)
if ($errors.Count) { throw $errors[0] }
$fn = $ast.Find({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Set-WeatherIndicator' }, $true)
if ($null -eq $fn) { throw 'Missing weather indicator' }
Invoke-Expression $fn.Extent.Text
$controls = @{
    WeatherIcon = [pscustomobject]@{Text=''; Foreground=''}
    WeatherName = [pscustomobject]@{Text=''; ToolTip=$null}
}
Set-WeatherIndicator -Value 'sun:pending' -Available $true
if ($controls.WeatherName.Text -ne ('Sunny' + [char]0x2026) -or -not $controls.WeatherName.ToolTip) { throw 'Pending sun is not labelled' }
Set-WeatherIndicator -Value 'sun' -Available $true -Pending $true
if ($controls.WeatherName.Text -ne ('Sunny' + [char]0x2026) -or -not $controls.WeatherName.ToolTip) { throw 'Separate pending field is not labelled' }
Set-WeatherIndicator -Value 'rain' -Available $true
if ($controls.WeatherName.Text -ne 'Rain' -or $null -ne $controls.WeatherName.ToolTip) { throw 'Confirmed weather did not replace pending weather' }
Set-WeatherIndicator -Value 'strongwinds' -Available $true
if ($controls.WeatherName.Text -ne 'Strong Winds' -or $controls.WeatherIcon.Text -eq [string][char]0x2014) { throw 'Strong winds not displayed' }
Set-WeatherIndicator -Value '' -Available $true
if ($controls.WeatherName.Text -ne 'None') { throw 'Cleared weather is not displayed' }
Set-WeatherIndicator -Value '' -Available $false
if ($controls.WeatherName.Text -ne [string][char]0x2014) { throw 'Unavailable weather is not displayed' }
Write-Output 'Weather indicator: pending, confirmed, cleared and unavailable OK'
