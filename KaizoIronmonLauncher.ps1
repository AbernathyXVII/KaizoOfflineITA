# Kaizo / Ironmon Run Desk — local Windows launcher and run tracker.
# It bundles mGBA 0.11.0 (mgba/, MPL 2.0) and Poly's weekly patches; it never bundles or uploads ROMs or BIOS files.

Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
. (Join-Path $PSScriptRoot 'KaizoRomBuilder.ps1')
. (Join-Path $PSScriptRoot 'TrackerLanguage.ps1')
. (Join-Path $PSScriptRoot 'TrackerVersion.ps1')
. (Join-Path $PSScriptRoot 'KaizoBackup.ps1')

$appRoot = Join-Path $env:LOCALAPPDATA 'KaizoIronmonRunDesk'
$settingsPath = Join-Path $appRoot 'settings.json'
$runsPath = Join-Path $appRoot 'runs.json'
# Indirizzi della ROM per il bridge (lo legge da qui): rifatti per ogni ROM creata o avviata.
$bridgeMapPath = Join-Path $appRoot 'KaizoOfflineITA-map.lua'
# Le patch di Poly, una per settimana, stanno nel repo; la ROM da giocare di ognuna è KaizoOfflineITA-<data>.gba.
$weeksPath = Join-Path $PSScriptRoot 'settimane'
$legacyRomPath = Join-Path $appRoot 'KaizoOfflineITA.gba'
New-Item -ItemType Directory -Force -Path $appRoot | Out-Null

function Read-JsonFile {
    param([string]$Path, $Default)
    if (-not (Test-Path -LiteralPath $Path)) { return $Default }
    try { return (Get-Content -LiteralPath $Path -Raw | ConvertFrom-Json) }
    catch { return $Default }
}

function Save-JsonFile {
    param([string]$Path, $Value)
    $Value | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $Path -Encoding UTF8
}

$natureNames = @('Hardy','Lonely','Brave','Adamant','Naughty','Bold','Docile','Relaxed','Impish','Lax','Timid','Hasty','Serious','Jolly','Naive','Modest','Mild','Quiet','Bashful','Rash','Calm','Gentle','Sassy','Careful','Quirky')
$settings = Read-JsonFile $settingsPath ([pscustomobject]@{ EmulatorPath = ''; FireRedPath = ''; Week = ''; OnLaunch = '' })
# Un settings.json scritto senza qualche voce: assegnarla dopo darebbe errore, quindi la aggiungiamo vuota.
foreach ($name in 'EmulatorPath', 'FireRedPath', 'Week', 'OnLaunch') { if (-not $settings.PSObject.Properties[$name]) { $settings | Add-Member -NotePropertyName $name -NotePropertyValue '' } }
# Senza un emulatore scelto (o se non esiste più) si usa l'mGBA del pacchetto. Se è quello di un'altra copia del pacchetto, per esempio la versione di prima,
# si passa a quello di questa cartella e si porta dietro le sue impostazioni (tasti, audio).
function Get-Emulator { param([string]$Chosen, [string]$Bundled)
    if (-not (Test-Path -LiteralPath $Bundled)) { return $Chosen }
    if (-not $Chosen -or -not (Test-Path -LiteralPath $Chosen)) { return $Bundled }
    $package = $Chosen -replace '\\mgba\\mGBA\.exe$'
    if ($package -eq $Chosen -or $Chosen -eq $Bundled -or -not (Test-Path -LiteralPath "$package\KaizoIronmonLauncher.ps1")) { return $Chosen }
    foreach ($file in 'config.ini', 'qt.ini') {
        $target = Join-Path (Split-Path -Parent $Bundled) $file
        if (-not (Test-Path -LiteralPath $target)) { Copy-Item -LiteralPath "$package\mgba\$file" -Destination $target -ErrorAction SilentlyContinue }
    }
    return $Bundled
}
# mGBA 0.11 parte col controller senza tasti (ne ha di partenza, ma non li carica) e legge quelli salvati dalla 0.10 con un'altra numerazione.
# Finché nessuno li sceglie nella 0.11 si mettono quelli di partenza e si tolgono i vecchi, che tornerebbero collegando il controller a gioco aperto.
# Vanno anche sotto i nomi per cui mGBA ha dei tasti già pronti, ancora coi numeri vecchi: aprendo le sue impostazioni prenderebbero il posto di questi.
function Set-ControllerKeys { param([string]$Config)
    $text = if (Test-Path -LiteralPath $Config) { [IO.File]::ReadAllText($Config) }
    if ($text -match '(?m)^\[gba\.input\.SDLC\][^\[]*?^key\w+=\d') { return }
    $text = [regex]::Replace("$text", '(?m)^\[gba\.input(\.SDLC|-profile\.[^\]\r\n]*)\][^\[]*', { param($section) $section.Value -replace '(?m)^(key|hat|axis)\w*=.*\n?' })
    $keys = 'keyA=0 keyB=1 keySelect=4 keyStart=6 keyL=9 keyR=10 keyUp=11 keyDown=12 keyLeft=13 keyRight=14 axisLeftAxis=-0 axisLeftValue=-16384 axisRightAxis=+0 axisRightValue=16384 axisUpAxis=-1 axisUpValue=-16384 axisDownAxis=+1 axisDownValue=16384' -replace ' ', "`n"
    $names = @('Wireless Controller') + (1..4 | ForEach-Object { "XInput Controller #$_" })
    [IO.File]::WriteAllText($Config, "$text`n[gba.input.SDLC]`n$keys`n" + -join ($names | ForEach-Object { "`n[gba.input-profile.$_]`n$keys`n" }))
    # Per gli stessi nomi mGBA ha anche dei comandi rapidi: con la croce aprirebbe le schermate degli stati salvati.
    [IO.File]::AppendAllText((Join-Path (Split-Path -Parent $Config) 'qt.ini'), -join ($names | ForEach-Object { "`n[shortcutProfileButton.$([Uri]::EscapeDataString($_))]`nloadState=-1`nsaveState=-1`n" }))
}
$settings.EmulatorPath = Get-Emulator $settings.EmulatorPath (Join-Path $PSScriptRoot 'mgba\mGBA.exe')
$savedRuns = @(Read-JsonFile $runsPath @())
$badges = @('Boulder', 'Cascade', 'Thunder', 'Rainbow', 'Soul', 'Marsh', 'Volcano', 'Earth')
$milestones = @('Starter chosen', 'Rival 1', 'Mt. Moon', 'Lt. Surge', 'Game Corner', 'Koga', 'Silph Co.', 'Sabrina', 'Blaine', 'Victory Road', 'Elite Four', 'Champion')
# Badge e traguardi restano salvati in inglese (Tag delle caselle); in italiano si mostrano così.
$italianTrackNames = @{ 'Boulder' = 'Sasso'; 'Cascade' = 'Cascata'; 'Thunder' = 'Tuono'; 'Rainbow' = 'Arcobaleno'; 'Soul' = 'Anima'; 'Marsh' = 'Palude'; 'Volcano' = 'Vulcano'; 'Earth' = 'Terra'
    'Starter chosen' = 'Starter scelto'; 'Rival 1' = 'Rivale 1'; 'Mt. Moon' = 'Monte Luna'; 'Game Corner' = 'Casinò'; 'Silph Co.' = 'Silph S.p.A.'; 'Victory Road' = 'Via Vittoria'; 'Elite Four' = 'Superquattro'; 'Champion' = 'Campione' }
