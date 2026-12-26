# Versione del pacchetto, in basso a sinistra nel launcher e nel tracker, e avviso quando su GitHub ne è uscita una nuova.
# Da cambiare a ogni Release: se non è il numero del tag, release-zip.yml non allega lo ZIP. I numeri sono due: a ogni aggiunta sale il secondo.
$global:TrackerVersion = '1.84'
$global:TrackerReleases = 'https://github.com/AbernathyXVII/KaizoOfflineITA/releases/latest'

# La beta è a parte e ha un numero suo, che sale a ogni beta (tag beta-N): è questo che si vede. Quello qui sopra arriva da main e dice quale versione
# ufficiale c'è dentro. L'avviso è solo per le beta: «latest» su GitHub è sempre un'ufficiale, quindi si chiedono i loro tag.
$global:TrackerBeta = '12'
$global:TrackerBetas = 'https://api.github.com/repos/AbernathyXVII/KaizoOfflineITA/git/matching-refs/tags/beta-'

# Il launcher passa anche la sua finestra: lì la versione nuova si propone subito, con una domanda.
function Show-TrackerVersion([System.Windows.Controls.TextBlock]$Label, $Window) {
    $Label.Text = "Beta $global:TrackerBeta"
    # La beta nuova è quella col numero più alto. HttpClient lavora in sottofondo, quindi la finestra non aspetta la rete; se internet
    # manca, non cambia niente.
    Add-Type -AssemblyName System.Net.Http
    $client = [Net.Http.HttpClient]::new(); $client.DefaultRequestHeaders.UserAgent.ParseAdd('launcher')   # senza un nome GitHub non risponde
    $request = $client.GetStringAsync($global:TrackerBetas)
    $timer = [System.Windows.Threading.DispatcherTimer]::new()
    $timer.Interval = [TimeSpan]::FromMilliseconds(250)
    $timer.Add_Tick({
        # La domanda aspetta che il launcher sia in primo piano, per non finire sopra un'altra sua finestra o sopra il gioco.
        if (-not $request.IsCompleted -or ($Window -and -not $Window.IsActive)) { return }
        $timer.Stop()
        $tags = if ($request.Status -eq 'RanToCompletion') { $request.Result }
        $client.Dispose()
        $latest = [regex]::Matches("$tags", '"refs/tags/beta-(\d+)"') | ForEach-Object { [int]$_.Groups[1].Value } | Sort-Object | Select-Object -Last 1
        if ($latest -le [int]$global:TrackerBeta) { return }
        $link = [System.Windows.Documents.Hyperlink]::new([System.Windows.Documents.Run]::new((L "Scarica la Beta $latest" "Download Beta $latest")))
        $link.Foreground = '#FFCF4A'
        $link.ToolTip = L "È uscita una beta nuova. Il browser scarica lo ZIP: estrailo, chiudi mGBA e apri Avvia-Run-Desk.cmd dalla cartella nuova" 'A new beta is out. The browser downloads the ZIP: extract it, close mGBA and open Avvia-Run-Desk.cmd from the new folder'
        $link.Add_Click({ Start-Process "https://github.com/AbernathyXVII/KaizoOfflineITA/releases/download/beta-$latest/KaizoBeta.zip" }.GetNewClosure())
        $Label.Inlines.Add(' · '); $Label.Inlines.Add($link)
        $question = L "È uscita una beta nuova, la Beta $latest (questa è la Beta $global:TrackerBeta). Vuoi scaricarla?`n`nIl browser scarica lo ZIP: estrailo, chiudi mGBA e apri Avvia-Run-Desk.cmd dalla cartella nuova. Run e dati li ritrovi anche lì.`n`nCon No vai avanti con la beta che hai." "A new beta is out, Beta $latest (this is Beta $global:TrackerBeta). Do you want to download it?`n`nYour browser downloads the ZIP: extract it, close mGBA and open Avvia-Run-Desk.cmd from the new folder. Your run and data will be there too.`n`nNo keeps using the beta you have."
        if ($Window -and [System.Windows.MessageBox]::Show($Window, $question, 'Run Desk', 'YesNo', 'Question') -eq 'Yes') { $link.DoClick() }
    }.GetNewClosure())
    $timer.Start()
}
