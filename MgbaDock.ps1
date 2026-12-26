# Aggancia la finestra del tracker a quella di mGBA: la segue quando si sposta; se una delle due
# si riduce a icona o torna, l'altra fa lo stesso; le due finestre vengono portate in primo piano insieme.
# Quando mGBA si chiude, si chiude anche il tracker: agganciato o no.
# In fondo c'è la finestra unica: il tracker sta dentro la finestra di mGBA, a destra del gioco.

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
    // Quello del processo "first", se c'è; se no il più grande.
    public static IntPtr Find(int first = 0) {
        var pids = new HashSet<uint>();
        foreach (var p in Process.GetProcessesByName("mGBA")) pids.Add((uint)p.Id);
        IntPtr best = IntPtr.Zero; long bestArea = -1;
        if (pids.Count == 0) return best;
        EnumWindows((h, l) => {
            uint pid; GetWindowThreadProcessId(h, out pid);
            if (!pids.Contains(pid) || !IsWindowVisible(h) || GetWindow(h, 4) != IntPtr.Zero) return true;
            var sb = new StringBuilder(256); GetWindowText(h, sb, 256); string t = sb.ToString();
            if (t.IndexOf("mGBA", StringComparison.OrdinalIgnoreCase) < 0 || t.IndexOf("Script", StringComparison.OrdinalIgnoreCase) >= 0) return true;
            RECT r; GetWindowRect(h, out r); long a = pid == first ? long.MaxValue : (long)(r.Right - r.Left) * (r.Bottom - r.Top);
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

    // Finestra unica. mGBA resta la finestra vera e il tracker ne diventa un riquadro, non il contrario:
    // se il tracker va in errore il gioco continua, e menu, scorciatoie, schermo intero e chiusura restano quelli di mGBA.
    delegate void EventProc(IntPtr hook, uint ev, IntPtr h, int obj, int child, uint thread, uint time);
    [DllImport("user32.dll")] static extern IntPtr SetWinEventHook(uint min, uint max, IntPtr module, EventProc f, uint pid, uint thread, uint flags);
    [DllImport("user32.dll")] static extern IntPtr GetParent(IntPtr h);
    [DllImport("user32.dll")] static extern int GetClassLong(IntPtr h, int i);
    [DllImport("user32.dll")] static extern bool PostMessage(IntPtr h, uint m, IntPtr w, IntPtr l);
    [DllImport("user32.dll")] static extern int GetWindowLong(IntPtr h, int i);
    [DllImport("user32.dll")] static extern int SetWindowLong(IntPtr h, int i, int v);
    [DllImport("user32.dll")] static extern IntPtr SetParent(IntPtr h, IntPtr parent);
    [DllImport("user32.dll")] static extern bool GetClientRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] static extern int MapWindowPoints(IntPtr from, IntPtr to, ref RECT r, int n);
    [DllImport("user32.dll")] static extern bool IsZoomed(IntPtr h);
    [DllImport("user32.dll")] static extern uint GetDpiForWindow(IntPtr h);
    [DllImport("user32.dll")] static extern short GetAsyncKeyState(int key);
    [DllImport("user32.dll")] static extern IntPtr GetFocus();
    [DllImport("user32.dll")] static extern IntPtr SetFocus(IntPtr h);
    [DllImport("user32.dll")] public static extern IntPtr SetThreadDpiAwarenessContext(IntPtr context);

    // Il tracker com'è nella sua finestra, senza bordi, e l'altezza sotto cui si taglierebbe.
    const int SIDE = 1084, TALL = 811, LOW = 701;
    static IntPtr me, game;
    static int top, side;   // altezza dei menu di mGBA, larghezza del tracker
    static double scale = 1;
    static EventProc onEvent;   // Windows la chiama da fuori: senza questo riferimento verrebbe eliminata.
    // L'ultima misura della finestra intera e quella dell'immagine del gioco, in pixel.
    public static int Width, Height, GameWidth, GameHeight;

    public static int ProcessOf(IntPtr h) { uint pid; GetWindowThreadProcessId(h, out pid); return (int)pid; }

    // Il riquadro che mGBA mostra sotto i suoi menu: il gioco o, aperti con F10, gli slot dei salvataggi.
    // Per avere un riquadro gli slot (e il gioco col driver «Software (Qt)») vogliono che mGBA parta con QT_USE_NATIVE_WINDOWS: lo fa il launcher.
    public static IntPtr FindPane(IntPtr mgba) {
        for (IntPtr h = GetWindow(mgba, 5); h != IntPtr.Zero; h = GetWindow(h, 2)) {
            RECT r; GetWindowRect(h, out r);
            if (IsWindowVisible(h) && ProcessOf(h) == ProcessOf(mgba) && r.Bottom - r.Top > GetDpiForWindow(mgba) / 2) return h;   // anche i menu hanno il loro, ma alto una riga
        }
        return IntPtr.Zero;
    }

    static RECT Inside(IntPtr h) { RECT r; GetWindowRect(h, out r); MapWindowPoints(IntPtr.Zero, game, ref r, 2); return r; }
    static bool Place(IntPtr h, int x, int y, int w, int t) {
        RECT r = Inside(h);
        if (r.Left == x && r.Top == y && r.Right == x + w && r.Bottom == y + t) return false;
        // 0x400: senza il preavviso di Windows WPF non si ferma ad aspettare il disegno in corso (anche 150 ms per ogni spostamento).
        return SetWindowPos(h, IntPtr.Zero, x, y, w, t, NOZORDER | NOACTIVATE | (h == me ? 0x400u : 0));
    }
    // Né ingrandita né a schermo intero (lì mGBA toglie la barra del titolo).
    static bool Normal() { return !IsZoomed(game) && (GetWindowLong(game, -16) & 0xC00000) != 0; }

    // Dà all'interno della finestra di mGBA questa misura, senza farla uscire dallo schermo.
    static void Resize(double w, double t) {
        RECT r, c; GetWindowRect(game, out r); GetClientRect(game, out c);
        var mi = new MONITORINFO(); mi.cbSize = Marshal.SizeOf(typeof(MONITORINFO)); GetMonitorInfo(MonitorFromWindow(game, 2), ref mi); RECT a = mi.rcWork;
        int cx = Math.Min((int)w + r.Right - r.Left - c.Right, a.Right - a.Left), cy = Math.Min((int)t + r.Bottom - r.Top - c.Bottom, a.Bottom - a.Top);
        SetWindowPos(game, IntPtr.Zero, Math.Max(a.Left, Math.Min(r.Left, a.Right - cx)), Math.Max(a.Top, Math.Min(r.Top, a.Bottom - cy)), cx, cy, NOZORDER | NOACTIVATE);
    }

    // Mette il tracker dentro la finestra di mGBA, che si allarga per fargli posto.
    public static bool Join(IntPtr tracker, IntPtr mgba) {
        int style = GetWindowLong(tracker, -16);
        SetWindowLong(tracker, -16, style & 0x7F30FFFF | 0x40000000);   // da finestra a sé (bordi e titolo) a riquadro
        if (SetParent(tracker, mgba) == IntPtr.Zero) { SetWindowLong(tracker, -16, style); return false; }
        SetWindowPos(tracker, IntPtr.Zero, 0, 0, 0, 0, NOSIZE | NOMOVE | NOACTIVATE | 0x20);
        me = tracker; game = mgba;
        RECT d = Inside(FindPane(game)); top = d.Top;
        double dpi = GetDpiForWindow(game) / 96.0;
        // Il posto si misura dal riquadro del gioco: se un tracker di prima l'ha già lasciato, la finestra non si allarga due volte.
        if (Normal()) Resize(d.Right + SIDE * dpi, top + Math.Max(d.Bottom - top, TALL * dpi));
        uint pid, thread = GetWindowThreadProcessId(game, out pid);
        onEvent = (hook, ev, h, obj, child, t, time) => { if (ev == 8) { if (HasKeys()) GiveKeys(); } else if (h == game || GetParent(h) == game) Arrange(); };
        SetWinEventHook(0x8002, 0x800B, IntPtr.Zero, onEvent, pid, thread, 0);   // mGBA ha mostrato, spostato o ridimensionato qualcosa
        SetWinEventHook(8, 8, IntPtr.Zero, onEvent, pid, thread, 0);             // clic sul gioco o sui suoi menu
        return true;
    }

    // Il gioco a sinistra e il tracker a destra. Se lo spazio è poco il tracker si rimpicciolisce, così al gioco resta il 30% e non si taglia niente.
    // Restituisce quanti pixel è grande un'unità del tracker.
    public static double Arrange() {
        if (!IsWindow(me) || !IsWindowVisible(game) || IsIconic(game)) return scale;
        IntPtr pane = FindPane(game);
        if (pane != IntPtr.Zero) top = Inside(pane).Top;
        RECT c; GetClientRect(game, out c);
        double dpi = GetDpiForWindow(game) / 96.0, times = (c.Right - side) / dpi / 240;
        int tall = c.Bottom - top;
        // «Frame size» di mGBA dà al gioco la misura giusta, ma fa la finestra alta solo quanto lui: il tracker riprende il suo posto intero.
        if (Normal() && Math.Abs(times - Math.Round(times)) < 0.01 && Math.Abs(tall / dpi / 160 - times) < 0.01 && (side < (int)(SIDE * dpi) || tall < (int)(TALL * dpi)) && GetAsyncKeyState(1) >= 0) {
            Resize(c.Right - side + SIDE * dpi, top + Math.Max(tall, TALL * dpi)); GetClientRect(game, out c); tall = c.Bottom - top;
        }
        scale = Math.Max(0.1, Math.Min(dpi, Math.Min(0.7 * c.Right / SIDE, (double)tall / LOW)));
        side = (int)(SIDE * scale); int left = c.Right - side;
        // Se gli slot erano già disegnati, mGBA ne rifà tutto lo sfondo solo se crede di aver perso e ripreso i tasti. Il gioco (0x20 = CS_OWNDC) si ridisegna da sé.
        if (pane != IntPtr.Zero && Place(pane, 0, top, left, tall) && (GetClassLong(pane, -26) & 0x20) == 0 && GetFocus() == game) {
            PostMessage(game, 8, IntPtr.Zero, IntPtr.Zero); PostMessage(game, 7, IntPtr.Zero, IntPtr.Zero);   // WM_KILLFOCUS, WM_SETFOCUS
        }
        Place(me, left, top, side, tall);
        if (Normal()) { Width = c.Right; Height = tall; GameWidth = Math.Min(left, tall * 3 / 2); GameHeight = GameWidth * 2 / 3; }
        return scale;
    }

    // Il tracker se ne va: la finestra di mGBA torna grande quanto il gioco.
    public static void Shrink() {
        if (me == IntPtr.Zero) return;
        me = IntPtr.Zero;
        RECT c; GetClientRect(game, out c); Place(FindPane(game), 0, top, c.Right, c.Bottom - top);
        if (Normal()) Resize(GameWidth, top + GameHeight);
    }

    // Tracker e mGBA adesso hanno la tastiera in comune: di norma ce l'ha il gioco, il tracker solo mentre ci si scrive.
    public static bool HasKeys() { return GetFocus() == me; }
    public static void TakeKeys() { SetFocus(me); }
    public static void GiveKeys() { SetFocus(game); }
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

# Finestra unica, da chiamare prima di mostrare il tracker. Restituisce $false se non si può: allora si aggancia.
function Join-MgbaWindow {
    param([System.Windows.Window]$Window, [IntPtr]$Mgba)
    $start = $Window.WindowStartupLocation; $Window.WindowStartupLocation = 'Manual'   # se no WPF, mostrandolo, lo rimette in mezzo allo schermo
    $handle = (New-Object System.Windows.Interop.WindowInteropHelper($Window)).EnsureHandle()
    if (-not [MgbaDockNative]::Join($handle, $Mgba)) { $Window.WindowStartupLocation = $start; return $false }
    $Window.MinWidth = 0; $Window.MinHeight = 0   # qui lo spazio lo decide la finestra di mGBA
    $target = [System.Windows.Interop.HwndSource]::FromHwnd($handle).CompositionTarget
    $state = @{ Scale = 0.0; Closing = $false }
    $arrange = {
        $scale = [MgbaDockNative]::Arrange() / $target.TransformToDevice.M11
        if ($scale -ne $state.Scale) {
            $state.Scale = $scale; $size = [System.Windows.Media.ScaleTransform]::new($scale, $scale)
            $Window.Content.LayoutTransform = $size
            # Elenchi e riquadri prendono la scala da soli, i suggerimenti no.
            $tips = [System.Windows.Style]::new([System.Windows.Controls.ToolTip])
            $tips.Setters.Add([System.Windows.Setter]::new([System.Windows.FrameworkElement]::LayoutTransformProperty, $size))
            $Window.Resources[[System.Windows.Controls.ToolTip]] = $tips
        }
        # I tasti tornano al gioco, ma non mentre si scrive in una casella, con un elenco aperto o col pulsante del mouse ancora giù.
        $focus = [System.Windows.Input.Keyboard]::FocusedElement
        if ([MgbaDockNative]::HasKeys() -and $focus -isnot [System.Windows.Controls.Primitives.TextBoxBase] -and $focus -isnot [System.Windows.Controls.ComboBoxItem] -and -not $focus.IsDropDownOpen -and [System.Windows.Input.Mouse]::LeftButton -eq 'Released') { [MgbaDockNative]::GiveKeys() }
    }.GetNewClosure()
    & $arrange   # al suo posto e della misura giusta prima che si veda
    $joinTimer = New-Object Windows.Threading.DispatcherTimer
    $joinTimer.Interval = [TimeSpan]::FromMilliseconds(50)
    $joinTimer.Add_Tick($arrange)
    # Un pulsante del tracker non toglie i tasti al gioco nemmeno mentre lo si preme; caselle ed elenchi sì, perché ci si scrive.
    $Window.Add_PreviewGotKeyboardFocus({
        if ([MgbaDockNative]::HasKeys()) { return }
        if ($_.NewFocus -is [System.Windows.Controls.Primitives.ButtonBase]) { $_.Handled = $true } else { [MgbaDockNative]::TakeKeys() }
    })
    $Window.Add_Closing({ $state.Closing = $true }.GetNewClosure())
    $Window.Add_Closed({
        $joinTimer.Stop()
        # Chiudendosi, mGBA porta via anche la finestra del tracker: ShowDialog non se ne accorge e il processo resterebbe acceso.
        if (-not $state.Closing) { $Window.Dispatcher.InvokeShutdown() }
    }.GetNewClosure())
    $joinTimer.Start()
    return $true
}

# La configurazione di mGBA: accanto al programma se c'è portable.ini, altrimenti nella cartella dell'utente.
function Get-MgbaConfig([string]$Exe) {
    $folder = Split-Path -Parent $Exe
    if (-not [IO.File]::Exists((Join-Path $folder 'portable.ini'))) { $folder = Join-Path ([Environment]::GetFolderPath('ApplicationData')) 'mGBA' }
    return Join-Path $folder 'config.ini'
}

# Chiudendosi mGBA salva la misura della finestra col tracker dentro: qui torna quella del solo gioco, se no la prossima volta si aprirebbe larga anche con un altro gioco.
# $Wide e $Tall sono la finestra intera, $Width e $Height il gioco. Se nel file non c'è la finestra intera (proporzioni diverse) non si tocca niente.
function Restore-MgbaSize {
    param([string]$Path, [int]$Wide = [MgbaDockNative]::Width, [int]$Tall = [MgbaDockNative]::Height, [int]$Width = [MgbaDockNative]::GameWidth, [int]$Height = [MgbaDockNative]::GameHeight)
    $latin = [Text.Encoding]::GetEncoding(28591)   # un carattere per byte: il resto del file resta identico
    $text = [IO.File]::ReadAllText($Path, $latin)
    $section = [regex]::Match($text, '(?ms)^\[ports\.qt\].*?(?=^\[|\z)')
    $w = [regex]::Match($section.Value, '(?m)^width=(\d+)'); $h = [regex]::Match($section.Value, '(?m)^height=(\d+)')
    if (-not $w.Success -or -not $h.Success) { return }
    $savedWide = [int]$w.Groups[1].Value; $savedTall = [int]$h.Groups[1].Value
    if ([Math]::Abs($savedWide * $Tall - $savedTall * $Wide) -gt $Wide + $Tall) { return }
    # Conta la proporzione: va bene qualunque sia la scala con cui mGBA le ha salvate.
    $new = $section.Value -replace '(?m)^width=\d+', "width=$([Math]::Round($Width * $savedWide / $Wide))" -replace '(?m)^height=\d+', "height=$([Math]::Round($Height * $savedTall / $Tall))"
    [IO.File]::WriteAllText($Path, $text.Remove($section.Index, $section.Length).Insert($section.Index, $new), $latin)
}