$legacyMilestoneNames = @{ 'Starter scelto' = 'Starter chosen'; 'Rivale 1' = 'Rival 1'; 'Monte Luna' = 'Mt. Moon'; 'Campione' = 'Champion' }
foreach ($run in $savedRuns) {
    if ($run.Status -eq 'In corso') { $run.Status = 'In progress' }
    elseif ($run.Status -eq 'Vittoria') { $run.Status = 'Victory' }
    if ($null -ne $run.Milestones) {
        $run.Milestones = @($run.Milestones | ForEach-Object { if ($legacyMilestoneNames.ContainsKey($_)) { $legacyMilestoneNames[$_] } else { $_ } })
    }
}

[xml]$xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Kaizo / Ironmon Run Desk" Height="790" Width="1180" MinHeight="650" MinWidth="960"
        Background="#11141D" Foreground="#F6F7FB" WindowStartupLocation="CenterScreen">
  <Window.Resources>
    <SolidColorBrush x:Key="Panel" Color="#1B2030"/>
    <SolidColorBrush x:Key="Panel2" Color="#242B3E"/>
    <SolidColorBrush x:Key="Accent" Color="#F9B84A"/>
    <SolidColorBrush x:Key="Cyan" Color="#4AE0D0"/>
    <!-- Pulsanti sotto il mouse, menu a tendina e intestazioni hanno lo sfondo chiaro di Windows: lì il testo è scuro. -->
    <Style TargetType="Button">
      <Setter Property="Background" Value="#2A334A"/><Setter Property="Foreground" Value="#F6F7FB"/>
      <Setter Property="BorderBrush" Value="#43516D"/><Setter Property="Padding" Value="13,8"/>
      <Setter Property="Margin" Value="0,0,8,0"/><Setter Property="Cursor" Value="Hand"/>
      <Style.Triggers><Trigger Property="IsMouseOver" Value="True"><Setter Property="Foreground" Value="#172032"/></Trigger></Style.Triggers>
    </Style>
    <Style TargetType="DataGridColumnHeader"><Setter Property="Foreground" Value="#172032"/></Style>
    <Style TargetType="TextBox"><Setter Property="Background" Value="#111722"/><Setter Property="Foreground" Value="#F6F7FB"/><Setter Property="BorderBrush" Value="#43516D"/><Setter Property="Padding" Value="8,6"/><Setter Property="Margin" Value="0,4,0,9"/></Style>
    <Style TargetType="ComboBox"><Setter Property="Foreground" Value="#172032"/><Setter Property="BorderBrush" Value="#43516D"/><Setter Property="Padding" Value="6"/><Setter Property="Margin" Value="0,4,0,9"/></Style>
    <Style TargetType="CheckBox"><Setter Property="Margin" Value="0,5,12,5"/><Setter Property="Foreground" Value="#E7EAF3"/></Style>
  </Window.Resources>
  <Grid Margin="24">
    <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="*"/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
    <Grid.ColumnDefinitions><ColumnDefinition Width="205"/><ColumnDefinition Width="18"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
    <Border Grid.ColumnSpan="3" Background="#1B2030" CornerRadius="14" Padding="20" Margin="0,0,0,18">
      <DockPanel>
        <StackPanel x:Name="HeaderRight" DockPanel.Dock="Right" Orientation="Horizontal" VerticalAlignment="Center">
          <Button x:Name="BackupData" Content="Copia dei dati…" ToolTip="Mette in uno ZIP borsa uova, Pokédex, storico, run salvate e preferenze"/>
          <Button x:Name="RestoreData" Content="Ripristina…" Margin="0,0,12,0" ToolTip="Rimette i dati di una copia al posto di quelli di adesso"/>
          <Border Background="#223C42" CornerRadius="12" Padding="10,5" VerticalAlignment="Center"><TextBlock Text="SALVATAGGIO LOCALE" Foreground="#7AF4E8" FontSize="11" FontWeight="Bold"/></Border>
        </StackPanel>
        <StackPanel>
          <TextBlock Text="KAIZO / IRONMON" Foreground="#F9B84A" FontSize="12" FontWeight="Bold"/>
          <TextBlock Text="Run Desk" FontSize="30" FontWeight="Bold" Margin="0,3,0,0"/>
          <TextBlock Text="Launcher per la tua ROM + tracker classico di run" Foreground="#AEB8CF" Margin="0,4,0,0"/>
        </StackPanel>
      </DockPanel>
    </Border>
    <Border Grid.Row="1" Grid.Column="0" Background="#1B2030" CornerRadius="14" Padding="12">
      <StackPanel>
        <Button x:Name="LaunchTab" Content="▶  Avvio &amp; ROM" HorizontalContentAlignment="Left" Background="#F9B84A" Foreground="#172032" FontWeight="Bold"/>
        <Button x:Name="TrackerTab" Content="◉  Tracker run" HorizontalContentAlignment="Left"/>
        <Button x:Name="TeamTab" Content="▦  Team live" HorizontalContentAlignment="Left"/>
        <Button x:Name="HistoryTab" Content="▤  Archivio run" HorizontalContentAlignment="Left"/>
        <Separator Margin="0,13,0,13" Background="#43516D"/>
        <TextBlock Text="MODALITÀ" Foreground="#8D9AB7" FontSize="11" FontWeight="Bold"/>
        <ComboBox x:Name="ModeBox" Margin="0,8,0,10"><ComboBoxItem IsSelected="True">Kaizo</ComboBoxItem><ComboBoxItem>Ironmon</ComboBoxItem><ComboBoxItem>Ironmon+</ComboBoxItem><ComboBoxItem>Custom</ComboBoxItem></ComboBox>
        <Border Background="#242B3E" CornerRadius="10" Padding="12" Margin="0,8,0,0">
          <StackPanel>
            <TextBlock Text="NESSUNA ROM INCLUSA" Foreground="#F9B84A" FontSize="10" FontWeight="Bold"/>
            <TextBlock Text="Usa una Rossofuoco che possiedi legalmente. Le patch di Poly sono incluse: la ROM della Kaizo si crea sul tuo PC e non viene mai inviata." TextWrapping="Wrap" Foreground="#B7C0D5" FontSize="11" Margin="0,6,0,0"/>
          </StackPanel>
        </Border>
      </StackPanel>
    </Border>
    <Grid Grid.Row="1" Grid.Column="2">
      <Grid x:Name="LaunchPanel">
        <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="*"/></Grid.RowDefinitions>
        <StackPanel><TextBlock Text="Pronto a partire" FontSize="24" FontWeight="Bold"/><TextBlock Text="Imposta una volta i percorsi; restano solo sul tuo PC." Foreground="#AEB8CF" Margin="0,5,0,20"/></StackPanel>
        <Grid Grid.Row="1"><Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="16"/><ColumnDefinition Width="0.9*"/></Grid.ColumnDefinitions>
          <Border Background="#1B2030" CornerRadius="14" Padding="22"><StackPanel>
            <TextBlock Text="Libreria locale" Foreground="#F9B84A" FontSize="12" FontWeight="Bold"/>
            <TextBlock Text="EMULATORE (.exe)" Margin="0,20,0,0" Foreground="#AEB8CF" FontSize="11" FontWeight="Bold"/>
            <DockPanel><Button x:Name="GetMgba" Content="Scarica mGBA" DockPanel.Dock="Right" Margin="8,4,0,9" ToolTip="Apre la pagina ufficiale di mGBA: serve per il tracker in diretta"/><Button x:Name="PickEmulator" Content="Sfoglia" DockPanel.Dock="Right" Margin="8,4,0,9"/><TextBox x:Name="EmulatorPath" IsReadOnly="True" ToolTip="Seleziona l'eseguibile del tuo emulatore"/></DockPanel>
            <TextBlock Text="POKÉMON ROSSOFUOCO USA 1.0 (.gba)" Foreground="#AEB8CF" FontSize="11" FontWeight="Bold"/>
            <DockPanel><Button x:Name="PickFireRed" Content="Sfoglia" DockPanel.Dock="Right" Margin="8,4,0,9"/><TextBox x:Name="FireRedPath" IsReadOnly="True" ToolTip="La tua Pokémon Rossofuoco USA 1.0 originale: la ROM della Kaizo si crea da questa, solo sul tuo PC"/></DockPanel>
            <Grid><Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="12"/><ColumnDefinition Width="1.15*"/></Grid.ColumnDefinitions>
              <StackPanel><TextBlock Text="SETTIMANA DELLA KAIZO" Foreground="#AEB8CF" FontSize="11" FontWeight="Bold"/>
                <ComboBox x:Name="WeekBox" Margin="0,4,0,6" FontWeight="Bold" ToolTip="La patch di Poly da giocare: ogni settimana ha la sua ROM e il suo salvataggio"/></StackPanel>
              <StackPanel Grid.Column="2"><TextBlock Text="QUANDO AVVII LA ROM" Foreground="#AEB8CF" FontSize="11" FontWeight="Bold"/>
                <ComboBox x:Name="OnLaunch" Margin="0,4,0,6" FontWeight="Bold" SelectedValuePath="Tag" ToolTip="La run in corso è quella salvata da Auto-save"><ComboBoxItem Tag="resume" Content="Riprendi l'ultima run"/><ComboBoxItem Tag="ask" Content="Chiedi ogni volta"/><ComboBoxItem Tag="new" Content="Comincia una nuova"/></ComboBox></StackPanel>
            </Grid>
            <Button x:Name="StartGame" Content="▶  AVVIA LA ROM" Background="#F9B84A" Foreground="#172032" FontWeight="Bold" FontSize="15" Padding="16,12" Margin="0,13,0,0"/>
            <TextBlock x:Name="LaunchStatus" Foreground="#7AF4E8" Margin="0,13,0,0" TextWrapping="Wrap"/>
          </StackPanel></Border>
          <Border Grid.Column="2" Background="#1B2030" CornerRadius="14" Padding="22"><StackPanel>
            <TextBlock Text="Inizia una run" Foreground="#F9B84A" FontSize="12" FontWeight="Bold"/>
            <TextBlock Text="NOME DELLA RUN" Margin="0,20,0,0" Foreground="#AEB8CF" FontSize="11" FontWeight="Bold"/>
            <TextBox x:Name="RunName" Text="Nuova run"/>
            <TextBlock Text="ALLENATORE" Foreground="#AEB8CF" FontSize="11" FontWeight="Bold"/><TextBox x:Name="TrainerName"/>
            <TextBlock Text="STARTER / POKÉMON CHIAVE" Foreground="#AEB8CF" FontSize="11" FontWeight="Bold"/><TextBox x:Name="StarterName"/>
            <Button x:Name="NewRun" Content="＋ CREA E APRI TRACKER" Background="#4AE0D0" Foreground="#172032" FontWeight="Bold" Margin="0,9,0,0"/>
          </StackPanel></Border>
        </Grid>
      </Grid>
      <Grid x:Name="TrackerPanel" Visibility="Collapsed">
        <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="*"/></Grid.RowDefinitions>
        <DockPanel><StackPanel><TextBlock x:Name="TrackerTitle" Text="Tracker classico" FontSize="24" FontWeight="Bold"/><TextBlock x:Name="TrackerSubtitle" Text="Crea o seleziona una run per iniziare." Foreground="#AEB8CF" Margin="0,5,0,18"/></StackPanel><StackPanel DockPanel.Dock="Right" Orientation="Horizontal" VerticalAlignment="Top"><Button x:Name="SaveRun" Content="Salva" Background="#4AE0D0" Foreground="#172032" FontWeight="Bold"/><Button x:Name="FinishRun" Content="Chiudi come vittoria"/></StackPanel></DockPanel>
        <Grid Grid.Row="1"><Grid.ColumnDefinitions><ColumnDefinition Width="0.95*"/><ColumnDefinition Width="16"/><ColumnDefinition Width="1.15*"/></Grid.ColumnDefinitions>
          <StackPanel><Border Background="#1B2030" CornerRadius="14" Padding="20"><StackPanel>
            <TextBlock Text="Contatori" Foreground="#F9B84A" FontSize="12" FontWeight="Bold"/>
            <Grid Margin="0,16,0,8"><Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition/><ColumnDefinition/></Grid.ColumnDefinitions>
              <StackPanel><TextBlock Text="TENTATIVO" Foreground="#8D9AB7" FontSize="10"/><TextBlock x:Name="AttemptValue" Text="1" FontSize="30" FontWeight="Bold"/><Button x:Name="AttemptPlus" Content="+ tentativo"/></StackPanel>
              <StackPanel Grid.Column="1"><TextBlock Text="DECESSI" Foreground="#8D9AB7" FontSize="10"/><TextBlock x:Name="DeathsValue" Text="0" FontSize="30" FontWeight="Bold"/><Button x:Name="DeathsPlus" Content="+ KO"/></StackPanel>
              <StackPanel Grid.Column="2"><TextBlock Text="PB" Foreground="#8D9AB7" FontSize="10"/><TextBlock x:Name="PbValue" Text="0" FontSize="30" FontWeight="Bold"/><Button x:Name="PbPlus" Content="+ PB" Margin="0"/></StackPanel>
            </Grid>
          </StackPanel></Border>
          <Border Background="#1B2030" CornerRadius="14" Padding="20" Margin="0,16,0,0"><StackPanel>
            <TextBlock Text="Note della run" Foreground="#F9B84A" FontSize="12" FontWeight="Bold"/><TextBox x:Name="NotesBox" Height="180" AcceptsReturn="True" TextWrapping="Wrap" VerticalScrollBarVisibility="Auto" Margin="0,14,0,0"/>
            <TextBlock Text="Aggiorna i progressi, poi salva. L'archivio registra data e risultati." Foreground="#AEB8CF" FontSize="11" TextWrapping="Wrap"/>
          </StackPanel></Border></StackPanel>
          <Border Grid.Column="2" Background="#1B2030" CornerRadius="14" Padding="20"><ScrollViewer VerticalScrollBarVisibility="Auto"><StackPanel>
            <TextBlock Text="Badge" Foreground="#F9B84A" FontSize="12" FontWeight="Bold"/><WrapPanel x:Name="BadgeList" Margin="0,10,0,16"/>
            <Separator Background="#43516D"/>
            <TextBlock Text="Traguardi" Foreground="#F9B84A" FontSize="12" FontWeight="Bold" Margin="0,16,0,0"/><WrapPanel x:Name="MilestoneList" Margin="0,10,0,0"/>
          </StackPanel></ScrollViewer></Border>
        </Grid>
      </Grid>
      <Grid x:Name="TeamPanel" Visibility="Collapsed">
        <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="*"/></Grid.RowDefinitions>
        <StackPanel><TextBlock Text="Team live da mGBA" FontSize="24" FontWeight="Bold"/><TextBlock Text="Il tuo Pokémon, letto dal gioco aperto: il bridge di mGBA parte con AVVIA LA ROM." Foreground="#AEB8CF" Margin="0,5,0,18"/></StackPanel>
        <Grid Grid.Row="1"><Grid.ColumnDefinitions><ColumnDefinition Width="0.62*"/><ColumnDefinition Width="16"/><ColumnDefinition Width="1.38*"/></Grid.ColumnDefinitions>
          <Border Background="#1B2030" CornerRadius="14" Padding="22"><StackPanel>
            <TextBlock Text="Lettura in diretta" Foreground="#F9B84A" FontSize="12" FontWeight="Bold"/>
            <Button x:Name="ReadLiveParty" Content="◉  LEGGI LIVE mGBA" Background="#4AE0D0" Foreground="#172032" FontWeight="Bold" FontSize="14" Padding="14,11" Margin="0,20,0,0"/>
            <TextBlock x:Name="TeamStatus" Foreground="#AEB8CF" TextWrapping="Wrap" Margin="0,14,0,0" Text="Premi AVVIA LA ROM, poi LEGGI LIVE mGBA."/>
          </StackPanel></Border>
          <Border Grid.Column="2" Background="#1B2030" CornerRadius="14" Padding="10"><DataGrid x:Name="TeamGrid" AutoGenerateColumns="False" IsReadOnly="True" Background="#1B2030" Foreground="#F6F7FB" BorderThickness="0" RowBackground="#1B2030" AlternatingRowBackground="#20283A"><DataGrid.Columns><DataGridTextColumn Header="#" Binding="{Binding Slot}" Width="40"/><DataGridTextColumn Header="Pokémon" Binding="{Binding Pokemon}" Width="*"/><DataGridTextColumn Header="Livello" Binding="{Binding Livello}" Width="85"/><DataGridTextColumn Header="PS" Binding="{Binding HP}" Width="95"/><DataGridTextColumn Header="Natura" Binding="{Binding Natura}" Width="100"/><DataGridTextColumn Header="Cromatico" Binding="{Binding Cromatico}" Width="95"/></DataGrid.Columns></DataGrid></Border>
        </Grid>
      </Grid>
      <Grid x:Name="HistoryPanel" Visibility="Collapsed">
        <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="*"/></Grid.RowDefinitions>
        <StackPanel><TextBlock Text="Archivio delle run" FontSize="24" FontWeight="Bold"/><TextBlock Text="Tutto è salvato in locale; non viene sincronizzato online." Foreground="#AEB8CF" Margin="0,5,0,18"/></StackPanel>
        <Border Grid.Row="1" Background="#1B2030" CornerRadius="14" Padding="10"><DataGrid x:Name="HistoryGrid" AutoGenerateColumns="False" IsReadOnly="True" Background="#1B2030" Foreground="#F6F7FB" BorderThickness="0" RowBackground="#1B2030" AlternatingRowBackground="#20283A"><DataGrid.Columns><DataGridTextColumn Header="Run" Binding="{Binding Name}" Width="*"/><DataGridTextColumn Header="Modalità" Binding="{Binding Mode}" Width="110"/><DataGridTextColumn Header="Starter" Binding="{Binding Starter}" Width="150"/><DataGridTextColumn Header="Tentativi" Binding="{Binding Attempts}" Width="90"/><DataGridTextColumn Header="Stato" Binding="{Binding Status}" Width="100"/><DataGridTextColumn Header="Ultimo salvataggio" Binding="{Binding Updated}" Width="170"/></DataGrid.Columns></DataGrid></Border>
      </Grid>
    </Grid>
    <DockPanel Grid.Row="2" Grid.ColumnSpan="3" Margin="0,16,0,0"><TextBlock x:Name="Version" Foreground="#75819B" FontSize="11" Margin="0,0,14,0"/><TextBlock Text="Kaizo / Ironmon Run Desk · Il software avvia solo file da te scelti; controlla licenze e regole della tua hack." Foreground="#75819B" FontSize="11"/></DockPanel>
  </Grid>
