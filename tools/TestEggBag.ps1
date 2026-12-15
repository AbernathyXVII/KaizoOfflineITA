# Scheda BORSA UOVA: lettura di egg-bag.txt, apertura da sola dall'addetto, Schiudi ed Elimina scrivono egg-request.txt.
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

    # Righe sbagliate, tipo 10 (senza uovo) e quantità zero vengono ignorate; l'ordine è quello dei tipi.
    [IO.File]::WriteAllText($eggBagPath, "version=1`n11=2`n10=5`n1=1`nx=3`n13=0`n")
    $bag = Read-TrackerEggBag -Path $eggBagPath
    if ((($bag | ForEach-Object { "$($_.Kind)=$($_.Count)" }) -join ' ') -ne '1=1 11=2') { throw "Borsa letta male: $(($bag | ForEach-Object { "$($_.Kind)=$($_.Count)" }) -join ' ')" }
    # Salvataggio interrotto: resta solo il .tmp.
    [IO.File]::Move($eggBagPath, "$eggBagPath.tmp")
    if ((Read-TrackerEggBag -Path $eggBagPath).Count -ne 2) { throw 'Il .tmp rimasto non viene letto' }
    [IO.File]::Move("$eggBagPath.tmp", $eggBagPath)

    function Write-Live($menu, $note = '') {
        $text = "version=1`nbridge=mGBA`nframe=1`nstatus=active`ndiagnostic=`nstarterpreview=`nrivalstarter=`nplayer=CLOYSTER,91,8,48,48,16,20,11,21,13,14,0,0,36,`nenemy=`nrunover=0`nretry=0`neggmenu=$menu`neggnote=$note`n"
        [IO.File]::WriteAllText($livePath, $text, (New-Object Text.UTF8Encoding($false)))
        Update-Overlay
    }
    function Get-Buttons { @(Find-Buttons $script:trackerExtras.Content.Child) }
    function Find-Buttons($node) {
        if ($node -is [Windows.Controls.Button]) { return $node }
        if ($node -is [Windows.Controls.Panel]) { foreach ($child in $node.Children) { Find-Buttons $child } }
    }
    function Get-Texts($node) {
        if ($node -is [Windows.Controls.TextBlock]) { return $node.Text }
        if ($node -is [Windows.Controls.Panel]) { foreach ($child in $node.Children) { Get-Texts $child } }
    }
    function Click($button) { $button.RaiseEvent([Windows.RoutedEventArgs]::new([Windows.Controls.Primitives.ButtonBase]::ClickEvent)) }

    Write-Live ''
    if ($script:trackerExtras.ActiveView -ne 'tracker') { throw 'La borsa si è aperta senza l''addetto' }
    Show-TrackerExtrasView -State $script:trackerExtras -Key 'eggBag'
    $texts = @(Get-Texts $script:trackerExtras.Content.Child)
    if ($texts -notcontains 'Uovo Normale  ×1' -or $texts -notcontains 'Uovo Fuoco  ×2') { throw "Righe della borsa: $($texts -join ' | ')" }
    if (-not ($texts -match 'Uova normali: 3 / 16')) { throw 'Contatore sbagliato' }
    $buttons = Get-Buttons
    if ($buttons.Count -ne 4 -or $buttons[0].IsEnabled) { throw 'Schiudi attivo lontano dall''addetto' }
    Click $buttons[1]
    if ([IO.File]::ReadAllText($eggRequestPath) -ne "delete=1`n") { throw 'Elimina non ha scritto la richiesta' }
    Remove-Item $eggRequestPath
    Show-TrackerExtrasView -State $script:trackerExtras -Key 'tracker'

    # L'addetto: la borsa si apre da sola e Schiudi manda tipo e id del menu.
    Write-Live '5176'
    if ($script:trackerExtras.ActiveView -ne 'eggBag') { throw 'La borsa non si è aperta dall''addetto' }
    $buttons = Get-Buttons
    if (-not $buttons[2].IsEnabled) { throw 'Schiudi spento davanti all''addetto' }
    Click $buttons[2]
    if ([IO.File]::ReadAllText($eggRequestPath) -ne "hatch=11`nopen=5176`n") { throw "Richiesta di schiusa: $([IO.File]::ReadAllText($eggRequestPath))" }
    if (-not ($global:eggAsked[-1] -match 'Uovo Fuoco')) { throw 'Domanda di conferma sbagliata' }
    # Il bridge schiude: borsa cambiata e avviso; la scheda aperta si ridisegna, e non si riapre se l'hai chiusa.
    Start-Sleep -Milliseconds 20
    [IO.File]::WriteAllText($eggBagPath, "version=1`n1=1`n11=1`n")
    Write-Live '' 'Dall''Uovo Fuoco è nato HEATMOR (Lv 8)!'
    $texts = @(Get-Texts $script:trackerExtras.Content.Child)
    if ($texts -notcontains 'Uovo Fuoco  ×1' -or $texts -notcontains 'Dall''Uovo Fuoco è nato HEATMOR (Lv 8)!') { throw "Scheda non ridisegnata: $($texts -join ' | ')" }
    Show-TrackerExtrasView -State $script:trackerExtras -Key 'tracker'
    Write-Live '' 'Hai trovato un Uovo Acqua!'
    if ($script:trackerExtras.ActiveView -ne 'tracker') { throw 'La borsa si è riaperta senza l''addetto' }
    [IO.File]::WriteAllText($eggBagPath, "")
    Show-TrackerExtrasView -State $script:trackerExtras -Key 'eggBag'
    if (@(Get-Texts $script:trackerExtras.Content.Child) -notcontains 'La borsa è vuota.') { throw 'Borsa vuota non indicata' }
    'Borsa uova: tutte le prove passate.'
} finally {
    Remove-Item -LiteralPath $temp -Recurse -Force -ErrorAction SilentlyContinue
}
