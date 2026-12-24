Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\MgbaDock.ps1')

# Ogni passo è un controllo del timer: @(mGBA ridotta a icona, tracker ridotto a icona, azione attesa).
function Test-DockSteps([string]$Name, [object[]]$Steps) {
    $state = @{ MgbaMin = $null; MeMin = $null; Expect = $null; Wait = 0 }
    for ($i = 0; $i -lt $Steps.Count; $i++) {
        $got = Get-MgbaDockStep $state $Steps[$i][0] $Steps[$i][1]
        if ($got -ne $Steps[$i][2]) { throw "$Name, passo ${i}: atteso '$($Steps[$i][2])', ottenuto '$got'" }
    }
}

Test-DockSteps 'mGBA trascina il tracker' @(
    ,@($false, $false, ''); ,@($true, $false, 'MinimizeMe'); ,@($true, $true, ''); ,@($false, $true, 'RestoreMe'); ,@($false, $false, ''))

# mGBA è un altro processo: cambia stato qualche controllo dopo il comando, e intanto non si deve ridurre il tracker.
Test-DockSteps 'il tracker trascina mGBA' @(
    ,@($false, $false, ''); ,@($false, $true, 'MinimizeMgba'); ,@($false, $true, ''); ,@($true, $true, ''); ,@($true, $true, '')
    ,@($true, $false, 'RestoreMgba'); ,@($true, $false, ''); ,@($false, $false, ''); ,@($false, $false, ''))

# Se mGBA non risponde, dopo un secondo si smette di aspettare e non si riprova da soli.
$steps = @(,@($false, $false, ''); ,@($false, $true, 'MinimizeMgba'))
for ($i = 0; $i -lt 25; $i++) { $steps += ,@($false, $true, '') }
$steps += ,@($false, $false, '')
Test-DockSteps 'mGBA non risponde' $steps

# Appena trovata mGBA, comanda lei.
Test-DockSteps 'avvio con mGBA ridotta' @(,@($true, $false, 'MinimizeMe'); ,@($true, $true, ''))
Test-DockSteps 'avvio con il tracker ridotto' @(,@($false, $true, 'RestoreMe'); ,@($false, $false, ''))

# Tutte e due ridotte insieme (Win+M) e tornate insieme: niente da fare.
Test-DockSteps 'tutte e due insieme' @(,@($false, $false, ''); ,@($true, $true, ''); ,@($false, $false, ''))

# Mentre si aspetta mGBA, l'utente la ripristina: vince mGBA e il tracker torna.
Test-DockSteps 'mGBA ripristinata subito' @(
    ,@($false, $false, ''); ,@($false, $true, 'MinimizeMgba'); ,@($true, $true, ''); ,@($false, $true, 'RestoreMe'))

# Finestra unica: alla chiusura nella configurazione di mGBA torna la misura del solo gioco, e il resto del file non cambia di un byte.
$file = [IO.Path]::GetTempFileName(); $utf8 = New-Object Text.UTF8Encoding($false)
try {
    $config = "[altro]`nwidth=2250`nheight=811`n[ports.qt]`nheight={1}`nlastDirectory=C:/Città`nwidth={0}`n[ports.qt.mruFiles]`nwidth=2250`n"
    foreach ($case in @(2250, 811, 1166, 777, 'salvata intera'), @(1500, 541, 777, 518, 'salvata con un''altra scala'), @(1166, 805, 1166, 805, 'salvata senza il tracker')) {
        [IO.File]::WriteAllText($file, ($config -f $case[0], $case[1]), $utf8)
        Restore-MgbaSize -Path $file -Wide 2250 -Tall 811 -Width 1166 -Height 777
        if ([IO.File]::ReadAllText($file, $utf8) -cne ($config -f $case[2], $case[3])) { throw "Misura $($case[4]): $([IO.File]::ReadAllText($file, $utf8))" }
    }
} finally { [IO.File]::Delete($file) }

'Aggancio a mGBA: tutte le prove passate.'
