# Scheda BORSA UOVA: lettura di egg-bag.txt (tre scomparti), apertura da sola dagli addetti, Schiudi solo per l'addetto
# giusto, Elimina, richieste in egg-request.txt e righe delle uova nel diario della run.
$ErrorActionPreference = 'Stop'
$temp = Join-Path ([IO.Path]::GetTempPath()) ("kaizo-eggbag-" + [Guid]::NewGuid())
New-Item -ItemType Directory -Path $temp | Out-Null
$env:LOCALAPPDATA = $temp
try {
    $source = [IO.File]::ReadAllText((Join-Path $PSScriptRoot '..\LiveOverlay.ps1')).Replace('$PSScriptRoot', "'$(Join-Path $PSScriptRoot '..')'")
    $source = $source.Substring(0, $source.IndexOf('$timer = New-Object Windows.Threading.DispatcherTimer'))
    $copy = Join-Path $temp 'overlay.ps1'
    [IO.File]::WriteAllText($copy, $source, (New-Object Text.UTF8Encoding($true)))
    . $copy
    function Set-PokemonSprite { }   # niente download nella prova
    $global:eggAsked = @()
    function Confirm-TrackerEggAction($Owner, [string]$Question) { $global:eggAsked += $Question; return $true }   # chiamata da una closure: solo global la vede

    # Righe sbagliate, tipo 10 (senza uovo), fusioni impossibili e quantità zero vengono ignorate; l'ordine è quello della
    # borsa del bridge (normali, fusioni, poi speciali ed extra per numero). La riga della versione 1 si legge ancora.
    [IO.File]::WriteAllText($eggBagPath, "version=2`n22=1`n11=2`n10=5`n1=1`nx=3`n13=0`n4-13=1`n4-4=1`n4-10=1`n40=2`n43=1`n")
    $bag = Read-TrackerEggBag -Path $eggBagPath
    $read = ($bag | ForEach-Object { "$($_.Kind)=$($_.Count)" }) -join ' '
    if ($read -ne '1=1 11=2 4-13=1 22=1 40=2 43=1') { throw "Borsa letta male: $read" }
    if ((($bag | ForEach-Object { $_.Box }) -join ' ') -ne 'normal normal normal special extra special') { throw 'Scomparti sbagliati' }
    if ((Get-TrackerEggName '4-13') -ne 'Uovo Veleno Erba' -or (Get-TrackerEggName '19') -ne 'Uovo Folletto' -or (Get-TrackerEggName '39') -ne 'Uovo Draft') { throw 'Nomi delle uova sbagliati' }
    # Salvataggio interrotto: resta solo il .tmp.
    [IO.File]::Move($eggBagPath, "$eggBagPath.tmp")
    if ((Read-TrackerEggBag -Path $eggBagPath).Count -ne 6) { throw 'Il .tmp rimasto non viene letto' }
    [IO.File]::Move("$eggBagPath.tmp", $eggBagPath)

    function Write-Live($menu, $note = '', $kind = $null) {
        $kindLine = if ($null -ne $kind) { "eggmenukind=$kind`n" } else { '' }
        $text = "version=1`nbridge=mGBA`nframe=1`nstatus=active`ndiagnostic=`nstarterpreview=`nrivalstarter=`nplayer=CLOYSTER,91,8,48,48,16,20,11,21,13,14,0,0,36,`nenemy=`nrunover=0`nretry=0`neggmenu=$menu`n$kindLine" + "eggnote=$note`n"
        [IO.File]::WriteAllText($livePath, $text, (New-Object Text.UTF8Encoding($false)))
        Update-Overlay
    }
    function Get-Buttons { @(Find-Buttons $script:trackerExtras.Content.Child) }
    function Find-Buttons($node) {
        if ($node -is [Windows.Controls.Button]) { return $node }
        if ($node -is [Windows.Controls.ScrollViewer]) { Find-Buttons $node.Content }
        if ($node -is [Windows.Controls.Panel]) { foreach ($child in $node.Children) { Find-Buttons $child } }
    }
    function Get-Texts($node) {
        if ($node -is [Windows.Controls.TextBlock]) { return $node.Text }
        if ($node -is [Windows.Controls.ScrollViewer]) { Get-Texts $node.Content }
        if ($node -is [Windows.Controls.Panel]) { foreach ($child in $node.Children) { Get-Texts $child } }
    }
    function Click($button) { $button.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent)) }
    # Pulsanti a coppie (Schiudi, Elimina) nell'ordine a schermo: speciali, normali e fusioni, extra.
    function Get-Hatch([string]$label) {
        $buttons = Get-Buttons
        $rows = @(Get-Texts $script:trackerExtras.Content.Child | Where-Object { $_ -match '  ×\d+$' })
        $i = [array]::IndexOf($rows, $label)
        if ($i -lt 0) { throw "Riga '$label' non trovata: $($rows -join ' | ')" }
        return @{ Hatch = $buttons[2 * $i]; Delete = $buttons[2 * $i + 1] }
    }

    Write-Live ''
    if ($script:trackerExtras.ActiveView -ne 'tracker') { throw 'La borsa si è aperta senza l''addetto' }
    Show-TrackerExtrasView -State $script:trackerExtras -Key 'eggBag'
    $texts = @(Get-Texts $script:trackerExtras.Content.Child)
    $rows = @($texts | Where-Object { $_ -match '  ×\d+$' })
    if (($rows -join ' | ') -ne 'Uovo Tera  ×1 | Uovo Wonka  ×1 | Uovo Normale  ×1 | Uovo Fuoco  ×2 | Uovo Veleno Erba  ×1 | Uovo Matrix  ×2') { throw "Righe della borsa: $($rows -join ' | ')" }
    # Scomparti nell'ordine del sito, le normali divise in singole e fusioni, una linea fra uno scomparto e l'altro.
    $layout = @($texts | Where-Object { $_ -match '^Uov[oa] |^(Singole|Fusioni)$' -and $_ -notmatch '^Uova speciali ed' }) -join ' | '
    if ($layout -ne 'Uova speciali  2 / 6 | Uovo Tera  ×1 | Uovo Wonka  ×1 | Uova normali  4 / 16 | Singole | Uovo Normale  ×1 | Uovo Fuoco  ×2 | Fusioni | Uovo Veleno Erba  ×1 | Uova extra  2 / 6 | Uovo Matrix  ×2') { throw "Scomparti: $layout" }
    $lines = @($script:trackerExtras.Content.Child.Children | Where-Object { $_ -is [Windows.Controls.ScrollViewer] } | ForEach-Object { $_.Content.Children } | Where-Object { $_ -is [Windows.Controls.Border] })
    if ($lines.Count -ne 2) { throw "Linee fra gli scomparti: $($lines.Count)" }
    $buttons = Get-Buttons
    if ($buttons.Count -ne 12 -or @($buttons | Where-Object { $_.Content -eq 'Schiudi' -and $_.IsEnabled }).Count) { throw 'Schiudi attivo lontano dall''addetto' }
    Click (Get-Hatch 'Uovo Normale  ×1').Delete
    if ([IO.File]::ReadAllText($eggRequestPath) -ne "delete=1`n") { throw 'Elimina non ha scritto la richiesta' }
    Click (Get-Hatch 'Uovo Veleno Erba  ×1').Delete
    if ([IO.File]::ReadAllText($eggRequestPath) -ne "delete=4-13`n") { throw 'Elimina della fusione non ha scritto la richiesta' }
    Remove-Item $eggRequestPath
    Show-TrackerExtrasView -State $script:trackerExtras -Key 'tracker'

    # Addetto a destra: la borsa si apre da sola, Schiudi solo per uova normali, speciali ed extra.
    Write-Live '5176' '' 'egg'
    if ($script:trackerExtras.ActiveView -ne 'eggBag') { throw 'La borsa non si è aperta dall''addetto' }
    if (-not ((Get-Texts $script:trackerExtras.Content.Child) -match 'Sei dall''addetto a destra')) { throw 'Avviso dell''addetto a destra mancante' }
    foreach ($label in 'Uovo Tera  ×1', 'Uovo Fuoco  ×2', 'Uovo Matrix  ×2') { if (-not (Get-Hatch $label).Hatch.IsEnabled) { throw "Schiudi spento per $label dall'addetto a destra" } }
    if ((Get-Hatch 'Uovo Veleno Erba  ×1').Hatch.IsEnabled) { throw 'Fusione schiudibile dall''addetto a destra' }
    Click (Get-Hatch 'Uovo Fuoco  ×2').Hatch
    if ([IO.File]::ReadAllText($eggRequestPath) -ne "hatch=11`nopen=5176`n") { throw "Richiesta di schiusa: $([IO.File]::ReadAllText($eggRequestPath))" }
    if (-not ($global:eggAsked[-1] -match 'Uovo Fuoco.*sostituito da quello nato')) { throw 'Domanda di conferma sbagliata' }
    Click (Get-Hatch 'Uovo Tera  ×1').Hatch
    if ([IO.File]::ReadAllText($eggRequestPath) -ne "hatch=22`nopen=5176`n") { throw 'Richiesta di schiusa del Tera' }
    if (-not ($global:eggAsked[-1] -match 'lo decide il gioco')) { throw 'Domanda di conferma dello speciale' }
    Click (Get-Hatch 'Uovo Wonka  ×1').Hatch
    if ([IO.File]::ReadAllText($eggRequestPath) -ne "hatch=43`nopen=5176`n" -or $global:eggAsked[-1] -notmatch 'Wonka Ticket.*Poké Market') { throw 'Richiesta o domanda dell''Uovo Wonka' }
    Remove-Item $eggRequestPath

    # Addetto a sinistra: la macchina delle fusioni. Scegli mette il primo uovo singolo nella macchina, Fondi resta acceso
    # solo sulle uova che si fondono con lui (Normale e Psico sì, Fuoco con nessuna delle due), Annulla lo toglie.
    # Le fusioni trovate prima della macchina si schiudono ancora.
    $oldBag = [IO.File]::ReadAllText($eggBagPath)
    [IO.File]::WriteAllText($eggBagPath, "version=2`n1=2`n11=1`n15=1`n4-13=1`n22=1`n")
    Write-Live '5300' '' 'fusion'
    if (-not ((Get-Texts $script:trackerExtras.Content.Child) -match 'Sei dall''addetto a sinistra: con Scegli')) { throw 'Avviso dell''addetto a sinistra mancante' }
    if ((Get-Hatch 'Uovo Tera  ×1').Hatch.IsEnabled) { throw 'Uovo speciale schiudibile dall''addetto delle fusioni' }
    $normal = Get-Hatch 'Uovo Normale  ×2'; $fire = Get-Hatch 'Uovo Fuoco  ×1'; $psychic = Get-Hatch 'Uovo Psico  ×1'
    $state = { @($normal, $fire, $psychic | ForEach-Object { "$($_.Hatch.Content):$([int]$_.Hatch.IsEnabled)" }) -join ' ' }
    if ((& $state) -ne 'Scegli:1 Scegli:0 Scegli:1') { throw "Macchina vuota: $(& $state)" }
    Click $normal.Hatch
    if ((& $state) -ne 'Annulla:1 Fondi:0 Fondi:1') { throw "Uovo Normale nella macchina: $(& $state)" }
    if ((Get-Texts $script:trackerExtras.Content.Child) -notcontains 'Nella macchina c''è l''Uovo Normale, che si fonde con: Volante, Psico, Acqua, Erba. Scegli il secondo uovo con Fondi.') { throw 'Avviso della macchina mancante' }
    if (Test-Path $eggRequestPath) { throw 'Scegli ha già mandato una richiesta' }
    Click $normal.Hatch
    if ((& $state) -ne 'Scegli:1 Scegli:0 Scegli:1') { throw "Annulla: $(& $state)" }
    if (-not ((Get-Texts $script:trackerExtras.Content.Child) -match '^Sei dall''addetto a sinistra: con Scegli')) { throw 'Avviso non tornato com''era dopo Annulla' }
    Click $psychic.Hatch
    Click $normal.Hatch
    if ([IO.File]::ReadAllText($eggRequestPath) -ne "fuse=15-1`nopen=5300`n") { throw "Richiesta della macchina: $([IO.File]::ReadAllText($eggRequestPath))" }
    if ($global:eggAsked[-1] -ne 'Fondere l''Uovo Psico e l''Uovo Normale? Si consumano tutte e due e il primo Pokémon della squadra verrà sostituito da quello nato.') { throw "Domanda della macchina: $($global:eggAsked[-1])" }
    $fusion = Get-Hatch 'Uovo Veleno Erba  ×1'
    if (-not $fusion.Hatch.IsEnabled -or $fusion.Hatch.Content -ne 'Schiudi') { throw 'Fusione vecchia spenta dall''addetto a sinistra' }
    Click $fusion.Hatch
    if ([IO.File]::ReadAllText($eggRequestPath) -ne "hatch=4-13`nopen=5300`n") { throw "Richiesta della fusione: $([IO.File]::ReadAllText($eggRequestPath))" }
    Remove-Item $eggRequestPath
    [IO.File]::WriteAllText($eggBagPath, $oldBag)

    # Bridge vecchio, senza eggmenukind: era l'addetto a destra.
    Show-TrackerExtrasView -State $script:trackerExtras -Key 'tracker'
    Write-Live '5400'
    if (-not (Get-Hatch 'Uovo Fuoco  ×2').Hatch.IsEnabled -or (Get-Hatch 'Uovo Veleno Erba  ×1').Hatch.IsEnabled) { throw 'Bridge vecchio: addetto sbagliato' }

    # Il bridge schiude: borsa cambiata e avviso; la scheda aperta si ridisegna, e non si riapre se l'hai chiusa.
    Start-Sleep -Milliseconds 20
    [IO.File]::WriteAllText($eggBagPath, "version=2`n1=1`n11=1`n")
    Write-Live '' 'Dall''Uovo Fuoco è nato HEATMOR (Lv 8)!' ''
    $texts = @(Get-Texts $script:trackerExtras.Content.Child)
    if ($texts -notcontains 'Uovo Fuoco  ×1' -or $texts -notcontains 'Dall''Uovo Fuoco è nato HEATMOR (Lv 8)!' -or $texts -contains 'Uova speciali  2 / 6' -or $texts -notcontains 'Uova speciali  0 / 6' -or $texts -contains 'Fusioni') { throw "Scheda non ridisegnata: $($texts -join ' | ')" }
    Show-TrackerExtrasView -State $script:trackerExtras -Key 'tracker'
    Write-Live '' 'Hai trovato un Uovo Acqua!' ''
    if ($script:trackerExtras.ActiveView -ne 'tracker') { throw 'La borsa si è riaperta senza l''addetto' }
    [IO.File]::WriteAllText($eggBagPath, "")
    Show-TrackerExtrasView -State $script:trackerExtras -Key 'eggBag'
    $texts = @(Get-Texts $script:trackerExtras.Content.Child)
    if (@($texts | Where-Object { $_ -eq 'Nessun uovo.' }).Count -ne 3 -or $texts -notcontains 'Uova normali  0 / 16' -or $texts -notcontains 'Uova extra  0 / 6') { throw "Borsa vuota non indicata: $($texts -join ' | ')" }

    # Diario della run: nomi delle uova nuove e righe vecchie (versione 1) ancora leggibili.
    $cases = @(
        ,@('egg', @('found', '4-13'), 'Hai trovato un Uovo Veleno Erba!')
        ,@('egg', @('found', '1'), 'Hai trovato un Uovo Normale!')
        ,@('egg', @('full', '22', '6'), 'Hai trovato un Uovo Tera, ma le uova speciali sono già 6: l''hai lasciato lì.')
        ,@('egg', @('full', '11', '16'), 'Hai trovato un Uovo Fuoco, ma le uova normali sono già 16: l''hai lasciato lì.')
        ,@('hatch', @('39'), 'Hai schiuso l''Uovo Draft: il resto si sceglie nel gioco.')
        ,@('hatch', @('4-13', 'VILEPLUME', '8'), 'Dall''Uovo Veleno Erba è nato VILEPLUME (Lv 8)!')
        ,@('hatch', @('1-3', 'FEAROW', '8'), 'Dall''Uovo Normale Volante è nato FEAROW (Lv 8)!'))
    foreach ($case in $cases) {
        $got = Format-TrackerRunEvent $case[0] $case[1] 'x'
        if ($got -ne $case[2]) { throw "Diario: '$got' invece di '$($case[2])'" }
    }
    # In inglese "an" davanti ad A, E e I; "One" si legge con la W.
    $global:TrackerLanguage = 'en'
    $got = (Format-TrackerRunEvent 'egg' @('found', '21') '') + ' ' + (Format-TrackerRunEvent 'egg' @('full', '35', '6') '')
    $global:TrackerLanguage = 'it'
    if ($got -ne 'You found an Easy Egg! You found a One Egg, but you already have 6 extra eggs: you left it there.') { throw "Diario in inglese: '$got'" }
    'Borsa uova: tutte le prove passate.'
} finally {
    Remove-Item -LiteralPath $temp -Recurse -Force -ErrorAction SilentlyContinue
}
