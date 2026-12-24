# L'emulatore che il launcher usa quando si apre: quello scelto, l'mGBA della sua cartella o, al posto di quello di un'altra copia del pacchetto, il suo con le stesse impostazioni. Poi i tasti del controller, che mGBA 0.11 non mette da sé.
$ErrorActionPreference = 'Stop'
$ast = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $PSScriptRoot '..\KaizoIronmonLauncher.ps1'), [ref]$null, [ref]$null)
$ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -in 'Get-Emulator', 'Set-ControllerKeys' }, $true) | ForEach-Object { . ([scriptblock]::Create($_.Extent.Text)) }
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

    $first = Join-Path $temp 'first.ini'; Set-ControllerKeys $first; $keys = [IO.File]::ReadAllText($first); Set-ControllerKeys $first
    if ($keys -cnotmatch '^\n\[gba\.input\.SDLC\]\nkeyA=0\n' -or [IO.File]::ReadAllText($first) -cne $keys) { throw 'Controller keys: first start' }
    if (@([regex]::Matches($keys, '\n\[gba\.input-profile\.(Wireless Controller|XInput Controller #[1-4])\]\nkeyA=0\n')).Count -ne 5) { throw 'Controller keys: names mGBA has its own keys for' }
    if (@([regex]::Matches([IO.File]::ReadAllText("$temp\qt.ini"), '\n\[shortcutProfileButton\.(Wireless%20Controller|XInput%20Controller%20%23[1-4])\]\nloadState=-1\nsaveState=-1\n')).Count -ne 5) { throw 'Controller keys: names mGBA has its own shortcuts for' }
    $keyboard = "[gba.input.QT_K]`nkeyA=90`n`n"; $rest = "`n[ports.qt]`nlastDirectory=C:/Però/[x]`n"
    $from10 = New-File 'from10.ini' "$keyboard[gba.input-profile.Xbox One Controller]`nkeyL=4`nhat0Up=6`naxisUpAxis=-1`ntiltAxisX=2`n$rest"; Set-ControllerKeys $from10
    if ([IO.File]::ReadAllText($from10) -cne "$keyboard[gba.input-profile.Xbox One Controller]`ntiltAxisX=2`n$rest$keys") { throw 'Controller keys: settings of mGBA 0.10' }
    $empty = New-File 'empty.ini' "[gba.input.SDLC]`nkeyA=-1`ndevice0=03`n"; Set-ControllerKeys $empty
    if ([IO.File]::ReadAllText($empty) -cne "[gba.input.SDLC]`ndevice0=03`n$keys") { throw 'Controller keys: never assigned' }
    $text = "[gba.input-profile.Pad]`nkeyA=1`n`n[gba.input.SDLC]`ndevice0=03`nkeyB=-1`nkeyA=1`n"; $chosen = New-File 'chosen.ini' $text; Set-ControllerKeys $chosen
    if ([IO.File]::ReadAllText($chosen) -cne $text) { throw 'Controller keys: the chosen ones were replaced' }
    'Emulator: chosen, missing, own and that of another package, with its settings and the controller keys OK'
} finally { Remove-Item -LiteralPath $temp -Recurse -Force -ErrorAction SilentlyContinue }
