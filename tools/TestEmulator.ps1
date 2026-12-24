# L'emulatore che il launcher usa quando si apre: quello scelto, l'mGBA della sua cartella o, al posto di quello di un'altra copia del pacchetto, il suo con le stesse impostazioni.
$ErrorActionPreference = 'Stop'
$ast = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $PSScriptRoot '..\KaizoIronmonLauncher.ps1'), [ref]$null, [ref]$null)
$ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Get-Emulator' }, $true) | ForEach-Object { . ([scriptblock]::Create($_.Extent.Text)) }
$temp = Join-Path ([IO.Path]::GetTempPath()) ("kaizo-emulator-" + [Guid]::NewGuid())
function New-File([string]$Name, [string]$Text = '') { $path = Join-Path $temp $Name; [void][IO.Directory]::CreateDirectory((Split-Path -Parent $path)); [IO.File]::WriteAllText($path, $Text); return $path }
function Assert-Emulator([string]$Why, [string]$Chosen, [string]$Expected) { $found = Get-Emulator $Chosen $script:own; if ($found -cne $Expected) { throw "${Why}: $found" } }
try {
    $own = New-File 'new\mgba\mGBA.exe'; $null = New-File 'new\KaizoIronmonLauncher.ps1'
    $mine = New-File 'emus\mGBA\mGBA.exe'; $other = New-File 'other.exe'; $old = New-File 'old\mgba\mGBA.exe'; $null = New-File 'old\KaizoIronmonLauncher.ps1'
    Assert-Emulator 'Nothing chosen' '' $own
    Assert-Emulator 'Chosen and gone' (Join-Path $temp 'gone\mGBA.exe') $own
    Assert-Emulator 'Chosen by the user' $mine $mine
    Assert-Emulator 'Another emulator' $other $other
    Assert-Emulator 'Its own' $own $own
    Assert-Emulator 'The one of another package, never used' $old $own
    if (Test-Path (Join-Path $temp 'new\mgba\config.ini')) { throw 'Settings from nowhere' }

    $null = New-File 'old\mgba\config.ini' 'keys'; $null = New-File 'old\mgba\qt.ini' 'controller'
    Assert-Emulator 'The one of another package' $old $own
    if ([IO.File]::ReadAllText("$temp\new\mgba\config.ini") -cne 'keys' -or [IO.File]::ReadAllText("$temp\new\mgba\qt.ini") -cne 'controller') { throw 'Settings not kept' }
    $null = New-File 'old\mgba\config.ini' 'other keys'
    Assert-Emulator 'Again' $old $own
    if ([IO.File]::ReadAllText("$temp\new\mgba\config.ini") -cne 'keys') { throw 'Its own settings were replaced' }

    [IO.File]::Delete($own)
    Assert-Emulator 'Package without mGBA' $old $old
    'Emulator: chosen, missing, own and that of another package, with its settings OK'
} finally { Remove-Item -LiteralPath $temp -Recurse -Force -ErrorAction SilentlyContinue }
