# Versione del pacchetto, in basso a sinistra nel launcher e nel tracker, e avviso quando su GitHub ne è uscita una nuova.
# Da cambiare a ogni Release: se non è il numero del tag, release-zip.yml non allega lo ZIP.
$global:TrackerVersion = '1.68-beta.10'
$global:TrackerReleases = 'https://github.com/AbernathyXVII/KaizoOfflineITA/releases/latest'

function Show-TrackerVersion([System.Windows.Controls.TextBlock]$Label) {
    $Label.Text = "v$global:TrackerVersion"
    # La pagina «latest» rimanda all'ultima Release: il numero è in quell'indirizzo. HttpClient lavora in sottofondo, quindi la finestra
    # non aspetta la rete; se internet manca, non cambia niente.
    Add-Type -AssemblyName System.Net.Http
    $handler = [Net.Http.HttpClientHandler]::new(); $handler.AllowAutoRedirect = $false
    $client = [Net.Http.HttpClient]::new($handler)
    $request = $client.GetAsync($global:TrackerReleases)
    $timer = [System.Windows.Threading.DispatcherTimer]::new()
    $timer.Interval = [TimeSpan]::FromMilliseconds(250)
    $timer.Add_Tick({
        if (-not $request.IsCompleted) { return }
        $timer.Stop()
        $address = if ($request.Status -eq 'RanToCompletion') { [string]$request.Result.Headers.Location }
        $client.Dispose()
        if ($address -notmatch '/tag/v([\d.]+)$') { return }
        $latest = $Matches[1]; $new = $latest -as [version]
        $number, $beta = $global:TrackerVersion -split '-'   # la 1.68-beta.1 viene prima della 1.68; GitHub non mette mai le beta in «latest»
        if ($new -lt [version]$number -or ($new -eq [version]$number -and -not $beta)) { return }
        $link = [System.Windows.Documents.Hyperlink]::new([System.Windows.Documents.Run]::new((L "Scarica la v$latest" "Download v$latest")))
        $link.Foreground = '#FFCF4A'
        $link.ToolTip = L "È uscita una versione nuova. Il browser scarica lo ZIP: estrailo, chiudi mGBA e apri Avvia-Run-Desk.cmd dalla cartella nuova" 'A new version is out. The browser downloads the ZIP: extract it, close mGBA and open Avvia-Run-Desk.cmd from the new folder'
        $link.Add_Click({ Start-Process "$global:TrackerReleases/download/KaizoOfflineITA.zip" })
        $Label.Inlines.Add(' · '); $Label.Inlines.Add($link)
    }.GetNewClosure())
    $timer.Start()
}
