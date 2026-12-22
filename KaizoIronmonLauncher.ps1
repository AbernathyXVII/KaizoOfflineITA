# Kaizo / Ironmon Run Desk — local Windows launcher and run tracker.
# It bundles mGBA 0.10.5 (mgba/, MPL 2.0) and Poly's weekly patches; it never bundles or uploads ROMs or BIOS files.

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

function Get-UInt16LE {
    param([byte[]]$Bytes, [int]$Offset)
    return [BitConverter]::ToUInt16($Bytes, $Offset)
}

function Get-UInt32LE {
    param([byte[]]$Bytes, [int]$Offset)
    return [BitConverter]::ToUInt32($Bytes, $Offset)
}

# Ordine dei quattro sotto-blocchi di un Pokémon di terza generazione.
$monSubstructureOrders = @(
    [int[]](0,1,2,3), [int[]](0,1,3,2), [int[]](0,2,1,3), [int[]](0,3,1,2), [int[]](0,2,3,1), [int[]](0,3,2,1),
    [int[]](1,0,2,3), [int[]](1,0,3,2), [int[]](2,0,1,3), [int[]](3,0,1,2), [int[]](2,0,3,1), [int[]](3,0,2,1),
    [int[]](1,2,0,3), [int[]](1,3,0,2), [int[]](2,1,0,3), [int[]](3,1,0,2), [int[]](2,3,0,1), [int[]](3,2,0,1),
    [int[]](1,2,3,0), [int[]](1,3,2,0), [int[]](2,1,3,0), [int[]](3,1,2,0), [int[]](2,3,1,0), [int[]](3,2,1,0)
)
$natureNames = @('Hardy','Lonely','Brave','Adamant','Naughty','Bold','Docile','Relaxed','Impish','Lax','Timid','Hasty','Serious','Jolly','Naive','Modest','Mild','Quiet','Bashful','Rash','Calm','Gentle','Sassy','Careful','Quirky')
$speciesNames = @(
    '—','Bulbasaur','Ivysaur','Venusaur','Charmander','Charmeleon','Charizard','Squirtle','Wartortle','Blastoise','Caterpie','Metapod','Butterfree','Weedle','Kakuna','Beedrill','Pidgey','Pidgeotto','Pidgeot','Rattata','Raticate','Spearow','Fearow','Ekans','Arbok','Pikachu','Raichu','Sandshrew','Sandslash','Nidoran♀','Nidorina','Nidoqueen','Nidoran♂','Nidorino','Nidoking','Clefairy','Clefable','Vulpix','Ninetales','Jigglypuff','Wigglytuff','Zubat','Golbat','Oddish','Gloom','Vileplume','Paras','Parasect','Venonat','Venomoth','Diglett','Dugtrio','Meowth','Persian','Psyduck','Golduck','Mankey','Primeape','Growlithe','Arcanine','Poliwag','Poliwhirl','Poliwrath','Abra','Kadabra','Alakazam','Machop','Machoke','Machamp','Bellsprout','Weepinbell','Victreebel','Tentacool','Tentacruel','Geodude','Graveler','Golem','Ponyta','Rapidash','Slowpoke','Slowbro','Magnemite','Magneton','Farfetch''d','Doduo','Dodrio','Seel','Dewgong','Grimer','Muk','Shellder','Cloyster','Gastly','Haunter','Gengar','Onix','Drowzee','Hypno','Krabby','Kingler','Voltorb','Electrode','Exeggcute','Exeggutor','Cubone','Marowak','Hitmonlee','Hitmonchan','Lickitung','Koffing','Weezing','Rhyhorn','Rhydon','Chansey','Tangela','Kangaskhan','Horsea','Seadra','Goldeen','Seaking','Staryu','Starmie','Mr. Mime','Scyther','Jynx','Electabuzz','Magmar','Pinsir','Tauros','Magikarp','Gyarados','Lapras','Ditto','Eevee','Vaporeon','Jolteon','Flareon','Porygon','Omanyte','Omastar','Kabuto','Kabutops','Aerodactyl','Snorlax','Articuno','Zapdos','Moltres','Dratini','Dragonair','Dragonite','Mewtwo','Mew','Chikorita','Bayleef','Meganium','Cyndaquil','Quilava','Typhlosion','Totodile','Croconaw','Feraligatr','Sentret','Furret','Hoothoot','Noctowl','Ledyba','Ledian','Spinarak','Ariados','Crobat','Chinchou','Lanturn','Pichu','Cleffa','Igglybuff','Togepi','Togetic','Natu','Xatu','Mareep','Flaaffy','Ampharos','Bellossom','Marill','Azumarill','Sudowoodo','Politoed','Hoppip','Skiploom','Jumpluff','Aipom','Sunkern','Sunflora','Yanma','Wooper','Quagsire','Espeon','Umbreon','Murkrow','Slowking','Misdreavus','Unown','Wobbuffet','Girafarig','Pineco','Forretress','Dunsparce','Gligar','Steelix','Snubbull','Granbull','Qwilfish','Scizor','Shuckle','Heracross','Sneasel','Teddiursa','Ursaring','Slugma','Magcargo','Swinub','Piloswine','Corsola','Remoraid','Octillery','Delibird','Mantine','Skarmory','Houndour','Houndoom','Kingdra','Phanpy','Donphan','Porygon2','Stantler','Smeargle','Tyrogue','Hitmontop','Smoochum','Elekid','Magby','Miltank','Blissey','Raikou','Entei','Suicune','Larvitar','Pupitar','Tyranitar','Lugia','Ho-Oh','Celebi','Treecko','Grovyle','Sceptile','Torchic','Combusken','Blaziken','Mudkip','Marshtomp','Swampert','Poochyena','Mightyena','Zigzagoon','Linoone','Wurmple','Silcoon','Beautifly','Cascoon','Dustox','Lotad','Lombre','Ludicolo','Seedot','Nuzleaf','Shiftry','Taillow','Swellow','Wingull','Pelipper','Ralts','Kirlia','Gardevoir','Surskit','Masquerain','Shroomish','Breloom','Slakoth','Vigoroth','Slaking','Nincada','Ninjask','Shedinja','Whismur','Loudred','Exploud','Makuhita','Hariyama','Azurill','Nosepass','Skitty','Delcatty','Sableye','Mawile','Aron','Lairon','Aggron','Meditite','Medicham','Electrike','Manectric','Plusle','Minun','Volbeat','Illumise','Roselia','Gulpin','Swalot','Carvanha','Sharpedo','Wailmer','Wailord','Numel','Camerupt','Torkoal','Spoink','Grumpig','Spinda','Trapinch','Vibrava','Flygon','Cacnea','Cacturne','Swablu','Altaria','Zangoose','Seviper','Lunatone','Solrock','Barboach','Whiscash','Corphish','Crawdaunt','Baltoy','Claydol','Lileep','Cradily','Anorith','Armaldo','Feebas','Milotic','Castform','Kecleon','Shuppet','Banette','Duskull','Dusclops','Tropius','Chimecho','Absol','Wynaut','Snorunt','Glalie','Spheal','Sealeo','Walrein','Clamperl','Huntail','Gorebyss','Relicanth','Luvdisc','Bagon','Shelgon','Salamence','Beldum','Metang','Metagross','Regirock','Regice','Registeel','Latias','Latios','Kyogre','Groudon','Rayquaza','Jirachi','Deoxys'
)