</Window>
'@

# Lo XAML è in italiano: con l'inglese scelto (TrackerLanguage.ps1) i testi si sostituiscono qui.
if ($global:TrackerLanguage -eq 'en') {
    $staticXamlTextTranslations = @{
        'SALVATAGGIO LOCALE' = 'LOCAL STORAGE'
        'Launcher per la tua ROM + tracker classico di run' = 'Launcher for your ROM + classic run tracker'
        'MODALITÀ' = 'MODE'; 'NESSUNA ROM INCLUSA' = 'NO ROM INCLUDED'
        "Usa una Rossofuoco che possiedi legalmente. Le patch di Poly sono incluse: la ROM della Kaizo si crea sul tuo PC e non viene mai inviata." = "Use a Fire Red you legally own. Poly's patches are included: the Kaizo ROM is built on your PC and never sent anywhere."
        'Pronto a partire' = 'Ready to begin'; 'Imposta una volta i percorsi; restano solo sul tuo PC.' = 'Set the paths once; they stay on your PC only.'
        'Libreria locale' = 'Local library'; 'EMULATORE (.exe)' = 'EMULATOR (.exe)'; 'POKÉMON ROSSOFUOCO USA 1.0 (.gba)' = 'POKÉMON FIRE RED USA 1.0 (.gba)'; 'SETTIMANA DELLA KAIZO' = 'KAIZO WEEK'; 'QUANDO AVVII LA ROM' = 'WHEN LAUNCHING'
        'Inizia una run' = 'START A RUN'; 'NOME DELLA RUN' = 'RUN NAME'; 'Nuova run' = 'New run'; 'ALLENATORE' = 'TRAINER'; 'STARTER / POKÉMON CHIAVE' = 'STARTER / KEY POKÉMON'
        'Tracker classico' = 'Classic tracker'; 'Crea o seleziona una run per iniziare.' = 'Create or select a run to begin.'
        'Contatori' = 'Counters'; 'TENTATIVO' = 'ATTEMPT'; 'DECESSI' = 'FAINTS'; 'Note della run' = 'Run notes'
        "Aggiorna i progressi, poi salva. L'archivio registra data e risultati." = 'Update your progress, then save. The archive records dates and results.'
        'Badge' = 'Badges'; 'Traguardi' = 'Milestones'; 'Team live da mGBA' = 'Live team from mGBA'
        'Il tuo Pokémon, letto dal gioco aperto: il bridge di mGBA parte con AVVIA LA ROM.' = 'Your Pokémon, read from the running game: the mGBA bridge starts with LAUNCH ROM.'
        'Lettura in diretta' = 'Live reading'; 'Premi AVVIA LA ROM, poi LEGGI LIVE mGBA.' = 'Press LAUNCH ROM, then READ LIVE FROM mGBA.'
        'Archivio delle run' = 'Run archive'; 'Tutto è salvato in locale; non viene sincronizzato online.' = 'Everything is stored locally and is never synced online.'
        'Kaizo / Ironmon Run Desk · Il software avvia solo file da te scelti; controlla licenze e regole della tua hack.' = "Kaizo / Ironmon Run Desk · The software only starts files you choose; check your hack’s licenses and rules."
    }
    foreach ($node in @($xaml.SelectNodes('//*[@Text]'))) {
        $text = [string]$node.GetAttribute('Text')
        if ($staticXamlTextTranslations.ContainsKey($text)) { $node.SetAttribute('Text', $staticXamlTextTranslations[$text]) }
    }
    $staticXamlContentTranslations = @{
        '▶  Avvio & ROM' = '▶  Launch & ROM'; '◉  Tracker run' = '◉  Run tracker'; '▦  Team live' = '▦  Live team'; '▤  Archivio run' = '▤  Run archive'
        'Sfoglia' = 'Browse'; 'Scarica mGBA' = 'Download mGBA'; '▶  AVVIA LA ROM' = '▶  LAUNCH ROM'; '＋ CREA E APRI TRACKER' = '＋ CREATE & OPEN TRACKER'
        'Salva' = 'Save'; 'Chiudi come vittoria' = 'Finish as victory'; '+ tentativo' = '+ attempt'; '+ KO' = '+ faint'
        'Copia dei dati…' = 'Back up data…'; 'Ripristina…' = 'Restore…'
        "Riprendi l'ultima run" = 'Resume the last run'; 'Chiedi ogni volta' = 'Ask every time'; 'Comincia una nuova' = 'Start a new run'
        '◉  LEGGI LIVE mGBA' = '◉  READ LIVE FROM mGBA'
    }
    foreach ($node in @($xaml.SelectNodes('//*[@Content]'))) {
        $content = [string]$node.GetAttribute('Content')
        if ($staticXamlContentTranslations.ContainsKey($content)) { $node.SetAttribute('Content', $staticXamlContentTranslations[$content]) }
    }
    $staticXamlTooltipTranslations = @{
        "Seleziona l'eseguibile del tuo emulatore" = 'Select your emulator executable'
        'Apre la pagina ufficiale di mGBA: serve per il tracker in diretta' = 'Opens the official mGBA page: needed for the live tracker'
        'La tua Pokémon Rossofuoco USA 1.0 originale: la ROM della Kaizo si crea da questa, solo sul tuo PC' = 'Your original Pokémon Fire Red USA 1.0: the Kaizo ROM is built from it, only on your PC'
        'Mette in uno ZIP borsa uova, Pokédex, storico, run salvate e preferenze' = 'Puts egg bag, Pokédex, history, saved runs and preferences in a ZIP'
        'Rimette i dati di una copia al posto di quelli di adesso' = 'Puts the data of a copy back in place of the current data'
        "La patch di Poly da giocare: ogni settimana ha la sua ROM e il suo salvataggio" = "The Poly patch to play: each week has its own ROM and save"
        'La run in corso è quella salvata da Auto-save' = 'The current run is the one saved by Auto-save'
    }
    foreach ($node in @($xaml.SelectNodes('//*[@ToolTip]'))) {
        $tooltip = [string]$node.GetAttribute('ToolTip')
        if ($staticXamlTooltipTranslations.ContainsKey($tooltip)) { $node.SetAttribute('ToolTip', $staticXamlTooltipTranslations[$tooltip]) }
    }
    $staticXamlHeaderTranslations = @{ 'Pokémon' = 'Pokemon'; 'Livello' = 'Level'; 'PS' = 'HP'; 'Natura' = 'Nature'; 'Cromatico' = 'Shiny'; 'Modalità' = 'Mode'; 'Tentativi' = 'Attempts'; 'Stato' = 'Status'; 'Ultimo salvataggio' = 'Last saved' }
    foreach ($node in @($xaml.SelectNodes('//*[@Header]'))) {
        $header = [string]$node.GetAttribute('Header')
        if ($staticXamlHeaderTranslations.ContainsKey($header)) { $node.SetAttribute('Header', $staticXamlHeaderTranslations[$header]) }
    }
}

