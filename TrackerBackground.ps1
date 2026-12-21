# Colore dello sfondo del tracker: il quadratino a sinistra della lingua apre lo spettro dei colori e la casella del codice esadecimale.
# Gli sfondi della finestra e delle schede sono tre risorse (Bg, BgPanel, BgBar): cambiandole il tracker si ricolora subito.
# La scelta sta in background.txt e non in settings.json, per lo stesso motivo della lingua (vedi TrackerLanguage.ps1).

$global:TrackerBackgroundPath = Join-Path $env:LOCALAPPDATA 'KaizoIronmonRunDesk\background.txt'
$global:TrackerBackgroundDefault = '#0A1019'

# Un codice scritto a mano, con o senza cancelletto -> '#RRGGBB'; '' se non è un colore.
function ConvertTo-TrackerHex([string]$Text) {
    if ($Text -match '^\s*#?([0-9A-Fa-f]{6})\s*$') { return '#' + $Matches[1].ToUpperInvariant() }
    return ''
}

function Read-TrackerBackground {
    $hex = if ([IO.File]::Exists($global:TrackerBackgroundPath)) { ConvertTo-TrackerHex ([IO.File]::ReadAllText($global:TrackerBackgroundPath)) }
    if ($hex) { return $hex }
    return $global:TrackerBackgroundDefault
}

function Save-TrackerBackground([string]$Hex) { [IO.File]::WriteAllText($global:TrackerBackgroundPath, $Hex) }

# Riquadri (BgPanel) e barre (BgBar) restano un po' più chiari dello sfondo, con la stessa differenza dei colori originali.
function Set-TrackerBackground([System.Windows.Window]$Window, [string]$Hex) {
    $r, $g, $b = foreach ($i in 1, 3, 5) { [Convert]::ToInt32($Hex.Substring($i, 2), 16) }
    foreach ($shade in @('Bg', 0, 0, 0), @('BgPanel', 6, 7, 10), @('BgBar', 8, 10, 17)) {
        $color = [System.Windows.Media.Color]::FromRgb([Math]::Min(255, $r + $shade[1]), [Math]::Min(255, $g + $shade[2]), [Math]::Min(255, $b + $shade[3]))
        $Window.Resources[$shade[0]] = [System.Windows.Media.SolidColorBrush]::new($color)
    }
}

# Tinta (0-360), saturazione e luminosità (0-1), cioè le posizioni dei due cursori, e ritorno.
function ConvertTo-TrackerHsv([string]$Hex) {
    $r, $g, $b = foreach ($i in 1, 3, 5) { [Convert]::ToInt32($Hex.Substring($i, 2), 16) / 255.0 }
    $max = [Math]::Max($r, [Math]::Max($g, $b)); $delta = $max - [Math]::Min($r, [Math]::Min($g, $b))
    $h = if ($delta -eq 0) { 0.0 } elseif ($max -eq $r) { (($g - $b) / $delta + 6) % 6 } elseif ($max -eq $g) { ($b - $r) / $delta + 2 } else { ($r - $g) / $delta + 4 }
    $s = if ($max -eq 0) { 0.0 } else { $delta / $max }
    return (60 * $h), $s, $max
}
function ConvertFrom-TrackerHsv([double]$H, [double]$S, [double]$V) {
    $channels = foreach ($n in 5, 3, 1) {
        $k = ($n + $H / 60) % 6
        [int][Math]::Round(255 * $V * (1 - $S * [Math]::Max(0.0, [Math]::Min(1.0, [Math]::Min($k, 4 - $k)))))
    }
    return '#{0:X2}{1:X2}{2:X2}' -f $channels
}

