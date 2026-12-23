# Aggancia la finestra del tracker a quella di mGBA: la segue quando si sposta; se una delle due
# si riduce a icona o torna, l'altra fa lo stesso; le due finestre vengono portate in primo piano insieme.
# Quando mGBA si chiude, si chiude anche il tracker: agganciato o no.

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
    // Async: se mGBA è bloccata, il tracker non resta in attesa.
    [DllImport("user32.dll")] public static extern bool ShowWindowAsync(IntPtr h, int cmd);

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

    // Ignora finestre nascoste o ridotte a icona: non coprono il tracker.
    public static bool IsImmediatelyBelow(IntPtr h, IntPtr after) {
        for (IntPtr next = GetWindow(after, 2); next != IntPtr.Zero; next = GetWindow(next, 2)) {
            if (!IsWindowVisible(next) || IsIconic(next)) continue;
            return next == h;
        }
        return false;
    }
}
'@

# Ridotte a icona o no: la finestra che è cambiata dall'ultima volta trascina l'altra.
# $State.MgbaMin e $State.MeMin sono gli stati visti l'ultima volta; $null = mGBA appena trovata, e allora comanda mGBA.
# Restituisce cosa fare: MinimizeMe, RestoreMe, MinimizeMgba, RestoreMgba oppure ''.
function Get-MgbaDockStep {
    param([hashtable]$State, [bool]$MgbaMin, [bool]$MeMin)
    # mGBA è un altro processo e cambia stato un attimo dopo il comando: si aspetta che lo faccia, al massimo un secondo.
    if ($null -ne $State.Expect) {
        $State.Wait -= 1
        if ($MgbaMin -ne $State.Expect -and $State.Wait -gt 0) { return '' }
        $State.Expect = $null; $State.MgbaMin = $MgbaMin
    }
    if ($MgbaMin -ne $State.MgbaMin) {
        $State.MgbaMin = $MgbaMin; $State.MeMin = $MgbaMin
        if ($MeMin -eq $MgbaMin) { return '' }
        if ($MgbaMin) { return 'MinimizeMe' } else { return 'RestoreMe' }
    }
    if ($MeMin -ne $State.MeMin) {
        $State.MeMin = $MeMin
        if ($MeMin -eq $MgbaMin) { return '' }
        $State.Expect = $MeMin; $State.Wait = 20
        if ($MeMin) { return 'MinimizeMgba' } else { return 'RestoreMgba' }
    }
    return ''
}

function Start-MgbaDock {
    param([System.Windows.Window]$Window, [System.Windows.Controls.CheckBox]$Toggle, [IntPtr]$Mgba = [IntPtr]::Zero)
    $state = @{ Me = [IntPtr]::Zero; Mgba = $Mgba; Search = 0; LastFg = [IntPtr]::Zero; LastRaise = [DateTime]::MinValue; MgbaMin = $null; MeMin = $null; Expect = $null; Wait = 0 }
    # Dentro una GetNewClosure le funzioni dello script non si vedono: si passa la funzione come variabile.
    $step = ${function:Get-MgbaDockStep}
    $dockTimer = New-Object Windows.Threading.DispatcherTimer
    $dockTimer.Interval = [TimeSpan]::FromMilliseconds(50)
    $dockTimer.Add_Tick({
        if (-not [MgbaDockNative]::IsWindow($state.Mgba)) {
            $closed = $state.Mgba -ne [IntPtr]::Zero
            # Cercare i processi costa: finché mGBA non c'è, una volta al secondo basta.
            if (-not $closed -and ($state.Search++ % 20) -ne 0) { return }
            $state.Mgba = [MgbaDockNative]::Find(); $state.MgbaMin = $null; $state.Expect = $null; $state.LastFg = [IntPtr]::Zero
            if ($state.Mgba -eq [IntPtr]::Zero) { if ($closed) { $Window.Close() }; return }
        }
        if (-not $Toggle.IsChecked) { $state.MgbaMin = $null; $state.Expect = $null; $state.LastFg = [IntPtr]::Zero; return }
        if ($state.Me -eq [IntPtr]::Zero) { $state.Me = (New-Object System.Windows.Interop.WindowInteropHelper($Window)).Handle; if ($state.Me -eq [IntPtr]::Zero) { return } }
        switch (& $step $state ([MgbaDockNative]::IsIconic($state.Mgba)) ($Window.WindowState -eq 'Minimized')) {
            'MinimizeMe' { $Window.WindowState = 'Minimized' }
            # Ripristina prima la finestra, poi portala vicina a mGBA nello z-order.
            'RestoreMe' { $Window.WindowState = 'Normal'; [MgbaDockNative]::Raise($state.Me, $state.Mgba) }
            'MinimizeMgba' { [void][MgbaDockNative]::ShowWindowAsync($state.Mgba, 6) }   # SW_MINIMIZE
            'RestoreMgba' { [void][MgbaDockNative]::ShowWindowAsync($state.Mgba, 9) }    # SW_RESTORE
        }
        if ($Window.WindowState -ne 'Normal' -or [MgbaDockNative]::IsIconic($state.Mgba)) { $state.LastFg = [IntPtr]::Zero; return }
        [MgbaDockNative]::Dock($state.Me, $state.Mgba)
        $fg = [MgbaDockNative]::GetForegroundWindow()
        if ($fg -ne $state.LastFg) {
            if ($fg -eq $state.Mgba) { [MgbaDockNative]::Raise($state.Me, $state.Mgba); $state.LastRaise = [DateTime]::UtcNow }
            elseif ($fg -eq $state.Me) { [MgbaDockNative]::Raise($state.Mgba, $state.Me) }
            $state.LastFg = $fg
        }
        # Se Alt+Tab è troppo rapido per essere visto dal timer, o un'altra
        # finestra si è inserita fra le due, ricomponi la coppia senza toccare
        # il focus. Limita la frequenza per evitare conflitti con altre app.
        if ($fg -eq $state.Mgba -and ([DateTime]::UtcNow - $state.LastRaise).TotalMilliseconds -ge 1000 -and -not [MgbaDockNative]::IsImmediatelyBelow($state.Me, $state.Mgba)) {
            [MgbaDockNative]::Raise($state.Me, $state.Mgba)
            $state.LastRaise = [DateTime]::UtcNow
        }
    }.GetNewClosure())
    $dockTimer.Start()
    $Window.Add_Closed({ $dockTimer.Stop() }.GetNewClosure())
}