$reader = New-Object System.Xml.XmlNodeReader $xaml
$window = [Windows.Markup.XamlReader]::Load($reader)
$controls = @{}
@('BackupData','RestoreData','LaunchTab','TrackerTab','TeamTab','HistoryTab','ModeBox','PickEmulator','GetMgba','PickFireRed','WeekBox','OnLaunch','EmulatorPath','FireRedPath','StartGame','LaunchStatus','RunName','TrainerName','StarterName','NewRun','LaunchPanel','TrackerPanel','TeamPanel','HistoryPanel','TrackerTitle','TrackerSubtitle','SaveRun','FinishRun','ReadLiveParty','TeamStatus','TeamGrid','AttemptValue','DeathsValue','PbValue','AttemptPlus','DeathsPlus','PbPlus','NotesBox','BadgeList','MilestoneList','HistoryGrid') | ForEach-Object { $controls[$_] = $window.FindName($_) }

# Scelta della lingua in alto a destra: cambiandola il launcher si riapre nella lingua nuova.
$languageBox = New-TrackerLanguageBox -ScriptPath $PSCommandPath -Window $window
$languageBox.Margin = '0,0,12,0'
$window.FindName('HeaderRight').Children.Insert(0, $languageBox)
Show-TrackerVersion $window.FindName('Version') $window