# Il quadratino col colore in uso e il riquadro che apre: saturazione e luminosità nel quadrato, tinta nella striscia, codice sotto.
function New-TrackerBackgroundPicker([System.Windows.Window]$Window) {
    [xml]$xaml = @'
<Grid xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml" VerticalAlignment="Center" Margin="0,0,8,0">
  <Button x:Name="Swatch" Width="24" Height="24" Padding="0" BorderBrush="#91A0B7" ToolTip="Colore dello sfondo del tracker"><Rectangle Width="18" Height="18" Fill="{DynamicResource Bg}"/></Button>
  <Popup x:Name="Picker" StaysOpen="False" VerticalOffset="4">
    <Border Background="#17243A" BorderBrush="#91A0B7" BorderThickness="1" Padding="10">
      <StackPanel>
        <StackPanel Orientation="Horizontal">
          <Canvas x:Name="Square" Width="200" Height="150" ClipToBounds="True" Cursor="Cross">
            <Rectangle Width="200" Height="150"><Rectangle.Fill><LinearGradientBrush StartPoint="0,0" EndPoint="1,0"><GradientStop Color="#FFFFFFFF" Offset="0"/><GradientStop Color="#00FFFFFF" Offset="1"/></LinearGradientBrush></Rectangle.Fill></Rectangle>
            <Rectangle Width="200" Height="150"><Rectangle.Fill><LinearGradientBrush StartPoint="0,0" EndPoint="0,1"><GradientStop Color="#00000000" Offset="0"/><GradientStop Color="#FF000000" Offset="1"/></LinearGradientBrush></Rectangle.Fill></Rectangle>
            <Border x:Name="SquareMark" Width="12" Height="12" CornerRadius="6" BorderBrush="Black" BorderThickness="1" IsHitTestVisible="False"><Ellipse Stroke="White" StrokeThickness="2"/></Border>
          </Canvas>
          <Canvas x:Name="Hue" Width="18" Height="150" Margin="10,0,0,0" ClipToBounds="True" Cursor="SizeNS">
            <Canvas.Background><LinearGradientBrush StartPoint="0,0" EndPoint="0,1"><GradientStop Color="#FF0000" Offset="0"/><GradientStop Color="#FFFF00" Offset="0.16667"/><GradientStop Color="#00FF00" Offset="0.33333"/><GradientStop Color="#00FFFF" Offset="0.5"/><GradientStop Color="#0000FF" Offset="0.66667"/><GradientStop Color="#FF00FF" Offset="0.83333"/><GradientStop Color="#FF0000" Offset="1"/></LinearGradientBrush></Canvas.Background>
            <Border x:Name="HueMark" Width="18" Height="6" BorderBrush="Black" BorderThickness="1" IsHitTestVisible="False"><Border BorderBrush="White" BorderThickness="1"/></Border>
          </Canvas>
        </StackPanel>
        <DockPanel Margin="0,10,0,0">
          <TextBox x:Name="Hex" DockPanel.Dock="Right" Width="88" Padding="5,3"/>
          <TextBlock x:Name="HexLabel" Text="Codice esadecimale" Foreground="#D4E5FF" FontSize="11" VerticalAlignment="Center"/>
        </DockPanel>
        <TextBlock x:Name="Original" Foreground="#B9C6DE" FontSize="10" Margin="0,6,0,0"/>
      </StackPanel>
    </Border>
  </Popup>
</Grid>
'@
    Convert-TrackerXaml $xaml @{
        'Colore dello sfondo del tracker' = @('Colore dello sfondo del tracker', 'Tracker background color')
        'Codice esadecimale' = @('Codice esadecimale', 'Hex code')
    }
    $root = [Windows.Markup.XamlReader]::Load([System.Xml.XmlNodeReader]::new($xaml))
    $swatch = $root.FindName('Swatch'); $picker = $root.FindName('Picker'); $square = $root.FindName('Square'); $hue = $root.FindName('Hue')
    $squareMark = $root.FindName('SquareMark'); $hueMark = $root.FindName('HueMark'); $hexBox = $root.FindName('Hex')
    $root.FindName('Original').Text = (L 'Colore originale: ' 'Original color: ') + $global:TrackerBackgroundDefault
    [System.Windows.Automation.AutomationProperties]::SetName($swatch, $swatch.ToolTip)
    [System.Windows.Automation.AutomationProperties]::SetName($hexBox, $root.FindName('HexLabel').Text)

    $state = @{ Hex = Read-TrackerBackground; H = 0.0; S = 0.0; V = 0.0 }
    $paint = {
        $square.Background = ConvertFrom-TrackerHsv $state.H 1 1
        [System.Windows.Controls.Canvas]::SetLeft($squareMark, $square.Width * $state.S - 6)
        [System.Windows.Controls.Canvas]::SetTop($squareMark, $square.Height * (1 - $state.V) - 6)
        [System.Windows.Controls.Canvas]::SetTop($hueMark, $hue.Height * $state.H / 360 - 3)
        Set-TrackerBackground $Window $state.Hex
    }.GetNewClosure()
    # Dai cursori al colore. Tinta e saturazione restano in $state: passando dal nero o dai grigi non si perdono.
    $pick = {
        param($Surface, $Position)
        $x = [Math]::Max(0.0, [Math]::Min(1.0, $Position.X / $Surface.Width))
        $y = [Math]::Max(0.0, [Math]::Min(1.0, $Position.Y / $Surface.Height))
        if ($Surface.Name -eq 'Hue') { $state.H = 360 * $y } else { $state.S = $x; $state.V = 1 - $y }
        $state.Hex = ConvertFrom-TrackerHsv $state.H $state.S $state.V
        $hexBox.Text = $state.Hex
        & $paint
    }.GetNewClosure()
    foreach ($surface in $square, $hue) {
        $surface.Add_MouseLeftButtonDown({ param($sender, $eventArgs) [void]$sender.CaptureMouse(); & $pick $sender $eventArgs.GetPosition($sender) }.GetNewClosure())
        $surface.Add_MouseMove({ param($sender, $eventArgs) if ($sender.IsMouseCaptured) { & $pick $sender $eventArgs.GetPosition($sender) } }.GetNewClosure())
        $surface.Add_MouseLeftButtonUp({ param($sender, $eventArgs) $sender.ReleaseMouseCapture() })
        # Si salva alla fine del trascinamento, anche quando è un'altra finestra a interromperlo.
        $surface.Add_LostMouseCapture({ Save-TrackerBackground $state.Hex }.GetNewClosure())
    }
    $hexBox.Add_TextChanged({
        $hex = ConvertTo-TrackerHex $hexBox.Text
        $hexBox.Foreground = if ($hex) { '#F7F8FF' } else { '#FF7777' }
        if (-not $hex -or $hex -eq $state.Hex) { return }
        $state.Hex = $hex
        $state.H, $state.S, $state.V = ConvertTo-TrackerHsv $hex
        & $paint
        Save-TrackerBackground $hex
    }.GetNewClosure())
    $swatch.Add_Click({ $picker.IsOpen = $true }.GetNewClosure())
    # Da aperto il quadratino non prende i clic: cliccandolo di nuovo il riquadro si chiude e non si riapre.
    $picker.Add_Opened({ $swatch.IsHitTestVisible = $false; $hexBox.Text = $state.Hex; [void]$hexBox.Focus(); $hexBox.SelectAll() }.GetNewClosure())
    $picker.Add_Closed({ $swatch.IsHitTestVisible = $true }.GetNewClosure())
    $picker.Child.Add_KeyDown({ param($sender, $eventArgs) if ($eventArgs.Key -in 'Escape', 'Return') { $picker.IsOpen = $false; [void]$swatch.Focus() } }.GetNewClosure())

    $state.H, $state.S, $state.V = ConvertTo-TrackerHsv $state.Hex
    & $paint
    $root.Tag = @{ Pick = $pick }
    return $root
}
