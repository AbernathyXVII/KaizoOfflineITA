# Numero in basso a sinistra nella beta: il suo, a parte da quello delle versioni ufficiali, e senza il loro avviso.
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
. (Join-Path $PSScriptRoot '..\TrackerVersion.ps1')
if ($global:TrackerVersion -notmatch '^\d+\.\d+$') { throw "Not a version with two numbers: $global:TrackerVersion" }
if ($global:TrackerBeta -notmatch '^\d+$') { throw "Not a beta number: $global:TrackerBeta" }
$label = [Windows.Controls.TextBlock]::new(); Show-TrackerVersion $label
if ($label.Text -cne "Beta $global:TrackerBeta") { throw "The beta shows: $($label.Text)" }
'Version: the beta shows its own number OK'