$controls.EmulatorPath.Text = [string]$settings.EmulatorPath
$controls.FireRedPath.Text = [string]$settings.FireRedPath
$controls.OnLaunch.SelectedValue = $settings.OnLaunch
if ($controls.OnLaunch.SelectedIndex -lt 0) { $controls.OnLaunch.SelectedIndex = 0 }
$script:activeRun = $null

function Set-Tab {
    param([ValidateSet('Launch','Tracker','Team','History')]$Tab)
    $controls.LaunchPanel.Visibility = if ($Tab -eq 'Launch') { 'Visible' } else { 'Collapsed' }
    $controls.TrackerPanel.Visibility = if ($Tab -eq 'Tracker') { 'Visible' } else { 'Collapsed' }
    $controls.TeamPanel.Visibility = if ($Tab -eq 'Team') { 'Visible' } else { 'Collapsed' }
    $controls.HistoryPanel.Visibility = if ($Tab -eq 'History') { 'Visible' } else { 'Collapsed' }
    # Le altre schede tornano ai colori dello stile: scritti qui a mano, vincerebbero su quello sotto il mouse.
    foreach ($name in @('LaunchTab','TrackerTab','TeamTab','HistoryTab')) { $controls[$name].ClearValue([System.Windows.Controls.Control]::BackgroundProperty); $controls[$name].ClearValue([System.Windows.Controls.Control]::ForegroundProperty) }
    $controls[($Tab + 'Tab')].Background = '#F9B84A'; $controls[($Tab + 'Tab')].Foreground = '#172032'
    if ($Tab -eq 'History') { Update-History }
}

function Selected-Mode { return ([System.Windows.Controls.ComboBoxItem]$controls.ModeBox.SelectedItem).Content.ToString() }

