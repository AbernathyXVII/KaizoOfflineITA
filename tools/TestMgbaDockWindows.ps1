param([switch]$RealMgba, [string]$MgbaPath=(Join-Path $PSScriptRoot '..\mgba\mGBA.exe'))
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Windows.Forms, System.Drawing
$ErrorActionPreference = 'Stop'
if (Get-Process -Name mGBA -ErrorAction SilentlyContinue) { throw 'Close existing mGBA instances before running this isolated test.' }
$dir = Join-Path $PSScriptRoot ('dock-window-test-' + [guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($dir)
$exe = Join-Path $dir 'mGBA.exe'
$source = @'
using System;
using System.Windows.Forms;
using System.Drawing;
class TestGame : Form {
    protected override bool ShowWithoutActivation { get { return true; } }
    public TestGame() { Text="mGBA - dock test"; StartPosition=FormStartPosition.Manual; Location=new Point(-16000,-16000); Size=new Size(300,200); ShowInTaskbar=true;
        // Come mGBA: la riga dei menu e due riquadri, il gioco e gli slot dei salvataggi.
        foreach (int tall in new[] { 20, 100, 100 }) Controls.Add(new Panel { Size=new Size(250,tall) }); }
    [STAThread] static void Main() { Application.Run(new TestGame()); }
}
'@
if ($RealMgba) {
    Copy-Item -LiteralPath $MgbaPath -Destination $exe
    [IO.File]::WriteAllText((Join-Path $dir 'portable.ini'),'')
} else {
    Add-Type -TypeDefinition $source -ReferencedAssemblies System.Windows.Forms,System.Drawing -OutputAssembly $exe -OutputType WindowsApplication
}
Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class DockTestNative {
    [DllImport("user32.dll")] public static extern bool ShowWindowAsync(IntPtr h, int cmd);
    [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll")] public static extern IntPtr GetWindow(IntPtr h, uint cmd);
    [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h,IntPtr after,int x,int y,int cx,int cy,uint flags);
    delegate bool EnumProc(IntPtr h, IntPtr l);
    [DllImport("user32.dll")] static extern bool EnumWindows(EnumProc f, IntPtr l);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    [DllImport("user32.dll")] static extern int GetWindowText(IntPtr h, System.Text.StringBuilder text, int length);
    public static IntPtr FindHidden(uint target) {
        IntPtr found=IntPtr.Zero;
        EnumWindows((h,l)=> { uint pid; GetWindowThreadProcessId(h,out pid); var s=new System.Text.StringBuilder(128); GetWindowText(h,s,128); if(pid==target && s.ToString().StartsWith("mGBA - ")) found=h; return true; },IntPtr.Zero);
        return found;
    }
    public static bool IsAbove(IntPtr first, IntPtr second) {
        bool seen=false, result=false;
        EnumWindows((h,l)=> { if(h==first) seen=true; if(h==second) { result=seen; return false; } return true; },IntPtr.Zero);
        return result;
    }
}
'@
. (Join-Path $PSScriptRoot '..\MgbaDock.ps1')
$games=@(); $window=$null; $cover=$null; $closed=$false
function Pump([int]$milliseconds) {
    $frame=New-Object Windows.Threading.DispatcherFrame
    $timer=New-Object Windows.Threading.DispatcherTimer
    $timer.Interval=[TimeSpan]::FromMilliseconds($milliseconds)
    $timer.Add_Tick({ $timer.Stop(); $frame.Continue=$false }.GetNewClosure())
    $timer.Start(); [Windows.Threading.Dispatcher]::PushFrame($frame)
}
function Until([scriptblock]$condition,[string]$message) {
    for ($i=0;$i -lt 60;$i++) { if (& $condition) { return }; Pump 100 }
    throw $message
}
function Open-Game {
    $opened=Start-Process -FilePath $exe -WorkingDirectory $dir -WindowStyle Hidden -PassThru
    $script:games+=$opened
    Until { $script:game=[DockTestNative]::FindHidden([uint32]$opened.Id); $script:game -ne [IntPtr]::Zero } 'Hidden test mGBA window not found.'
    [void][DockTestNative]::SetWindowPos($game,[IntPtr]::Zero,-16000,-16000,0,0,0x15)
    [void][DockTestNative]::ShowWindowAsync($game,4)
    return $opened
}
function Close-Game($process) {
    $process.Refresh(); [void]$process.CloseMainWindow()
    if (-not $process.WaitForExit(5000)) { throw 'Test mGBA did not close.' }
    Pump 500
}
try {
    $proc=Open-Game
    try { Until { [MgbaDockNative]::Find() -ne [IntPtr]::Zero } 'Test mGBA window not found.' }
    catch { throw "Test window not found (visible=$([DockTestNative]::IsWindowVisible($game)), owner=$([DockTestNative]::GetWindow($game,4)), process=$($proc.HasExited))." }
    # Finestra unica: a sinistra del tracker va il riquadro che mGBA mostra in quel momento, mai la riga dei menu.
    if (-not $RealMgba) {
        $menu=[DockTestNative]::GetWindow($game,5); $playing=[DockTestNative]::GetWindow($menu,2); $slots=[DockTestNative]::GetWindow($playing,2)
        if ([MgbaDockNative]::FindPane($game) -ne $playing) { throw 'The pane of the game was not found below the menu bar.' }
        [void][DockTestNative]::ShowWindowAsync($playing,0)
        Until { [MgbaDockNative]::FindPane($game) -eq $slots } 'The pane of the save slots was not found once the game was hidden.'
    }
    $window=New-Object Windows.Window
    $window.Title='Dock test'; $window.Width=250; $window.Height=200; $window.Left=-15500; $window.Top=-16000
    $window.ShowActivated=$false; $window.ShowInTaskbar=$true
    $toggle=New-Object Windows.Controls.CheckBox; $toggle.IsChecked=$true
    $window.Add_Closed({ $script:closed=$true })
    $window.Show(); Start-MgbaDock $window $toggle
    Pump 500
    [void][DockTestNative]::ShowWindowAsync($game,6)
    Until { $window.WindowState -eq 'Minimized' -and [MgbaDockNative]::IsIconic($game) } 'Minimizing mGBA did not minimize tracker.'
    $cover=New-Object Windows.Window
    $cover.Title='Dock test cover'; $cover.Width=400; $cover.Height=250; $cover.Left=-15000; $cover.Top=-16000
    $cover.ShowActivated=$false; $cover.ShowInTaskbar=$true; $cover.Show()
    $coverHandle=(New-Object Windows.Interop.WindowInteropHelper($cover)).Handle
    [MgbaDockNative]::Raise($coverHandle,[IntPtr]::Zero)
    # Model the taskbar putting the selected game at the front, without
    # changing keyboard focus in the user's desktop session.
    [MgbaDockNative]::Raise($game,[IntPtr]::Zero)
    [void][DockTestNative]::ShowWindowAsync($game,9)
    Until { $window.WindowState -eq 'Normal' -and -not [MgbaDockNative]::IsIconic($game) } 'Restoring mGBA did not restore tracker.'
    $trackerHandle=(New-Object Windows.Interop.WindowInteropHelper($window)).Handle
    try { Until { [DockTestNative]::IsAbove($game,$coverHandle) -and [DockTestNative]::IsAbove($trackerHandle,$coverHandle) } 'Restoring mGBA did not bring both windows above the test cover.' }
    catch { throw "Not above cover: game=$([DockTestNative]::IsAbove($game,$coverHandle)) tracker=$([DockTestNative]::IsAbove($trackerHandle,$coverHandle)) foreground=$([MgbaDockNative]::GetForegroundWindow()) gameHandle=$game trackerHandle=$trackerHandle" }
    # Una finestra interposta simula la selezione di mGBA da Alt+Tab quando il
    # tracker è ancora dietro: riallinea lo z-order senza cambiare il focus.
    [MgbaDockNative]::Raise($coverHandle,$game)
    [MgbaDockNative]::Raise($trackerHandle,$coverHandle)
    if ([MgbaDockNative]::IsImmediatelyBelow($trackerHandle,$game)) { throw 'Cover should separate game and tracker.' }
    $previousForeground = [MgbaDockNative]::GetForegroundWindow()
    [MgbaDockNative]::Raise($trackerHandle,$game)
    if (-not [MgbaDockNative]::IsImmediatelyBelow($trackerHandle,$game)) { throw 'Tracker was not placed immediately behind mGBA.' }
    if ([MgbaDockNative]::GetForegroundWindow() -ne $previousForeground) { throw 'Reordering stole foreground focus.' }
    $window.WindowState='Minimized'
    Until { [MgbaDockNative]::IsIconic($game) } 'Minimizing tracker did not minimize mGBA.'
    $window.WindowState='Normal'
    Until { -not [MgbaDockNative]::IsIconic($game) } 'Restoring tracker did not restore mGBA.'
    # Con un altro mGBA ancora aperto il tracker resta; chiuso anche quello si chiude subito, pure senza aggancio.
    $first=$game; $other=Open-Game
    # Il tracker va dall'mGBA per cui è stato aperto, anche se ce n'è uno più grande.
    if ([MgbaDockNative]::Find($proc.Id) -ne $first -or [MgbaDockNative]::Find($other.Id) -ne $game) { throw 'The tracker did not take the mGBA it was opened for.' }
    Close-Game $proc
    if ($closed) { throw 'The tracker closed while another mGBA was open.' }
    $toggle.IsChecked=$false
    Close-Game $other
    if (-not $closed) { throw 'Closing the last mGBA did not close the tracker at once.' }
    # Aperto per un mGBA che è già stato chiuso, il tracker vero non si apre.
    $env:LOCALAPPDATA=$dir
    $late=Start-Process powershell.exe -ArgumentList '-NoProfile','-ExecutionPolicy','Bypass','-File',('"'+(Join-Path $PSScriptRoot '..\LiveOverlay.ps1')+'"'),'test','mGBA' -WindowStyle Hidden -PassThru
    if (-not $late.WaitForExit(15000)) { $late.Kill(); throw 'The tracker opened for an mGBA that was already closed.' }
    Write-Output "OK: isolated $(if ($RealMgba) {'real mGBA'} else {'mGBA-named WinForms'}) and WPF windows minimize and restore in both directions; both rise above a separate test window; the tracker closes with the last mGBA."
} finally {
    if ($cover) { $cover.Close() }
    if ($window) { $window.Close() }
    foreach ($left in $games) { if (-not $left.HasExited) { $left.Kill(); $left.WaitForExit() } }
    # Delete only the randomly named directory created by this invocation.
    $resolved=[IO.Path]::GetFullPath($dir).TrimEnd([IO.Path]::DirectorySeparatorChar)
    $parent=[IO.Path]::GetFullPath($PSScriptRoot).TrimEnd([IO.Path]::DirectorySeparatorChar)
    if ([IO.Path]::GetDirectoryName($resolved) -cne $parent -or [IO.Path]::GetFileName($resolved) -cnotmatch '^dock-window-test-[0-9a-f]{32}$') { throw 'Unexpected test directory.' }
    if ([IO.Directory]::Exists($resolved)) { [IO.Directory]::Delete($resolved,$true) }
}
