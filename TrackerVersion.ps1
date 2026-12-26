# Versione del pacchetto, in basso a sinistra nel launcher e nel tracker, e avviso quando su GitHub ne è uscita una nuova.
# Da cambiare a ogni Release: se non è il numero del tag, release-zip.yml non allega lo ZIP. I numeri sono due: a ogni aggiunta sale il secondo.
$global:TrackerVersion = '1.84'
$global:TrackerReleases = 'https://github.com/AbernathyXVII/KaizoOfflineITA/releases/latest'

# Il launcher passa anche la sua finestra: lì la versione nuova si propone subito, con una domanda.
function Show-TrackerVersion([System.Windows.Controls.TextBlock]$Label, $Window) {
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
        # La domanda aspetta che il launcher sia in primo piano, per non finire sopra un'altra sua finestra o sopra il gioco.
        if (-not $request.IsCompleted -or ($Window -and -not $Window.IsActive)) { return }
        $timer.Stop()
        $address = if ($request.Status -eq 'RanToCompletion') { [string]$request.Result.Headers.Location }
        $client.Dispose()
        if ($address -notmatch '/tag/v([\d.]+)$') { return }
        $latest = $Matches[1]
        if (($latest -as [version]) -le [version]$global:TrackerVersion) { return }
        $link = [System.Windows.Documents.Hyperlink]::new([System.Windows.Documents.Run]::new((L "Scarica la v$latest" "Download v$latest")))
        $link.Foreground = '#FFCF4A'
        $link.ToolTip = L "È uscita una versione nuova. Il browser scarica lo ZIP: estrailo, chiudi mGBA e apri Avvia-Run-Desk.cmd dalla cartella nuova" 'A new version is out. The browser downloads the ZIP: extract it, close mGBA and open Avvia-Run-Desk.cmd from the new folder'
        $link.Add_Click({ Start-Process "$global:TrackerReleases/download/KaizoOfflineITA.zip" })
        $Label.Inlines.Add(' · '); $Label.Inlines.Add($link)
        $question = L "È uscita una versione nuova, la v$latest (questa è la v$global:TrackerVersion). Vuoi scaricarla?`n`nIl browser scarica lo ZIP: estrailo, chiudi mGBA e apri Avvia-Run-Desk.cmd dalla cartella nuova. Run e dati li ritrovi anche lì.`n`nCon No vai avanti con la versione che hai." "A new version is out, v$latest (this is v$global:TrackerVersion). Do you want to download it?`n`nYour browser downloads the ZIP: extract it, close mGBA and open Avvia-Run-Desk.cmd from the new folder. Your run and data will be there too.`n`nNo keeps using the version you have."
        if ($Window -and [System.Windows.MessageBox]::Show($Window, $question, 'Run Desk', 'YesNo', 'Question') -eq 'Yes') { $link.DoClick() }
    }.GetNewClosure())
    $timer.Start()
}