function Add-TrackChecks {
    param([System.Windows.Controls.WrapPanel]$Target, [string[]]$Values, [string[]]$Checked)
    $Target.Children.Clear()
    foreach ($value in $Values) {
        $check = New-Object System.Windows.Controls.CheckBox
        $check.Content = if ($global:TrackerLanguage -eq 'it' -and $italianTrackNames.ContainsKey($value)) { $italianTrackNames[$value] } else { $value }; $check.Tag = $value; $check.IsChecked = $Checked -contains $value
        $check.Add_Checked({ $script:activeRun.Dirty = $true })
        $check.Add_Unchecked({ $script:activeRun.Dirty = $true })
        [void]$Target.Children.Add($check)
    }
}

function Get-Checked {
    param([System.Windows.Controls.WrapPanel]$Target)
    return @($Target.Children | Where-Object { $_.IsChecked } | ForEach-Object { [string]$_.Tag })
}

function Update-TrackerView {
    if ($null -eq $script:activeRun) { return }
    $controls.TrackerTitle.Text = "$($script:activeRun.Name) · $($script:activeRun.Mode)"
    $controls.TrackerSubtitle.Text = (L 'Allenatore' 'Trainer') + ": $($script:activeRun.Trainer)    ·    Starter: $($script:activeRun.Starter)"
    $controls.AttemptValue.Text = [string]$script:activeRun.Attempts
    $controls.DeathsValue.Text = [string]$script:activeRun.Deaths
    $controls.PbValue.Text = [string]$script:activeRun.Pb
    $controls.NotesBox.Text = [string]$script:activeRun.Notes
    Add-TrackChecks $controls.BadgeList $badges @($script:activeRun.Badges)
    Add-TrackChecks $controls.MilestoneList $milestones @($script:activeRun.Milestones)
}

function Update-History {
    $controls.HistoryGrid.ItemsSource = @($savedRuns | Sort-Object Updated -Descending | Select-Object Name, Mode, Starter, Attempts, @{ n = 'Status'; e = { if ($_.Status -eq 'Victory') { L 'Vittoria' 'Victory' } else { L 'In corso' 'In progress' } } }, Updated)
}

function Save-ActiveRun {
    if ($null -eq $script:activeRun) { [System.Windows.MessageBox]::Show((L 'Crea prima una run.' 'Create a run first.'), 'Run Desk') | Out-Null; return }
    $script:activeRun.Badges = @(Get-Checked $controls.BadgeList)
    $script:activeRun.Milestones = @(Get-Checked $controls.MilestoneList)
    $script:activeRun.Notes = $controls.NotesBox.Text
    $script:activeRun.Updated = Get-Date -Format 'yyyy-MM-dd HH:mm'
    $existing = @($savedRuns | Where-Object { $_.Id -ne $script:activeRun.Id })
    $script:savedRuns = @($existing + $script:activeRun)
    Save-JsonFile $runsPath $script:savedRuns
    $controls.LaunchStatus.Text = (L 'Run salvata alle' 'Run saved at') + " $($script:activeRun.Updated)."
}

function Get-WeekRomPath { param([string]$Week) return Join-Path $appRoot "KaizoOfflineITA-$Week.gba" }

# La run in corso salvata dal bridge accanto alla ROM (log.autosave), se c'è e se l'auto-save non è spento nel tracker.
# Quelle di mGBA 0.11 sono a parte, perché la 0.10 non le apre; la 0.11 invece apre tutte e due, e vale la più recente.
function Get-AutoSavePath { param([string]$Rom, [bool]$New)
    $switch = Join-Path $appRoot 'auto-save.txt'
    if ([IO.File]::Exists($switch) -and [IO.File]::ReadAllText($switch).Trim() -eq 'off') { return }
    $paths = @($Rom -replace '\.gba$', '-autosave.ss0'); if ($New) { $paths += $Rom -replace '\.gba$', '-autosave-0.11.ss0' }
    return $paths | Where-Object { [IO.File]::Exists($_) } | Sort-Object { [IO.File]::GetLastWriteTimeUtc($_) } | Select-Object -Last 1
}

# Riempie la lista delle settimane (la più recente in cima) e seleziona quella delle impostazioni.
function Update-WeekList {
    $script:weekListBusy = $true
    try {
        $controls.WeekBox.ItemsSource = @(Get-KaizoWeeks -WeeksDir $weeksPath | ForEach-Object { [pscustomobject]@{ Week = $_; Label = ([datetime]::ParseExact($_, 'yyyy-MM-dd', $null)).ToString('dd/MM/yyyy') } })
        $controls.WeekBox.DisplayMemberPath = 'Label'
        # Senza una settimana scelta (o se la sua patch non c'è più) si prende la più recente.
        $selected = @($controls.WeekBox.ItemsSource | Where-Object { $_.Week -eq $settings.Week }) + @($controls.WeekBox.ItemsSource) | Select-Object -First 1
        $controls.WeekBox.SelectedItem = $selected
    } finally { $script:weekListBusy = $false }
    if ($selected -and $selected.Week -ne $settings.Week) { Select-Week $selected.Week }
}

function Select-Week {
    param([string]$Week)
    $settings.Week = $Week
    Save-JsonFile $settingsPath $settings
}

function Read-PartyFromLiveBridge {
    $livePath = Join-Path $appRoot 'vbam-live.txt'
    if (-not (Test-Path -LiteralPath $livePath)) {
        $controls.TeamStatus.Foreground = '#FFB6B6'
        $controls.TeamStatus.Text = L 'Nessun dato live ricevuto: premi AVVIA LA ROM e aspetta un secondo.' 'No live data received: press LAUNCH ROM and wait one second.'
        return
    }
    try {
        $data = @{}
        foreach ($line in (Get-Content -LiteralPath $livePath -ErrorAction Stop)) {
            $pair = $line -split '=', 2
            if ($pair.Count -eq 2) { $data[$pair[0]] = $pair[1] }
        }
        if (-not $data.ContainsKey('player') -or [string]::IsNullOrWhiteSpace($data.player)) {
            $detail = if ($data.ContainsKey('diagnostic')) { $data.diagnostic } else { L 'Il bridge non ha trovato un tuo Pokémon valido.' 'The bridge did not find a valid player Pokémon.' }
            throw $detail
        }
        $parts = $data.player -split ',', 14
        if ($parts.Count -lt 14) { throw (L 'Il bridge ha inviato dati live incompleti.' 'The bridge sent incomplete live data.') }
        $natureIndex = [int]$parts[10]
        $liveParty = @([pscustomobject]@{
            Slot = 1
            Pokemon = $parts[0]
            Livello = [int]$parts[2]
            HP = "$($parts[3]) / $($parts[4])"
            Natura = if ($natureIndex -ge 0 -and $natureIndex -lt $natureNames.Count) { Get-TrackerNatureName $natureIndex $natureNames[$natureIndex] } else { '—' }
            Cromatico = if ([int]$parts[11] -eq 1) { L 'Sì' 'Yes' } else { 'No' }
        })
        $controls.TeamGrid.ItemsSource = $liveParty
        $controls.TeamStatus.Foreground = '#7AF4E8'
        $controls.TeamStatus.Text = (L 'Team live aggiornato da mGBA alle' 'Live team updated from mGBA at') + " $(Get-Date -Format 'HH:mm:ss')."
        if ($script:activeRun -and [string]::IsNullOrWhiteSpace($script:activeRun.Starter)) {
            $script:activeRun.Starter = $liveParty[0].Pokemon
            Update-TrackerView
        }
    } catch {
        $controls.TeamGrid.ItemsSource = @()
        $controls.TeamStatus.Foreground = '#FFB6B6'
        $controls.TeamStatus.Text = (L 'Lettura live non riuscita:' 'Live read failed:') + " $($_.Exception.Message)"
    }
}

