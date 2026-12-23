# Colore dello sfondo: codice esadecimale, spettro, colore salvato e applicato alla finestra e a tutte le schede.
$ErrorActionPreference = 'Stop'
$temp = Join-Path ([IO.Path]::GetTempPath()) ("kaizo-background-" + [Guid]::NewGuid())
New-Item -ItemType Directory -Path $temp | Out-Null
$env:LOCALAPPDATA = $temp
try {
    $source = [IO.File]::ReadAllText((Join-Path $PSScriptRoot '..\LiveOverlay.ps1')).Replace('$PSScriptRoot', "'$(Join-Path $PSScriptRoot '..')'")
    $source = $source.Substring(0, $source.IndexOf('$timer = New-Object Windows.Threading.DispatcherTimer'))
    $copy = Join-Path $temp 'overlay.ps1'
    [IO.File]::WriteAllText($copy, $source, (New-Object Text.UTF8Encoding($true)))
    . $copy

    # Codici accettati e no.
    foreach ($case in @('ff8800', '#FF8800'), @(' #Ff8800 ', '#FF8800'), @('#FFF', ''), @('GG0000', ''), @('#0A10190', ''), @('', '')) {
        $got = ConvertTo-TrackerHex $case[0]
        if ($got -cne $case[1]) { throw "Hex '$($case[0])' gave '$got' instead of '$($case[1])'" }
    }
    # Dal codice ai cursori e ritorno senza perdere nulla: colori puri, grigi, nero, bianco e colori qualsiasi.
    $random = [Random]::new(1)
    $samples = @('#0A1019', '#FF0000', '#00FF00', '#0000FF', '#FFFF00', '#00FFFF', '#FF00FF', '#000000', '#FFFFFF', '#808080', '#FF0001', '#01FF00') + @(1..300 | ForEach-Object { '#{0:X6}' -f $random.Next(0x1000000) })
    foreach ($hex in $samples) {
        $h, $s, $v = ConvertTo-TrackerHsv $hex
        $back = ConvertFrom-TrackerHsv $h $s $v
        if ($back -cne $hex) { throw "$hex came back as $back" }
    }

    function Get-Hex($Brush) { '#' + $Brush.ToString().Substring(3) }
    function Assert-Colors([string]$Bg, [string]$Panel, [string]$Bar, [string]$Why) {
        $got = "$(Get-Hex $window.FindResource('Bg')) $(Get-Hex $window.FindResource('BgPanel')) $(Get-Hex $window.FindResource('BgBar'))"
        if ($got -cne "$Bg $Panel $Bar") { throw "${Why}: $got instead of $Bg $Panel $Bar" }
    }
    # Senza scelta il tracker resta com'era.
    Assert-Colors '#0A1019' '#101723' '#121A2A' 'Default colors changed'
    # Il quadratino sta subito a sinistra della lingua.
    $bar = $window.FindName('NewRun').Parent
    $picker = $bar.Children[0]
    if ($null -eq $picker.FindName('Swatch') -or $bar.Children[1] -isnot [Windows.Controls.ComboBox]) { throw 'The swatch is not at the left of the language box' }

    $window.WindowStartupLocation = 'Manual'; $window.Left = -30000; $window.Top = -30000
    $window.ShowInTaskbar = $false; $window.ShowActivated = $false; $window.Opacity = 0
    $window.Show(); $window.UpdateLayout()
    # Le due caselle stanno in colonna: Auto-save sopra, l'aggancio a mGBA sotto.
    $top, $bottom = foreach ($name in 'AutoSave', 'DockToMgba') { $window.FindName($name).TransformToAncestor($window).Transform([Windows.Point]::new(0, 0)) }
    if ($top.X -ne $bottom.X -or $top.Y + $window.FindName('AutoSave').ActualHeight -gt $bottom.Y) { throw "Auto-save at $top, dock at $bottom" }
    $savedPath = Join-Path $appRoot 'background.txt'
    if (Test-Path -LiteralPath $savedPath) { throw 'The color was saved before a choice' }
    # Il quadratino mostra il colore in uso.
    $swatch = $picker.FindName('Swatch').Content
    if ((Get-Hex $swatch.Fill) -cne '#0A1019') { throw 'The swatch does not show the current color' }

    # Codice scritto a mano: subito applicato e salvato; un codice a metà o sbagliato non cambia niente.
    $hexBox = $picker.FindName('Hex')
    $hexBox.Text = '204060'
    Assert-Colors '#204060' '#26476A' '#284A71' 'Hex code not applied'
    if ((Get-Hex $swatch.Fill) -cne '#204060' -or [IO.File]::ReadAllText($savedPath) -cne '#204060') { throw 'Hex code not shown or not saved' }
    $hexBox.Text = '#2040'
    Assert-Colors '#204060' '#26476A' '#284A71' 'Partial hex code applied'
    if ((Get-Hex $hexBox.Foreground) -cne '#FF7777') { throw 'A wrong code is not marked' }

    # Spettro: la striscia sceglie la tinta, il quadrato saturazione e luminosità; oltre i bordi si ferma al bordo.
    $square = $picker.FindName('Square'); $hue = $picker.FindName('Hue')
    & $picker.Tag.Pick $square ([Windows.Point]::new(500, -20))
    & $picker.Tag.Pick $hue ([Windows.Point]::new(5, 50))
    Assert-Colors '#00FF00' '#06FF0A' '#08FF11' 'Pure green from the spectrum'
    if ($hexBox.Text -cne '#00FF00') { throw "The code does not follow the spectrum: $($hexBox.Text)" }
    & $picker.Tag.Pick $square ([Windows.Point]::new(200, 150))
    Assert-Colors '#000000' '#06070A' '#080A11' 'Black from the spectrum'
    & $picker.Tag.Pick $square ([Windows.Point]::new(200, 0))
    Assert-Colors '#00FF00' '#06FF0A' '#08FF11' 'The hue was lost going through black'
    & $picker.Tag.Pick $square ([Windows.Point]::new(0, 0))
    Assert-Colors '#FFFFFF' '#FFFFFF' '#FFFFFF' 'White from the spectrum'

    # Ogni scheda prende il colore scelto.
    $hexBox.Text = '#301020'
    foreach ($key in @($script:trackerExtras.Buttons.Keys)) {
        Show-TrackerExtrasView -State $script:trackerExtras -Key $key
        $window.UpdateLayout()
        if ($key -ne 'tracker' -and (Get-Hex $script:trackerExtras.Content.Background) -cne '#36172A') { throw "Page $key kept its background" }
    }
    Show-TrackerExtrasView -State $script:trackerExtras -Key 'heals'; $window.UpdateLayout()
    $page = $script:trackerExtras.Content.Child
    if ((Get-Hex $page.Background) -cne '#36172A' -or (Get-Hex $page.FindName('Entries').Background) -cne '#301020') { throw 'The bag page kept its background' }
    Show-TrackerExtrasView -State $script:trackerExtras -Key 'history'; $window.UpdateLayout()
    if ((Get-Hex $script:trackerExtras.Content.Child.Tag.Runs.Background) -cne '#301020') { throw 'The history list kept its background' }
    Show-TrackerExtrasView -State $script:trackerExtras -Key 'clipboard'; $window.UpdateLayout()
    if ((Get-Hex $script:coveragePanel.SpeciesList.Background) -cne '#36172A') { throw 'The coverage list kept its background' }
    $window.Close()

    # Al riavvio torna il colore salvato; un file rovinato dà quello originale.
    if ((Read-TrackerBackground) -cne '#301020') { throw 'The saved color did not come back' }
    [IO.File]::WriteAllText($savedPath, 'rosso')
    if ((Read-TrackerBackground) -cne '#0A1019') { throw 'A damaged file must give the original color' }
    Write-Output 'Tracker background: hex code, spectrum, swatch, every page, saved color and damaged file OK'
} finally {
    Remove-Item -LiteralPath $temp -Recurse -Force -ErrorAction SilentlyContinue
}
