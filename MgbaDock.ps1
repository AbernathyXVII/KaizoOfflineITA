# Aggancia la finestra del tracker a quella di mGBA: la segue quando si sposta, si riduce a icona
# e torna con lei, e le due finestre vengono portate in primo piano insieme.

Add-Type -TypeDefinition @'
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Text;

public static class MgbaDockNative {
    [StructLayout(LayoutKind.Sequential)] public struct RECT { public int Left, Top, Right, Bottom; }
    [StructLayout(LayoutKind.Sequential)] struct MONITORINFO { public int cbSize; public RECT rcMonitor, rcWork; public uint dwFlags; }
    delegate bool EnumProc(IntPtr h, IntPtr l);
    [DllImport("user32.dll")] static extern bool EnumWindows(EnumProc f, IntPtr l);
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll")] static extern IntPtr GetWindow(IntPtr h, uint cmd);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] static extern int GetWindowText(IntPtr h, StringBuilder s, int n);
    [DllImport("user32.dll")] static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("dwmapi.dll")] static extern int DwmGetWindowAttribute(IntPtr h, int a, out RECT r, int size);
    [DllImport("user32.dll")] static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint flags);
    [DllImport("user32.dll")] static extern IntPtr MonitorFromWindow(IntPtr h, uint flags);
    [DllImport("user32.dll")] static extern bool GetMonitorInfo(IntPtr m, ref MONITORINFO mi);
    [DllImport("user32.dll")] public static extern bool IsWindow(IntPtr h);
    [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr h);
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();

    const uint NOSIZE = 0x1, NOMOVE = 0x2, NOZORDER = 0x4, NOACTIVATE = 0x10;

    // La finestra di gioco di mGBA: visibile, senza proprietario, "mGBA" nel titolo, non quella dello scripting.
    public static IntPtr Find() {
        var pids = new HashSet<uint>();
        foreach (var p in Process.GetProcessesByName("mGBA")) pids.Add((uint)p.Id);
        IntPtr best = IntPtr.Zero; long bestArea = -1;
        if (pids.Count == 0) return best;
        EnumWindows((h, l) => {
            uint pid; GetWindowThreadProcessId(h, out pid);
            if (!pids.Contains(pid) || !IsWindowVisible(h) || GetWindow(h, 4) != IntPtr.Zero) return true;
            var sb = new StringBuilder(256); GetWindowText(h, sb, 256); string t = sb.ToString();
            if (t.IndexOf("mGBA", StringComparison.OrdinalIgnoreCase) < 0 || t.IndexOf("Script", StringComparison.OrdinalIgnoreCase) >= 0) return true;
            RECT r; GetWindowRect(h, out r); long a = (long)(r.Right - r.Left) * (r.Bottom - r.Top);
            if (a > bestArea) { bestArea = a; best = h; }
            return true;
        }, IntPtr.Zero);
        return best;
    }

    // Il bordo visibile: su Windows 10/11 GetWindowRect include alcuni pixel di bordo trasparente.
    static RECT Frame(IntPtr h) {
        RECT r;
        if (DwmGetWindowAttribute(h, 9, out r, Marshal.SizeOf(typeof(RECT))) != 0) GetWindowRect(h, out r);
        return r;
    }

    // Mette "me" a destra di "target" (a sinistra se a destra non c'è posto), allineata in alto.
    public static void Dock(IntPtr me, IntPtr target) {
        RECT t = Frame(target), mf = Frame(me), mw; GetWindowRect(me, out mw);
        int w = mf.Right - mf.Left;
        var mi = new MONITORINFO(); mi.cbSize = Marshal.SizeOf(typeof(MONITORINFO));
        GetMonitorInfo(MonitorFromWindow(target, 2), ref mi);
        int x = t.Right;
        if (x + w > mi.rcWork.Right && t.Left - w >= mi.rcWork.Left) x = t.Left - w;
        int wx = x - (mf.Left - mw.Left), wy = t.Top - (mf.Top - mw.Top);
        if (wx != mw.Left || wy != mw.Top) SetWindowPos(me, IntPtr.Zero, wx, wy, 0, 0, NOSIZE | NOZORDER | NOACTIVATE);
    }

    // Porta "h" in primo piano subito sotto "after" (IntPtr.Zero = in cima) senza togliere il fuoco.
    public static void Raise(IntPtr h, IntPtr after) { SetWindowPos(h, after, 0, 0, 0, 0, NOSIZE | NOMOVE | NOACTIVATE); }
}
'@

function Start-MgbaDock {
    param([System.Windows.Window]$Window, [System.Windows.Controls.CheckBox]$Toggle)
    $state = @{ Me = [IntPtr]::Zero; Mgba = [IntPtr]::Zero; Search = 0; LastFg = [IntPtr]::Zero; HiddenByDock = $false }
    $dockTimer = New-Object Windows.Threading.DispatcherTimer
    $dockTimer.Interval = [TimeSpan]::FromMilliseconds(50)
    $dockTimer.Add_Tick({
        if (-not $Toggle.IsChecked) { return }
        if ($state.Me -eq [IntPtr]::Zero) { $state.Me = (New-Object System.Windows.Interop.WindowInteropHelper($Window)).Handle; if ($state.Me -eq [IntPtr]::Zero) { return } }
        if (-not [MgbaDockNative]::IsWindow($state.Mgba)) {
            $state.Mgba = [IntPtr]::Zero
            # Cercare i processi costa: una volta al secondo basta.
            if (($state.Search++ % 20) -ne 0) { return }
            $state.Mgba = [MgbaDockNative]::Find()
            if ($state.Mgba -eq [IntPtr]::Zero) { return }
        }
        if ([MgbaDockNative]::IsIconic($state.Mgba)) {
            if ($Window.WindowState -ne 'Minimized') { $Window.WindowState = 'Minimized'; $state.HiddenByDock = $true }
            return
        }
        if ($state.HiddenByDock) { $Window.WindowState = 'Normal'; $state.HiddenByDock = $false }
        if ($Window.WindowState -ne 'Normal') { return }
        [MgbaDockNative]::Dock($state.Me, $state.Mgba)
        $fg = [MgbaDockNative]::GetForegroundWindow()
        if ($fg -ne $state.LastFg) {
            if ($fg -eq $state.Mgba) { [MgbaDockNative]::Raise($state.Me, [IntPtr]::Zero) }
            elseif ($fg -eq $state.Me) { [MgbaDockNative]::Raise($state.Mgba, $state.Me) }
            $state.LastFg = $fg
        }
    }.GetNewClosure())
    $dockTimer.Start()
    $Window.Add_Closed({ $dockTimer.Stop() }.GetNewClosure())
}
