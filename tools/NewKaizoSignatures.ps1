# Per chi mantiene il progetto: rifà KaizoSignatures.json da una ROM di Poly già provata col bridge.
# Gli indirizzi di riferimento sono in $KaizoSymbolDefs (KaizoMap.ps1) e valgono per quella ROM.
#   .\tools\NewKaizoSignatures.ps1 <ROM di Poly.gba> "StartAB 2026-12-05"
param([Parameter(Mandatory)][string]$PolyRom, [Parameter(Mandatory)][string]$Label)
. (Join-Path $PSScriptRoot '..\KaizoMap.ps1')
$sig = New-KaizoSignatures -ReferenceRom ([IO.File]::ReadAllBytes($PolyRom)) -Label $Label
$path = Join-Path $PSScriptRoot '..\KaizoSignatures.json'
[IO.File]::WriteAllText($path, ($sig | ConvertTo-Json -Depth 5 -Compress), (New-Object System.Text.UTF8Encoding($false)))
"Scritto $path"