function Get-FireRedParty {
    param([Parameter(Mandatory)][string]$Path)

    $save = [IO.File]::ReadAllBytes($Path)
    if ($save.Length -lt 0x1C000) { throw 'This does not appear to be a 128 KiB FireRed Flash save (.sav).' }

    $slots = @()
    for ($slot = 0; $slot -lt 2; $slot++) {
        $sections = @{}
        $counters = @()
        for ($physicalSector = 0; $physicalSector -lt 14; $physicalSector++) {
            $sectorOffset = (($slot * 14) + $physicalSector) * 0x1000
            $sectionId = Get-UInt16LE $save ($sectorOffset + 0xFF4)
            $signature = Get-UInt32LE $save ($sectorOffset + 0xFF8)
            if ($sectionId -le 13 -and $signature -eq [uint32]0x08012025) {
                $chunk = New-Object byte[] 0xF80
                [Array]::Copy($save, $sectorOffset, $chunk, 0, 0xF80)
                $sections[$sectionId] = $chunk
                $counters += Get-UInt32LE $save ($sectorOffset + 0xFFC)
            }
        }
        if ((0..4 | Where-Object { -not $sections.ContainsKey($_) }).Count -eq 0) {
            $slots += [pscustomobject]@{ Sections = $sections; Counter = [uint32](($counters | Measure-Object -Maximum).Maximum) }
        }
    }
    if ($slots.Count -eq 0) { throw 'No valid FireRed save was found. Save in-game, then try again.' }

    $current = $slots | Sort-Object Counter -Descending | Select-Object -First 1
    [byte[]]$block1 = $current.Sections[1]
    $partyCount = [Math]::Min([int]$block1[0x34], 6)
    if ($partyCount -lt 1) { throw 'The save does not contain any party Pokémon yet.' }

    $party = @()
    for ($slotIndex = 0; $slotIndex -lt $partyCount; $slotIndex++) {
        $mon = New-Object byte[] 100
        [Array]::Copy($block1, 0x38 + ($slotIndex * 100), $mon, 0, 100)
        [uint32]$personality = Get-UInt32LE $mon 0
        [uint32]$otId = Get-UInt32LE $mon 4
        if ($personality -eq 0) { continue }

        [uint32]$key = $personality -bxor $otId
        $decrypted = New-Object byte[] 48
        for ($offset = 0; $offset -lt 48; $offset += 4) {
            [uint32]$word = (Get-UInt32LE $mon (0x20 + $offset)) -bxor $key
            [Array]::Copy([BitConverter]::GetBytes($word), 0, $decrypted, $offset, 4)
        }
        $sum = 0
        for ($offset = 0; $offset -lt 48; $offset += 2) { $sum = ($sum + (Get-UInt16LE $decrypted $offset)) -band 0xFFFF }
        if ($sum -ne (Get-UInt16LE $mon 0x1C)) { continue }

        $growthPosition = [Array]::IndexOf([int[]]$monSubstructureOrders[$personality % 24], 0)
        $species = Get-UInt16LE $decrypted ($growthPosition * 12)
        if ($species -eq 0) { continue }
        $name = if ($species -lt $speciesNames.Count) { $speciesNames[$species] } else { "Species #$species" }
        $hp = Get-UInt16LE $mon 0x56
        $maxHp = Get-UInt16LE $mon 0x58
        $shinyValue = (($otId -band 0xFFFF) -bxor ($otId -shr 16) -bxor ($personality -band 0xFFFF) -bxor ($personality -shr 16))
        $party += [pscustomobject]@{
            Slot = $slotIndex + 1
            Pokemon = $name
            Livello = [int]$mon[0x54]
            HP = "$hp / $maxHp"
            Natura = Get-TrackerNatureName ($personality % 25) $natureNames[$personality % 25]
            Cromatico = if ($shinyValue -lt 8) { L 'Sì' 'Yes' } else { 'No' }
        }
    }
    if ($party.Count -eq 0) { throw (L 'La squadra è stata trovata, ma i suoi dati non superano il controllo: verifica che sia un .sav di Rossofuoco.' 'The party was found, but its data failed the integrity check. Verify that this is a FireRed .sav.') }
    return $party
}

