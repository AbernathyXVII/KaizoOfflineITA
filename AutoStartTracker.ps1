# Parte da AVVIA LA ROM: carica mGBA-KaizoBridge.lua nell'mGBA appena aperto e poi apre il tracker; quello di un'altra versione rimasto aperto viene sostituito.
# mGBA dalla 0.11 lo carica da sé (-ByItself: il launcher l'ha avviato con --script). La 0.10 non lo sa fare: qui si usano i suoi menu
# Tools › Scripting... › File › Load script... con UI Automation. Poi si chiude la finestra Scripting, che si apre comunque (il bridge resta attivo).
# Solo su un mGBA appena avviato: in uno già aperto il bridge potrebbe esserci già, e due bridge scriverebbero gli stessi file.
param([int]$ProcessId, [string]$ScriptPath, [switch]$NoBridge, [switch]$ByItself)
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes, PresentationFramework
. (Join-Path $PSScriptRoot 'TrackerLanguage.ps1')
# Mentre la scelta del file è aperta, UI Automation va in timeout sulle finestre di Qt: dialogo e campi si cercano con Windows.
Add-Type -Namespace KaizoAutoStart -Name Win32 -UsingNamespace System.Text -MemberDefinition @'
[DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern IntPtr SendMessage(IntPtr window, int message, IntPtr wParam, string lParam);
[DllImport("user32.dll")] public static extern bool PostMessage(IntPtr window, int message, IntPtr wParam, IntPtr lParam);
public delegate bool EnumProc(IntPtr window, IntPtr data);
[DllImport("user32.dll")] static extern bool EnumWindows(EnumProc callback, IntPtr data);
[DllImport("user32.dll")] static extern bool EnumChildWindows(IntPtr parent, EnumProc callback, IntPtr data);
[DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr window, out uint processId);
[DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr window);
[DllImport("user32.dll")] static extern int GetDlgCtrlID(IntPtr window);
[DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetClassName(IntPtr window, StringBuilder name, int size);
static string ClassOf(IntPtr window) { var name = new StringBuilder(64); GetClassName(window, name, 64); return name.ToString(); }
// Finestra di scelta file (#32770) visibile del processo.
public static IntPtr FindDialog(uint processId) {
    IntPtr found = IntPtr.Zero;
    EnumWindows((window, data) => { uint owner; GetWindowThreadProcessId(window, out owner); if (owner == processId && IsWindowVisible(window) && ClassOf(window) == "#32770") { found = window; return false; } return true; }, IntPtr.Zero);
    return found;
}
// Controllo dentro il dialogo, per classe e numero (1148 il nome del file, 1 Apri).
public static IntPtr FindControl(IntPtr dialog, string className, int id) {
    IntPtr found = IntPtr.Zero;
    EnumChildWindows(dialog, (window, data) => { if (GetDlgCtrlID(window) == id && ClassOf(window) == className) { found = window; return false; } return true; }, IntPtr.Zero);
    return found;
}
'@
$A = [Windows.Automation.AutomationElement]; $T = [Windows.Automation.TreeScope]
$menuItemType = New-Object Windows.Automation.PropertyCondition($A::ControlTypeProperty, [Windows.Automation.ControlType]::MenuItem)
$livePath = Join-Path $env:LOCALAPPDATA 'KaizoIronmonRunDesk\vbam-live.txt'

function Get-ProcessWindows { @($A::RootElement.FindAll($T::Children, (New-Object Windows.Automation.PropertyCondition($A::ProcessIdProperty, $ProcessId)))) }
function Wait-Until([scriptblock]$Test, [int]$Seconds) {
    $end = [DateTime]::UtcNow.AddSeconds($Seconds)
    while ([DateTime]::UtcNow -lt $end) {
        $value = & $Test
        if ($value) { return $value }
        if ((Get-Process -Id $ProcessId -ErrorAction SilentlyContinue) -eq $null) { throw 'mGBA chiuso' }
        Start-Sleep -Milliseconds 300
    }
    return $null
}
# Voce di un menu, per nome (inglese o italiano: mGBA usa la lingua di Windows) o, in un'altra lingua, per posizione.
function Find-Item([object[]]$Items, [string[]]$Names, [int]$Index) {
    $byName = @($Items | Where-Object { $_.Current.Name -in $Names })
    if ($byName.Count) { return $byName[0] }
    if ($Index -lt $Items.Count) { return $Items[$Index] }
    return $null
}
# Apre un menu della barra di $Window e preme una sua voce. La pressione va in un altro thread:
# una voce che apre una finestra modale (Load script...) non risponde finché quella resta aperta.
function Invoke-Menu($Window, [string[]]$MenuNames, [int]$MenuIndex, [string[]]$ItemNames, [int]$ItemIndex) {
    $menu = Find-Item @($Window.FindAll($T::Descendants, $menuItemType)) $MenuNames $MenuIndex
    if (-not $menu) { throw "Menu $($MenuNames[0]) non trovato" }
    # Il menu si apre solo con la finestra in primo piano: se il fuoco scappa (il tracker che si aggancia) si riprova.
    for ($try = 0; $try -lt 5; $try++) {
        try { $Window.SetFocus() } catch {}
        Start-Sleep -Milliseconds 300
        $menu.GetCurrentPattern([Windows.Automation.ExpandCollapsePattern]::Pattern).Expand(); Start-Sleep -Milliseconds 700
        # Qt mette le voci del menu aperto sotto la sua voce della barra, non nella finestra del menu.
        $items = @($menu.FindAll($T::Descendants, $menuItemType))
        if ($items.Count) { break }
    }
    $item = Find-Item $items $ItemNames $ItemIndex
    if (-not $item) { throw "Voce $($ItemNames[0]) non trovata" }
    $worker = [powershell]::Create().AddScript({ param($element) $element.GetCurrentPattern([Windows.Automation.InvokePattern]::Pattern).Invoke() }).AddArgument($item)
    [void]$worker.BeginInvoke()
}

# Sceglie il bridge dai menu e restituisce il momento in cui l'ha fatto.
function Open-Bridge {
    # mGBA è pronto quando il titolo ha il gioco: «mGBA - POKEMON FIRE (60 fps) - 0.10.5», non solo «mGBA - 0.10.5».
    $main = Wait-Until { $p = Get-Process -Id $ProcessId -ErrorAction SilentlyContinue; if ($p -and $p.MainWindowHandle -ne 0 -and ($p.MainWindowTitle -split ' - ').Count -ge 3) { $A::FromHandle($p.MainWindowHandle) } } 60
    if (-not $main) { throw 'Il gioco non si è aperto in mGBA' }
    $mainHandle = $main.Current.NativeWindowHandle
    Invoke-Menu $main @('Tools', 'Strumenti') 3 @('Scripting...') 4
    $scripting = Wait-Until { Get-ProcessWindows | Where-Object { $_.Current.NativeWindowHandle -ne $mainHandle -and $_.Current.ControlType -eq [Windows.Automation.ControlType]::Window } | Select-Object -First 1 } 10
    if (-not $scripting) { throw 'La finestra Scripting non si è aperta' }
    Invoke-Menu $scripting @('File') 0 @('Load script...', 'Carica script...') 0
    $dialog = Wait-Until { $d = [KaizoAutoStart.Win32]::FindDialog($ProcessId); if ($d -ne [IntPtr]::Zero) { $d } } 10
    if (-not $dialog) { throw 'La scelta del file non si è aperta' }
    $edit = Wait-Until { $e = [KaizoAutoStart.Win32]::FindControl($dialog, 'Edit', 1148); if ($e -ne [IntPtr]::Zero) { $e } } 5
    $open = [KaizoAutoStart.Win32]::FindControl($dialog, 'Button', 1)
    if (-not $edit -or $open -eq [IntPtr]::Zero) { throw 'Campo del nome o pulsante Apri non trovati' }
    $loadedAt = [DateTime]::UtcNow
    [void][KaizoAutoStart.Win32]::SendMessage($edit, 0x000C, [IntPtr]::Zero, $ScriptPath)   # WM_SETTEXT
    [void][KaizoAutoStart.Win32]::PostMessage($open, 0x00F5, [IntPtr]::Zero, [IntPtr]::Zero)   # BM_CLICK
    return $loadedAt
}
function Import-Bridge {
    $loadedAt = if ($ByItself) { (Get-Process -Id $ProcessId).StartTime.ToUniversalTime() } else { Open-Bridge }
    # Il bridge è partito quando riscrive il file live.
    $running = Wait-Until { [IO.File]::Exists($livePath) -and [IO.File]::GetLastWriteTimeUtc($livePath) -gt $loadedAt } $(if ($ByItself) { 60 } else { 15 })
    if (-not $running) { throw 'Il bridge non scrive il file live' }
    # La finestra Scripting è quella senza «mGBA» davanti al titolo, che cambia con la lingua di Windows.
    try { (Get-ProcessWindows | Where-Object { $_.Current.Name -notlike 'mGBA*' } | Select-Object -First 1).GetCurrentPattern([Windows.Automation.WindowPattern]::Pattern).Close() } catch {}
}

# Un tracker già aperto resta com'era quando è partito (prima della v1.64 non si chiudeva con mGBA). In fondo alla sua riga di comando c'è l'impronta dei suoi file:
# se non è quella di questa cartella, è di un'altra versione.
$sha = [Security.Cryptography.SHA256]::Create()
$hashes = Get-ChildItem -LiteralPath $PSScriptRoot -File | Where-Object { $_.Extension -eq '.ps1' -or $_.Name -like 'Tracker*.json' } | ForEach-Object { $sha.ComputeHash([IO.File]::ReadAllBytes($_.FullName)) }
$stamp = [BitConverter]::ToString($sha.ComputeHash([byte[]]$hashes), 0, 8) -replace '-'
# I tracker aperti, anche a mano dal file .ps1.
function Get-Tracker { Get-CimInstance Win32_Process -Filter "Name = 'powershell.exe'" | Where-Object { $_.CommandLine -match '(-File|&)["'' ]+[^"]*LiveOverlay\.ps1' } }
# Chiude i tracker di un'altra versione come con la X; chi non risponde viene fermato.
function Close-OldTracker {
    foreach ($old in @(Get-Tracker | Where-Object { $_.CommandLine -notlike "*$stamp*" })) {
        $process = Get-Process -Id $old.ProcessId -ErrorAction SilentlyContinue
        if ($process -and -not ($process.CloseMainWindow() -and $process.WaitForExit(5000))) { $process.Kill(); [void]$process.WaitForExit(5000) }
    }
}

# Senza -ScriptPath l'emulatore era già aperto, col suo bridge: il tracker aperto va d'accordo con quello e non si tocca.
if ($ScriptPath) { try { Close-OldTracker } catch {} }   # se non si riesce, il bridge si carica lo stesso
$failure = $null
if (-not $NoBridge) {
    try { Import-Bridge } catch { if ((Get-Process -Id $ProcessId -ErrorAction SilentlyContinue) -ne $null) { $failure = $_.Exception.Message } }
}
$arguments = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ('"' + (Join-Path $PSScriptRoot 'LiveOverlay.ps1') + '"'), $stamp)
if (-not $NoBridge) { $arguments += 'mGBA' }   # se intanto è stato chiuso, il tracker non si apre
$env:KAIZO_MGBA = $ProcessId   # con più mGBA aperti il tracker va in questo, anche quando poi si riapre da solo (cambio di lingua)
if (-not (Get-Tracker)) { Start-Process -FilePath powershell.exe -ArgumentList $arguments -WindowStyle Hidden }
if ($failure) {
    [Windows.MessageBox]::Show((L "Il bridge non si è caricato da solo ($failure).`n`nIn mGBA scegli Tools › Scripting... › File › Load script... e apri mGBA-KaizoBridge.lua dalla cartella del Run Desk." "The bridge did not load by itself ($failure).`n`nIn mGBA choose Tools › Scripting... › File › Load script... and open mGBA-KaizoBridge.lua from the Run Desk folder."), 'Run Desk') | Out-Null
}