$controls.LaunchTab.Add_Click({ Set-Tab 'Launch' })
$controls.TrackerTab.Add_Click({ Set-Tab 'Tracker' })
$controls.TeamTab.Add_Click({ Set-Tab 'Team' })
$controls.HistoryTab.Add_Click({ Set-Tab 'History' })
$controls.PickEmulator.Add_Click({
    $dialog = New-Object Microsoft.Win32.OpenFileDialog; $dialog.Filter = L 'Programmi (*.exe)|*.exe|Tutti i file (*.*)|*.*' 'Windows executables (*.exe)|*.exe|All files (*.*)|*.*'
    if ($dialog.ShowDialog()) { $controls.EmulatorPath.Text = $dialog.FileName; $settings.EmulatorPath = $dialog.FileName; Save-JsonFile $settingsPath $settings }
})
$controls.PickFireRed.Add_Click({
    $dialog = New-Object Microsoft.Win32.OpenFileDialog; $dialog.Title = L 'Scegli la tua Pokémon Rossofuoco USA 1.0' 'Choose your Pokémon Fire Red USA 1.0'; $dialog.Filter = L 'ROM GBA (*.gba)|*.gba|Tutti i file (*.*)|*.*' 'GBA ROMs (*.gba)|*.gba|All files (*.*)|*.*'
    if (-not $dialog.ShowDialog()) { return }
    if ((Get-KaizoSha256 ([IO.File]::ReadAllBytes($dialog.FileName))) -ne $KaizoFireRedSha256) {
        [System.Windows.MessageBox]::Show((L 'Questa non è Pokémon Rossofuoco USA 1.0 (BPRE) originale e non modificata.' 'This is not an original, unmodified Pokémon Fire Red USA 1.0 (BPRE).'), 'Run Desk') | Out-Null; return
    }
    $controls.FireRedPath.Text = $dialog.FileName; $settings.FireRedPath = $dialog.FileName; Save-JsonFile $settingsPath $settings
})
$controls.BackupData.Add_Click({
    $dialog = New-Object Microsoft.Win32.SaveFileDialog; $dialog.Filter = 'ZIP (*.zip)|*.zip'; $dialog.Title = L 'Dove salvare la copia dei tuoi dati' 'Where to save the copy of your data'
    $dialog.FileName = "KaizoOfflineITA-dati-$(Get-Date -Format 'yyyy-MM-dd').zip"
    if (-not $dialog.ShowDialog()) { return }
    try {
        if ($script:activeRun -and $script:activeRun.Dirty) { Save-ActiveRun }
        Export-KaizoData $appRoot $dialog.FileName
        [System.Windows.MessageBox]::Show((L 'Copia dei dati salvata in:' 'Copy of your data saved to:') + "`n$($dialog.FileName)", 'Run Desk') | Out-Null
    } catch { [System.Windows.MessageBox]::Show((L 'Copia non riuscita:' 'Copy failed:') + " $($_.Exception.Message)", 'Run Desk') | Out-Null }
})
$controls.RestoreData.Add_Click({
    # Aperti, riscriverebbero i dati rimessi con quelli che hanno in memoria.
    if (Get-CimInstance Win32_Process -Filter "Name = 'mGBA.exe' OR Name = 'mgba-sdl.exe' OR (Name = 'powershell.exe' AND CommandLine LIKE '%LiveOverlay.ps1%')") {
        [System.Windows.MessageBox]::Show((L 'Chiudi mGBA e il tracker, poi riprova.' 'Close mGBA and the tracker, then try again.'), 'Run Desk') | Out-Null; return
    }
    $dialog = New-Object Microsoft.Win32.OpenFileDialog; $dialog.Filter = 'ZIP (*.zip)|*.zip'; $dialog.Title = L 'Scegli la copia da ripristinare' 'Choose the copy to restore'
    if (-not $dialog.ShowDialog()) { return }
    $question = L "Rimettere i dati di $($dialog.SafeFileName)?`n`nPrendono il posto di quelli di adesso, che prima vengono messi in un'altra copia." "Restore the data of $($dialog.SafeFileName)?`n`nThey replace the current data, which is first put in another copy."
    if ([System.Windows.MessageBox]::Show($window, $question, 'Run Desk', 'YesNo', 'Warning') -ne 'Yes') { return }
    try {
        if ($script:activeRun -and $script:activeRun.Dirty) { Save-ActiveRun }
        $previous = Import-KaizoData $appRoot $dialog.FileName
    } catch { [System.Windows.MessageBox]::Show((L 'Ripristino non riuscito:' 'Restore failed:') + " $($_.Exception.Message)", 'Run Desk') | Out-Null; return }
    [System.Windows.MessageBox]::Show((L 'Dati ripristinati. Quelli di prima sono in:' 'Data restored. The previous data is in:') + "`n$previous", 'Run Desk') | Out-Null
    # Il launcher si riapre per rileggere tutto; la run a schermo è di prima e, chiudendo, non deve finire sopra i dati rimessi.
    $script:activeRun = $null
    Start-Process -FilePath powershell.exe -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ('"' + $PSCommandPath + '"'))
    $window.Close()
})
$controls.GetMgba.Add_Click({ Start-Process 'https://mgba.io/downloads.html' })
$controls.WeekBox.Add_SelectionChanged({
    if ($script:weekListBusy -or $null -eq $controls.WeekBox.SelectedItem) { return }
    Select-Week $controls.WeekBox.SelectedItem.Week
    $controls.LaunchStatus.Text = L "Settimana del $($controls.WeekBox.SelectedItem.Label): la sua ROM si crea o si aggiorna con AVVIA LA ROM." "Week of $($controls.WeekBox.SelectedItem.Label): its ROM is built or updated by LAUNCH ROM."
})
$controls.OnLaunch.Add_SelectionChanged({ $settings.OnLaunch = $controls.OnLaunch.SelectedItem.Tag; Save-JsonFile $settingsPath $settings })
$controls.ReadLiveParty.Add_Click({ Read-PartyFromLiveBridge })
$controls.StartGame.Add_Click({
    $emulator = $controls.EmulatorPath.Text; $fireRed = $controls.FireRedPath.Text
    if (-not (Test-Path -LiteralPath $emulator)) { [System.Windows.MessageBox]::Show((L 'Scegli un emulatore valido (.exe).' 'Select a valid emulator (.exe).'), 'Run Desk') | Out-Null; return }
    if (-not (Test-Path -LiteralPath $fireRed)) { [System.Windows.MessageBox]::Show((L 'Scegli la tua Pokémon Rossofuoco USA 1.0 (.gba).' 'Choose your Pokémon Fire Red USA 1.0 (.gba).'), 'Run Desk') | Out-Null; return }
    if (-not $settings.Week) { [System.Windows.MessageBox]::Show((L 'Nessuna patch nella cartella settimane:' 'No patch in the weeks folder:') + " $weeksPath", 'Run Desk') | Out-Null; return }
    # La ROM della settimana si rifà dalla patch (con le nostre modifiche più recenti) insieme alla mappa per il bridge.
    $rom = Get-WeekRomPath $settings.Week
    $autoStart = '"' + (Join-Path $PSScriptRoot 'AutoStartTracker.ps1') + '"'
    # mGBA con questa ROM già aperto (per esempio il tracker chiuso per sbaglio): niente secondo emulatore, si riapre solo il tracker.
    $running = Get-CimInstance Win32_Process -Filter "Name = 'mGBA.exe'" | Where-Object { $_.CommandLine -and $_.CommandLine.Contains($rom) } | Select-Object -First 1
    if ($running) {
        Start-Process -FilePath powershell.exe -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $autoStart, '-ProcessId', $running.ProcessId, '-NoBridge') -WindowStyle Hidden
        $controls.LaunchStatus.Text = L 'mGBA è già aperto con questa ROM: riaperto solo il tracker.' 'mGBA is already running this ROM: only the tracker was reopened.'
        return
    }
    # La ROM comincia sempre una run nuova: per continuare quella di prima mGBA deve aprirsi col suo stato.
    $isMgba = [IO.Path]::GetFileNameWithoutExtension($emulator) -eq 'mGBA'
    # mGBA dalla 0.11 carica il bridge da sé, con --script; alla 0.10 lo carica AutoStartTracker.ps1.
    $version = (Get-Item -LiteralPath $emulator).VersionInfo; $isNew = $isMgba -and [version]"$($version.FileMajorPart).$($version.FileMinorPart)" -ge [version]'0.11'
    $bridge = '"' + (Join-Path $PSScriptRoot 'mGBA-KaizoBridge.lua') + '"'
    $arguments = '"' + $rom + '"'
    if ($isNew) { $arguments = "--script $bridge $arguments" }
    $onLaunch = $controls.OnLaunch.SelectedValue; $resume = $isMgba -and $onLaunch -ne 'new'
    $latest = if ($resume) { Get-AutoSavePath $rom $true }
    $autoSave = if ($resume) { Get-AutoSavePath $rom $isNew }
    if ($latest -ne $autoSave) {
        $when = [IO.File]::GetLastWriteTime($latest)
        $answer = [System.Windows.MessageBox]::Show($window, (L "La run del $($when.ToString('dd/MM/yyyy')) alle $($when.ToString('HH:mm')) è salvata con mGBA 0.11: questo mGBA è più vecchio e non può aprirla. Per riprenderla scegli in EMULATORE l'mGBA della cartella mgba.`n`nVuoi andare avanti lo stesso?" "The run of $($when.ToString('dd/MM/yyyy')) at $($when.ToString('HH:mm')) was saved with mGBA 0.11: this mGBA is older and cannot open it. To resume it, choose the mGBA in the mgba folder under EMULATOR.`n`nDo you want to go on anyway?"), 'Run Desk', 'YesNo', 'Warning')
        if ($answer -ne 'Yes') { return }
    }
    if ($autoSave) {
        $when = [IO.File]::GetLastWriteTime($autoSave)
        $answer = if ($onLaunch -ne 'ask') { 'Yes' } else { [System.Windows.MessageBox]::Show($window, (L "Vuoi riprendere la run del $($when.ToString('dd/MM/yyyy')) alle $($when.ToString('HH:mm'))?`n`nCon No ne comincia una nuova." "Do you want to resume the run of $($when.ToString('dd/MM/yyyy')) at $($when.ToString('HH:mm'))?`n`nNo starts a new one."), 'Run Desk', 'YesNo', 'Question') }
        if ($answer -eq 'Yes') { $arguments = '-t "' + $autoSave + '" ' + $arguments }
    }
    try {
        $window.Cursor = [System.Windows.Input.Cursors]::Wait
        $null = New-KaizoWeekRom -FireRedPath $fireRed -WeeksDir $weeksPath -Week $settings.Week -OutputPath $rom -MapPath $bridgeMapPath -LegacyRomPath $legacyRomPath
    } catch { [System.Windows.MessageBox]::Show((L 'ROM della settimana non creata:' 'Week ROM not built:') + " $($_.Exception.Message)", 'Run Desk') | Out-Null; return }
    finally { $window.Cursor = $null }
    try {
        # Solo nell'mGBA del pacchetto: un altro mGBA ha le impostazioni di chi lo usa. Se il file non si può scrivere il gioco parte lo stesso.
        if ($isNew -and $emulator -eq (Join-Path $PSScriptRoot 'mgba\mGBA.exe')) { try { Set-ControllerKeys (Join-Path $PSScriptRoot 'mgba\config.ini') } catch {} }
        $env:QT_USE_NATIVE_WINDOWS = '1'   # così anche gli slot dei salvataggi hanno un riquadro, che la finestra unica può tenere a sinistra del tracker
        $process = Start-Process -FilePath $emulator -ArgumentList $arguments -PassThru
        $controls.LaunchStatus.Text = (L 'Emulatore avviato:' 'Emulator started:') + " $rom"
        # Poi il bridge (solo nell'mGBA con le finestre, non in mgba-sdl) e il tracker, senza fermare il launcher.
        $auto = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $autoStart, '-ProcessId', $process.Id, '-ScriptPath', $bridge)
        if (-not $isMgba) { $auto += '-NoBridge' }
        if ($isNew) { $auto += '-ByItself' }
        Start-Process -FilePath powershell.exe -ArgumentList $auto -WindowStyle Hidden
    }
    catch { [System.Windows.MessageBox]::Show((L 'Impossibile avviare l''emulatore:' 'Unable to start the emulator:') + " $($_.Exception.Message)", 'Run Desk') | Out-Null }
})
$controls.NewRun.Add_Click({
    $name = $controls.RunName.Text.Trim(); if (-not $name) { $name = L 'Nuova run' 'New run' }
    $script:activeRun = [pscustomobject]@{ Id = [guid]::NewGuid().ToString(); Name = $name; Mode = Selected-Mode; Trainer = $controls.TrainerName.Text.Trim(); Starter = $controls.StarterName.Text.Trim(); Attempts = 1; Deaths = 0; Pb = 0; Badges = @(); Milestones = @(); Notes = ''; Status = 'In progress'; Updated = Get-Date -Format 'yyyy-MM-dd HH:mm'; Dirty = $true }
    Update-TrackerView; Set-Tab 'Tracker'
})
$controls.AttemptPlus.Add_Click({ if ($script:activeRun) { $script:activeRun.Attempts++; $controls.AttemptValue.Text = [string]$script:activeRun.Attempts } })
$controls.DeathsPlus.Add_Click({ if ($script:activeRun) { $script:activeRun.Deaths++; $controls.DeathsValue.Text = [string]$script:activeRun.Deaths } })
$controls.PbPlus.Add_Click({ if ($script:activeRun) { $script:activeRun.Pb++; $controls.PbValue.Text = [string]$script:activeRun.Pb } })
$controls.SaveRun.Add_Click({ Save-ActiveRun })
$controls.FinishRun.Add_Click({ if ($script:activeRun) { $script:activeRun.Status = 'Victory'; Save-ActiveRun; [System.Windows.MessageBox]::Show((L 'Run archiviata come vittoria!' 'Run archived as a victory!'), 'Run Desk') | Out-Null } })
$window.Add_Closing({ if ($script:activeRun -and $script:activeRun.Dirty) { Save-ActiveRun } })

Update-WeekList
Update-History
$window.ShowDialog() | Out-Null
