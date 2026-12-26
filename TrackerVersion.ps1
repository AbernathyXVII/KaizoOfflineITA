# Versione del pacchetto, in basso a sinistra nel launcher e nel tracker, e avviso quando su GitHub ne è uscita una nuova.
# Da cambiare a ogni Release: se non è il numero del tag, release-zip.yml non allega lo ZIP. I numeri sono due: a ogni aggiunta sale il secondo.
$global:TrackerVersion = '1.83'
$global:TrackerReleases = 'https://github.com/AbernathyXVII/KaizoOfflineITA/releases/latest'

# La beta è a parte e ha un numero suo, che sale a ogni beta (tag beta-N): è questo che si vede. Quello qui sopra arriva da main e dice quale versione
# ufficiale c'è dentro. Qui non c'è l'avviso di una versione nuova, perché «latest» su GitHub è sempre un'ufficiale.
$global:TrackerBeta = '11'

function Show-TrackerVersion([System.Windows.Controls.TextBlock]$Label) { $Label.Text = "Beta $global:TrackerBeta" }