$settings = Read-JsonFile $settingsPath ([pscustomobject]@{ EmulatorPath = ''; FireRedPath = ''; SavePath = ''; Week = '' })
# Un settings.json scritto senza qualche voce: assegnarla dopo darebbe errore, quindi la aggiungiamo vuota.
foreach ($name in 'EmulatorPath', 'FireRedPath', 'SavePath', 'Week') { if (-not $settings.PSObject.Properties[$name]) { $settings | Add-Member -NotePropertyName $name -NotePropertyValue '' } }
# Senza un emulatore scelto (o se non esiste più) si usa l'mGBA del pacchetto.
$bundledMgba = Join-Path $PSScriptRoot 'mgba\mGBA.exe'
if (-not ($settings.EmulatorPath -and (Test-Path -LiteralPath $settings.EmulatorPath)) -and (Test-Path -LiteralPath $bundledMgba)) { $settings.EmulatorPath = $bundledMgba }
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
    <Style TargetType="Button">
      <Setter Property="Background" Value="#2A334A"/><Setter Property="Foreground" Value="#F6F7FB"/>
      <Setter Property="BorderBrush" Value="#43516D"/><Setter Property="Padding" Value="13,8"/>
      <Setter Property="Margin" Value="0,0,8,0"/><Setter Property="Cursor" Value="Hand"/>
    </Style>
    <Style TargetType="TextBox"><Setter Property="Background" Value="#111722"/><Setter Property="Foreground" Value="#F6F7FB"/><Setter Property="BorderBrush" Value="#43516D"/><Setter Property="Padding" Value="8,6"/><Setter Property="Margin" Value="0,4,0,9"/></Style>
    <Style TargetType="ComboBox"><Setter Property="Background" Value="#111722"/><Setter Property="Foreground" Value="#F6F7FB"/><Setter Property="BorderBrush" Value="#43516D"/><Setter Property="Padding" Value="6"/><Setter Property="Margin" Value="0,4,0,9"/></Style>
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
        <Button x:Name="TeamTab" Content="▦  Team live / .sav" HorizontalContentAlignment="Left"/>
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
            <TextBlock Text="SETTIMANA DELLA KAIZO" Foreground="#AEB8CF" FontSize="11" FontWeight="Bold"/>
            <ComboBox x:Name="WeekBox" Margin="0,4,0,6" Foreground="#172032" FontWeight="Bold" ToolTip="La patch di Poly da giocare: ogni settimana ha la sua ROM e il suo salvataggio"/>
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
        <StackPanel><TextBlock Text="Team dal .sav o da mGBA" FontSize="24" FontWeight="Bold"/><TextBlock Text="Per ROM senza salvataggi usa la lettura live: il bridge di mGBA parte con AVVIA LA ROM." Foreground="#AEB8CF" Margin="0,5,0,18"/></StackPanel>
        <Grid Grid.Row="1"><Grid.ColumnDefinitions><ColumnDefinition Width="0.62*"/><ColumnDefinition Width="16"/><ColumnDefinition Width="1.38*"/></Grid.ColumnDefinitions>
          <Border Background="#1B2030" CornerRadius="14" Padding="22"><StackPanel>
            <TextBlock Text="Fonte locale" Foreground="#F9B84A" FontSize="12" FontWeight="Bold"/>
            <TextBlock Text="FILE .sav" Margin="0,20,0,0" Foreground="#AEB8CF" FontSize="11" FontWeight="Bold"/>
            <DockPanel><Button x:Name="PickSaveFromTeam" Content="Sfoglia" DockPanel.Dock="Right" Margin="8,4,0,9"/><TextBox x:Name="SavePathFromTeam" IsReadOnly="True" ToolTip="Seleziona il file .sav creato da VisualBoyAdvance-M"/></DockPanel>
            <Button x:Name="ReadParty" Content="↻  LEGGI TEAM DAL .SAV" Background="#4AE0D0" Foreground="#172032" FontWeight="Bold" FontSize="14" Padding="14,11" Margin="0,13,0,0"/>
            <Button x:Name="ReadLiveParty" Content="◉  LEGGI LIVE mGBA" FontWeight="Bold" FontSize="14" Padding="14,11" Margin="0,8,0,0"/>
            <TextBlock x:Name="TeamStatus" Foreground="#AEB8CF" TextWrapping="Wrap" Margin="0,14,0,0" Text="Scegli un .sav oppure premi AVVIA LA ROM, poi usa il pulsante corrispondente."/>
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
        'Libreria locale' = 'Local library'; 'EMULATORE (.exe)' = 'EMULATOR (.exe)'; 'POKÉMON ROSSOFUOCO USA 1.0 (.gba)' = 'POKÉMON FIRE RED USA 1.0 (.gba)'; 'SETTIMANA DELLA KAIZO' = 'KAIZO WEEK'
        'Inizia una run' = 'START A RUN'; 'NOME DELLA RUN' = 'RUN NAME'; 'Nuova run' = 'New run'; 'ALLENATORE' = 'TRAINER'; 'STARTER / POKÉMON CHIAVE' = 'STARTER / KEY POKÉMON'
        'Tracker classico' = 'Classic tracker'; 'Crea o seleziona una run per iniziare.' = 'Create or select a run to begin.'
        'Contatori' = 'Counters'; 'TENTATIVO' = 'ATTEMPT'; 'DECESSI' = 'FAINTS'; 'Note della run' = 'Run notes'
        "Aggiorna i progressi, poi salva. L'archivio registra data e risultati." = 'Update your progress, then save. The archive records dates and results.'
        'Badge' = 'Badges'; 'Traguardi' = 'Milestones'; 'Team dal .sav o da mGBA' = 'Team from .sav or mGBA'
        'Per ROM senza salvataggi usa la lettura live: il bridge di mGBA parte con AVVIA LA ROM.' = 'For ROMs without saves use live reading: the mGBA bridge starts with LAUNCH ROM.'
        'Fonte locale' = 'Local source'; 'Scegli un .sav oppure premi AVVIA LA ROM, poi usa il pulsante corrispondente.' = 'Choose a .sav or press LAUNCH ROM, then use the matching button.'
        'Archivio delle run' = 'Run archive'; 'Tutto è salvato in locale; non viene sincronizzato online.' = 'Everything is stored locally and is never synced online.'
        'Kaizo / Ironmon Run Desk · Il software avvia solo file da te scelti; controlla licenze e regole della tua hack.' = "Kaizo / Ironmon Run Desk · The software only starts files you choose; check your hack’s licenses and rules."
    }
    foreach ($node in @($xaml.SelectNodes('//*[@Text]'))) {
        $text = [string]$node.GetAttribute('Text')
        if ($staticXamlTextTranslations.ContainsKey($text)) { $node.SetAttribute('Text', $staticXamlTextTranslations[$text]) }
    }
    $staticXamlContentTranslations = @{
        '▶  Avvio & ROM' = '▶  Launch & ROM'; '◉  Tracker run' = '◉  Run tracker'; '▦  Team live / .sav' = '▦  Live team / .sav'; '▤  Archivio run' = '▤  Run archive'
        'Sfoglia' = 'Browse'; 'Scarica mGBA' = 'Download mGBA'; '▶  AVVIA LA ROM' = '▶  LAUNCH ROM'; '＋ CREA E APRI TRACKER' = '＋ CREATE & OPEN TRACKER'
        'Salva' = 'Save'; 'Chiudi come vittoria' = 'Finish as victory'; '+ tentativo' = '+ attempt'; '+ KO' = '+ faint'
        'Copia dei dati…' = 'Back up data…'; 'Ripristina…' = 'Restore…'
        '↻  LEGGI TEAM DAL .SAV' = '↻  READ TEAM FROM .SAV'; '◉  LEGGI LIVE mGBA' = '◉  READ LIVE FROM mGBA'
    }
    foreach ($node in @($xaml.SelectNodes('//*[@Content]'))) {
        $content = [string]$node.GetAttribute('Content')
        if ($staticXamlContentTranslations.ContainsKey($content)) { $node.SetAttribute('Content', $staticXamlContentTranslations[$content]) }
    }
    $staticXamlTooltipTranslations = @{
        "Seleziona l'eseguibile del tuo emulatore" = 'Select your emulator executable'
        'Seleziona il file .sav creato da VisualBoyAdvance-M' = 'Select the .sav file created by VisualBoyAdvance-M'
        'Apre la pagina ufficiale di mGBA: serve per il tracker in diretta' = 'Opens the official mGBA page: needed for the live tracker'
        'La tua Pokémon Rossofuoco USA 1.0 originale: la ROM della Kaizo si crea da questa, solo sul tuo PC' = 'Your original Pokémon Fire Red USA 1.0: the Kaizo ROM is built from it, only on your PC'
        'Mette in uno ZIP borsa uova, Pokédex, storico, run salvate e preferenze' = 'Puts egg bag, Pokédex, history, saved runs and preferences in a ZIP'
        'Rimette i dati di una copia al posto di quelli di adesso' = 'Puts the data of a copy back in place of the current data'
        "La patch di Poly da giocare: ogni settimana ha la sua ROM e il suo salvataggio" = "The Poly patch to play: each week has its own ROM and save"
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
@('BackupData','RestoreData','LaunchTab','TrackerTab','TeamTab','HistoryTab','ModeBox','PickEmulator','GetMgba','PickFireRed','WeekBox','PickSaveFromTeam','EmulatorPath','FireRedPath','SavePathFromTeam','StartGame','LaunchStatus','RunName','TrainerName','StarterName','NewRun','LaunchPanel','TrackerPanel','TeamPanel','HistoryPanel','TrackerTitle','TrackerSubtitle','SaveRun','FinishRun','ReadParty','ReadLiveParty','TeamStatus','TeamGrid','AttemptValue','DeathsValue','PbValue','AttemptPlus','DeathsPlus','PbPlus','NotesBox','BadgeList','MilestoneList','HistoryGrid') | ForEach-Object { $controls[$_] = $window.FindName($_) }

# Scelta della lingua in alto a destra: cambiandola il launcher si riapre nella lingua nuova.
$languageBox = New-TrackerLanguageBox -ScriptPath $PSCommandPath -Window $window
$languageBox.Margin = '0,0,12,0'; $languageBox.Foreground = '#172032'
$window.FindName('HeaderRight').Children.Insert(0, $languageBox)
Show-TrackerVersion $window.FindName('Version')

$controls.EmulatorPath.Text = [string]$settings.EmulatorPath
$controls.FireRedPath.Text = [string]$settings.FireRedPath
$controls.SavePathFromTeam.Text = [string]$settings.SavePath
$script:activeRun = $null

function Set-Tab {
    param([ValidateSet('Launch','Tracker','Team','History')]$Tab)
    $controls.LaunchPanel.Visibility = if ($Tab -eq 'Launch') { 'Visible' } else { 'Collapsed' }
    $controls.TrackerPanel.Visibility = if ($Tab -eq 'Tracker') { 'Visible' } else { 'Collapsed' }
    $controls.TeamPanel.Visibility = if ($Tab -eq 'Team') { 'Visible' } else { 'Collapsed' }
    $controls.HistoryPanel.Visibility = if ($Tab -eq 'History') { 'Visible' } else { 'Collapsed' }
    foreach ($name in @('LaunchTab','TrackerTab','TeamTab','HistoryTab')) { $controls[$name].Background = '#2A334A'; $controls[$name].Foreground = '#F6F7FB' }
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

function Set-SavePath {
    param([string]$Path)
    $settings.SavePath = $Path
    $controls.SavePathFromTeam.Text = $Path
    Save-JsonFile $settingsPath $settings
}

function Get-WeekRomPath { param([string]$Week) return Join-Path $appRoot "KaizoOfflineITA-$Week.gba" }

# La run in corso salvata dal bridge accanto alla ROM (log.autosave), se c'è e se l'auto-save non è spento nel tracker.
function Get-AutoSavePath { param([string]$Rom)
    $path = $Rom -replace '\.gba$', '-autosave.ss0'; $switch = Join-Path $appRoot 'auto-save.txt'
    if ([IO.File]::Exists($path) -and -not ([IO.File]::Exists($switch) -and [IO.File]::ReadAllText($switch).Trim() -eq 'off')) { return $path }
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
    # Il .sav della settimana, per leggere il team dal salvataggio.
    Set-SavePath ([IO.Path]::ChangeExtension((Get-WeekRomPath $Week), '.sav'))
}

function Read-PartyFromSave {
    $savePath = $controls.SavePathFromTeam.Text
    if (-not (Test-Path -LiteralPath $savePath)) {
        $controls.TeamStatus.Foreground = '#FFB6B6'
        $controls.TeamStatus.Text = L 'Scegli prima un file .sav valido.' 'Select a valid .sav file first.'
        return
    }
    try {
        $party = @(Get-FireRedParty -Path $savePath)
        $controls.TeamGrid.ItemsSource = $party
        $controls.TeamStatus.Foreground = '#7AF4E8'
        $controls.TeamStatus.Text = L "Team aggiornato: $($party.Count) Pokémon letti alle $(Get-Date -Format 'HH:mm:ss'). Se hai appena preso un Pokémon, salva nel gioco e premi di nuovo Leggi team." "Team updated: $($party.Count) Pokémon read at $(Get-Date -Format 'HH:mm:ss'). If you have just obtained a Pokémon, save in-game and click Read team again."
        if ($script:activeRun -and [string]::IsNullOrWhiteSpace($script:activeRun.Starter) -and $party.Count -gt 0) {
            $script:activeRun.Starter = $party[0].Pokemon
            Update-TrackerView
        }
    } catch {
        $controls.TeamGrid.ItemsSource = @()
        $controls.TeamStatus.Foreground = '#FFB6B6'
        $controls.TeamStatus.Text = (L 'Lettura non riuscita:' 'Read failed:') + " $($_.Exception.Message)"
    }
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
$pickSave = {
    $dialog = New-Object Microsoft.Win32.OpenFileDialog; $dialog.Filter = L 'Salvataggi GBA (*.sav)|*.sav|Tutti i file (*.*)|*.*' 'GBA saves (*.sav)|*.sav|All files (*.*)|*.*'
    if ($dialog.ShowDialog()) { Set-SavePath $dialog.FileName }
}
$controls.PickSaveFromTeam.Add_Click($pickSave)
$controls.ReadParty.Add_Click({ Read-PartyFromSave })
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
    $arguments = '"' + $rom + '"'
    $autoSave = if ($isMgba) { Get-AutoSavePath $rom }
    if ($autoSave) {
        $when = [IO.File]::GetLastWriteTime($autoSave)
        $answer = [System.Windows.MessageBox]::Show($window, (L "Vuoi riprendere la run del $($when.ToString('dd/MM/yyyy')) alle $($when.ToString('HH:mm'))?`n`nCon No ne comincia una nuova." "Do you want to resume the run of $($when.ToString('dd/MM/yyyy')) at $($when.ToString('HH:mm'))?`n`nNo starts a new one."), 'Run Desk', 'YesNo', 'Question')
        if ($answer -eq 'Yes') { $arguments = '-t "' + $autoSave + '" ' + $arguments }
    }
    try {
        $window.Cursor = [System.Windows.Input.Cursors]::Wait
        $null = New-KaizoWeekRom -FireRedPath $fireRed -WeeksDir $weeksPath -Week $settings.Week -OutputPath $rom -MapPath $bridgeMapPath -LegacyRomPath $legacyRomPath
    } catch { [System.Windows.MessageBox]::Show((L 'ROM della settimana non creata:' 'Week ROM not built:') + " $($_.Exception.Message)", 'Run Desk') | Out-Null; return }
    finally { $window.Cursor = $null }
    try {
        $process = Start-Process -FilePath $emulator -ArgumentList $arguments -PassThru
        $controls.LaunchStatus.Text = (L 'Emulatore avviato:' 'Emulator started:') + " $rom"
        # Poi il bridge (solo nell'mGBA con le finestre, non in mgba-sdl) e il tracker, senza fermare il launcher.
        $auto = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $autoStart, '-ProcessId', $process.Id, '-ScriptPath', ('"' + (Join-Path $PSScriptRoot 'mGBA-KaizoBridge.lua') + '"'))
        if (-not $isMgba) { $auto += '-NoBridge' }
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
