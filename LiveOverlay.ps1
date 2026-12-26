# Kaizo / Ironmon Run Desk — overlay locale per stream.
# Riceve dati dal bridge Lua di VisualBoyAdvance-M; non legge né modifica ROM o salvataggi.

Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase
. (Join-Path $PSScriptRoot 'TrackerLanguage.ps1')
. (Join-Path $PSScriptRoot 'TrackerVersion.ps1')
. (Join-Path $PSScriptRoot 'TrackerBackground.ps1')
. (Join-Path $PSScriptRoot 'MgbaDock.ps1')
. (Join-Path $PSScriptRoot 'TrackerRunEnd.ps1')
# Si cerca subito: se mGBA viene chiuso mentre il tracker si sta aprendo, si chiude anche lui. AutoStartTracker.ps1 aggiunge
# «mGBA» quando lo apre per mGBA: se a questo punto è già stato chiuso, il tracker non si apre.
$mgbaWindow = [MgbaDockNative]::Find([int]$env:KAIZO_MGBA)
if ($args[1] -eq 'mGBA' -and $mgbaWindow -eq [IntPtr]::Zero) { return }

$appRoot = Join-Path $env:LOCALAPPDATA 'KaizoIronmonRunDesk'
# Finestra unica: si può se mGBA è già aperto e disegna il gioco in un riquadro suo (col driver «Software (Qt)» solo se l'ha aperto il launcher); se no il tracker si aggancia.
$singlePath = Join-Path $appRoot 'single-window.txt'
$canJoin = [MgbaDockNative]::FindPane($mgbaWindow) -ne [IntPtr]::Zero
$joined = $canJoin -and (Read-TrackerSwitch $singlePath)
# Lì dentro si disegna in pixel veri come mGBA, se no su uno schermo con un'altra scala le misure non tornano. Va detto a Windows prima che nasca WPF.
if ($joined) { [void][MgbaDockNative]::SetThreadDpiAwarenessContext([IntPtr](-4)) }
$livePath = Join-Path $appRoot 'vbam-live.txt'
$resetRequestPath = Join-Path $appRoot 'reset-request.txt'
$spriteCachePath = Join-Path $appRoot 'home-sprites'
New-Item -ItemType Directory -Force -Path $appRoot | Out-Null
New-Item -ItemType Directory -Force -Path $spriteCachePath | Out-Null
Remove-Item -LiteralPath $resetRequestPath -Force -ErrorAction SilentlyContinue
Remove-Item -LiteralPath (Join-Path $appRoot 'retry-request.txt') -Force -ErrorAction SilentlyContinue
Remove-Item -LiteralPath (Join-Path $appRoot 'egg-request.txt') -Force -ErrorAction SilentlyContinue
# Un file dell'ultima run può restare qui dopo la chiusura di mGBA. L'overlay
# lo ignora finché il bridge della sessione corrente non ne scrive uno nuovo.
$overlayStartedUtc = [DateTime]::UtcNow
$bridgeStaleAfterSeconds = 10
$missingPlayerSinceUtc = $null
$missingEnemySinceUtc = $null
$lastPlayerMoveSignature = $null
$lastPlayerMoves = @()
$lastEnemyMoveSignature = $null
$lastEnemyMoves = @()
$selectedMove = $null

$natures = @('Hardy','Lonely','Brave','Adamant','Naughty','Bold','Docile','Relaxed','Impish','Lax','Timid','Hasty','Serious','Jolly','Naive','Modest','Mild','Quiet','Bashful','Rash','Calm','Gentle','Sassy','Careful','Quirky')
$natureStatChanges = @{
    1 = @{ Up = 'Atk'; Down = 'Def' }; 2 = @{ Up = 'Atk'; Down = 'Spe' }; 3 = @{ Up = 'Atk'; Down = 'Spa' }; 4 = @{ Up = 'Atk'; Down = 'Spd' }
    5 = @{ Up = 'Def'; Down = 'Atk' }; 7 = @{ Up = 'Def'; Down = 'Spe' }; 8 = @{ Up = 'Def'; Down = 'Spa' }; 9 = @{ Up = 'Def'; Down = 'Spd' }
    10 = @{ Up = 'Spe'; Down = 'Atk' }; 11 = @{ Up = 'Spe'; Down = 'Def' }; 13 = @{ Up = 'Spe'; Down = 'Spa' }; 14 = @{ Up = 'Spe'; Down = 'Spd' }
    15 = @{ Up = 'Spa'; Down = 'Atk' }; 16 = @{ Up = 'Spa'; Down = 'Def' }; 17 = @{ Up = 'Spa'; Down = 'Spe' }; 19 = @{ Up = 'Spa'; Down = 'Spd' }
    20 = @{ Up = 'Spd'; Down = 'Atk' }; 21 = @{ Up = 'Spd'; Down = 'Def' }; 22 = @{ Up = 'Spd'; Down = 'Spe' }; 23 = @{ Up = 'Spd'; Down = 'Spa' }
}
# Nomi della tabella mosse espansa usata dalla ROM Poly. Manteniamo il codice
# come fallback per eventuali mosse non ancora presenti nel dizionario.
$moveNames = @{ '631' = 'Strength Sap'; '778' = 'Take Heart'; '811' = 'Trailblaze'; '813' = 'Hyper Drill' }
$moveDescriptions = @()
$moveDescriptionDataPath = Join-Path $PSScriptRoot 'MoveDescriptionData.ps1'
if (Test-Path -LiteralPath $moveDescriptionDataPath) { . $moveDescriptionDataPath }
$pokemonTypeByKey = @{}
$pokemonTypeDataPath = Join-Path $PSScriptRoot 'PokemonTypeData.ps1'
if (Test-Path -LiteralPath $pokemonTypeDataPath) { . $pokemonTypeDataPath }
$pokemonSpriteIdByKey = @{}
$pokemonSpriteDataPath = Join-Path $PSScriptRoot 'PokemonSpriteData.ps1'
if (Test-Path -LiteralPath $pokemonSpriteDataPath) { . $pokemonSpriteDataPath }
$pokemonHomeMenuForms = @{}
$pokemonHomeMenuDataPath = Join-Path $PSScriptRoot 'HomeMenuSpriteData.ps1'
if (Test-Path -LiteralPath $pokemonHomeMenuDataPath) { . $pokemonHomeMenuDataPath }
$romSpeciesSpriteData = @{}
$romSpeciesSpriteDataPath = Join-Path $PSScriptRoot 'RomSpeciesSpriteData.ps1'
if (Test-Path -LiteralPath $romSpeciesSpriteDataPath) { . $romSpeciesSpriteDataPath }
$pokemonTypeLookupCache = @{}
$pokemonSpriteLookupCache = @{}
# Matrice standard dei tipi: per ogni tipo attaccante, i difensori a cui
# infligge rispettivamente danno doppio, dimezzato o nullo.
$typeMatchups = @{
    Normal   = @('', 'Rock Steel', 'Ghost')
    Fire     = @('Grass Ice Bug Steel', 'Fire Water Rock Dragon', '')
    Water    = @('Fire Ground Rock', 'Water Grass Dragon', '')
    Electric = @('Water Flying', 'Electric Grass Dragon', 'Ground')
    Grass    = @('Water Ground Rock', 'Fire Grass Poison Flying Bug Dragon Steel', '')
    Ice      = @('Grass Ground Flying Dragon', 'Fire Water Ice Steel', '')
    Fighting = @('Normal Ice Rock Dark Steel', 'Poison Flying Psychic Bug Fairy', 'Ghost')
    Poison   = @('Grass Fairy', 'Poison Ground Rock Ghost', 'Steel')
    Ground   = @('Fire Electric Poison Rock Steel', 'Grass Bug', 'Flying')
    Flying   = @('Grass Fighting Bug', 'Electric Rock Steel', '')
    Psychic  = @('Fighting Poison', 'Psychic Steel', 'Dark')
    Bug      = @('Grass Psychic Dark', 'Fire Fighting Poison Flying Ghost Steel Fairy', '')
    Rock     = @('Fire Ice Flying Bug', 'Fighting Ground Steel', '')
    Ghost    = @('Psychic Ghost', 'Dark', 'Normal')
    Dragon   = @('Dragon', 'Steel', 'Fairy')
    Dark     = @('Psychic Ghost', 'Fighting Dark Fairy', '')
    Steel    = @('Ice Rock Fairy', 'Fire Water Electric Steel', '')
    Fairy    = @('Fighting Dragon Dark', 'Fire Poison Steel', '')
}
$abilityNames = @()
$abilityDataPath = Join-Path $PSScriptRoot 'AbilityData.ps1'
if (Test-Path -LiteralPath $abilityDataPath) { . $abilityDataPath }
$abilityDescriptions = @()
$abilityDescriptionDataPath = Join-Path $PSScriptRoot 'AbilityDescriptionData.ps1'
if (Test-Path -LiteralPath $abilityDescriptionDataPath) { . $abilityDescriptionDataPath }
# Palette esatta Scarlet/Violet indicata da Bulbapedia per i tipi di mossa.
$moveTypeColors = @{
    'Normal' = '#9FA19F'; 'Fighting' = '#FF8000'; 'Flying' = '#81B9EF'; 'Poison' = '#9141CB'
    'Ground' = '#915121'; 'Rock' = '#AFA981'; 'Bug' = '#91A119'; 'Ghost' = '#704170'
    'Steel' = '#60A1B8'; 'Fire' = '#E62829'; 'Water' = '#2980EF'; 'Grass' = '#3FA129'
    'Electric' = '#FAC000'; 'Psychic' = '#EF4179'; 'Ice' = '#3DCEF3'; 'Dragon' = '#5060E1'
    'Dark' = '#624D4E'; 'Fairy' = '#EF70EF'; 'Stellar' = '#40B5A5'
}
$moveCategoryNames = @{ 'Physical' = 'Fisica'; 'Special' = 'Speciale'; 'Status' = 'Stato' }
$moveCategoryColors = @{ 'Physical' = '#FF9D69'; 'Special' = '#81B9EF'; 'Status' = '#B9C6DE' }

[xml]$xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        Title="Kaizo Live Overlay" Width="1100" Height="850" MinWidth="980" MinHeight="740"
        Background="{DynamicResource Bg}" Foreground="#F7F8FF" Topmost="False" WindowStartupLocation="CenterScreen">
  <Window.Resources>
    <Style TargetType="TextBlock"><Setter Property="FontFamily" Value="Consolas"/></Style>
    <!-- Sotto il mouse i pulsanti hanno lo sfondo chiaro di Windows: lì il testo è scuro. -->
    <Style TargetType="Button"><Setter Property="FontFamily" Value="Consolas"/><Setter Property="Background" Value="#17243A"/><Setter Property="Foreground" Value="#F7F8FF"/><Setter Property="BorderBrush" Value="#60708C"/><Setter Property="Padding" Value="9,5"/><Setter Property="Cursor" Value="Hand"/><Style.Triggers><Trigger Property="IsMouseOver" Value="True"><Setter Property="Foreground" Value="#172032"/></Trigger></Style.Triggers></Style>
    <Style TargetType="TextBox"><Setter Property="FontFamily" Value="Consolas"/><Setter Property="Background" Value="#0A101B"/><Setter Property="Foreground" Value="#F7F8FF"/><Setter Property="BorderBrush" Value="#60708C"/><Setter Property="Padding" Value="7"/></Style>
  </Window.Resources>
  <Border BorderBrush="#6E7F9D" BorderThickness="2" Padding="12" Margin="4" Background="{DynamicResource Bg}">
    <Grid>
      <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/><RowDefinition Height="*"/><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/></Grid.RowDefinitions>
      <Grid Grid.Row="0" Margin="0,0,0,10">
        <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
        <StackPanel Grid.Column="0" VerticalAlignment="Center"><TextBlock Text="KAIZO LIVE TRACKER" Foreground="#FFCF4A" FontSize="21" FontWeight="Bold"/><TextBlock Text="STREAM OVERLAY · RAM BRIDGE" Foreground="#89A8DD" FontSize="11"/><TextBlock x:Name="StarterPreview" Text="" Visibility="Collapsed" Foreground="#D8F46B" FontSize="14" TextWrapping="Wrap" FontWeight="Bold" Margin="0,4,0,0"/><TextBlock x:Name="LiveState" Visibility="Collapsed"/></StackPanel>
        <StackPanel Grid.Column="1" Orientation="Horizontal" HorizontalAlignment="Right" VerticalAlignment="Top">
          <!-- Con due finestre le caselle sono quattro, più alte del pulsante: sporgono sui margini vuoti, così la riga non cresce e non ruba spazio ai Pokémon. -->
          <StackPanel VerticalAlignment="Center" Margin="0,-7,12,-7">
          <CheckBox x:Name="AutoSave" Content="Auto-save" Foreground="#89A8DD" Margin="0,0,0,2" ToolTip="Ogni 10 secondi e all'inizio di ogni lotta la run si salva sul PC: la ritrovi quando riapri tutto"/>
          <CheckBox x:Name="DockToMgba" Content="Aggancia a mGBA" IsChecked="True" Foreground="#89A8DD" Margin="0,0,0,2" ToolTip="Il tracker segue la finestra di mGBA e le due finestre si riducono a icona e tornano insieme"/>
          <CheckBox x:Name="HideEnemy" Content="Nascondi informazioni del nemico" Foreground="#89A8DD" ToolTip="Nasconde statistiche, natura e abilità del Pokémon avversario. Una mossa compare quando la usa; se una statistica cambia si vede solo la freccia"/>
          <CheckBox x:Name="SingleWindow" Content="Finestra unica" Foreground="#89A8DD" Margin="0,2,0,0" ToolTip="Il tracker sta dentro la finestra di mGBA, a destra del gioco. Senza la spunta torna in una finestra sua"/>
          </StackPanel>
          <Button x:Name="NewRun" Content="New run" Width="72" Height="52" Padding="3" Background="#2A1D2F" BorderBrush="#FF9D69"/>
        </StackPanel>
      </Grid>
      <Grid Grid.Row="1" Margin="0,0,0,10"><Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="*"/></Grid.ColumnDefinitions>
      <Border Grid.Column="1" Background="{DynamicResource BgBar}" BorderBrush="#60708C" BorderThickness="1" Padding="9" Margin="5,0,0,0"><Grid><TextBlock Visibility="Collapsed" x:Name="BridgeHint" Text="Premi AVVIA LA ROM nel launcher: mGBA si apre con il bridge già caricato." Foreground="#B9C6DE" TextWrapping="Wrap" FontSize="11"/><WrapPanel x:Name="OpponentParty" Orientation="Horizontal" Visibility="Visible"><TextBlock Text="Opponent's Pokémon" Foreground="#B9C6DE" FontSize="11" VerticalAlignment="Center" Margin="0,0,10,0"/><StackPanel x:Name="OpponentBalls" Orientation="Horizontal" VerticalAlignment="Center"/><TextBlock x:Name="OpponentNone" Text="—" Foreground="#B9C6DE" FontSize="11" VerticalAlignment="Center"/><TextBlock x:Name="OpponentWild" Text="Wild Pokémon" Visibility="Collapsed" Foreground="#D8F46B" FontSize="11" FontWeight="Bold" VerticalAlignment="Center"/><TextBlock x:Name="WildMega" Text="" Visibility="Collapsed" Foreground="#D8F46B" FontSize="11" VerticalAlignment="Center" Margin="8,0,0,0"/></WrapPanel></Grid></Border>
      <Border Background="{DynamicResource BgBar}" BorderBrush="#60708C" BorderThickness="1" Padding="9" Margin="0,0,5,0"><TextBlock x:Name="MyMega" Text="Il mio Pokémon   —" Foreground="#B9C6DE" FontSize="11" TextWrapping="Wrap" VerticalAlignment="Center"/></Border>
      </Grid>
      <Grid x:Name="MainContent" Grid.Row="2">
        <Grid.RowDefinitions>
          <RowDefinition Height="0.55*"/>
          <RowDefinition Height="0.25*"/>
          <RowDefinition Height="0.20*"/>
        </Grid.RowDefinitions>

        <Grid Grid.Row="0">
          <Grid.ColumnDefinitions><ColumnDefinition Width="0.5*"/><ColumnDefinition Width="10"/><ColumnDefinition Width="0.5*"/></Grid.ColumnDefinitions>
          <Border Grid.Column="0" Background="{DynamicResource BgPanel}" BorderBrush="#91A0B7" BorderThickness="2" Padding="10">
            <Grid><Grid.ColumnDefinitions><ColumnDefinition Width="0.60*"/><ColumnDefinition Width="14"/><ColumnDefinition Width="0.40*"/></Grid.ColumnDefinitions>
              <Grid Grid.Column="0"><Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/><RowDefinition Height="*"/></Grid.RowDefinitions>
                <Grid Grid.Row="0"><Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions><Viewbox Height="25" Stretch="Uniform" StretchDirection="DownOnly" HorizontalAlignment="Left" VerticalAlignment="Center" Margin="0,0,6,0"><StackPanel Orientation="Horizontal"><TextBlock x:Name="PlayerName" Text="NESSUN SEGNALE" FontSize="21" FontWeight="Bold" TextWrapping="NoWrap"/><TextBlock x:Name="PlayerShiny" Text="★" Foreground="#4DA6FF" FontSize="18" Margin="6,0,0,0" VerticalAlignment="Center" ToolTip="Shiny" AutomationProperties.Name="Shiny" Visibility="Collapsed"/></StackPanel></Viewbox><TextBlock Grid.Column="1" x:Name="PlayerLevel" Text="LV. —" Foreground="#D4E5FF" FontSize="15" FontWeight="Bold" VerticalAlignment="Center"/></Grid>
                <Grid Grid.Row="1" Height="75" Margin="0,5">
                  <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="68"/><ColumnDefinition Width="68"/></Grid.ColumnDefinitions>
                  <Viewbox StretchDirection="DownOnly" HorizontalAlignment="Left" VerticalAlignment="Top"><StackPanel Orientation="Horizontal"><Grid Width="70" Height="70"><Image x:Name="PlayerSprite" Width="70" Height="70" Stretch="Uniform" Visibility="Collapsed"/></Grid><StackPanel x:Name="PlayerTypes" VerticalAlignment="Center" Margin="5,0,0,0"/></StackPanel></Viewbox>
                  <StackPanel Grid.Column="1" HorizontalAlignment="Center" VerticalAlignment="Top">
                    <TextBlock Text="STATUS" FontSize="9" Foreground="#89A8DD" HorizontalAlignment="Center"/>
                    <Border x:Name="PlayerStatusBadge" Width="29" Height="29" CornerRadius="15" Background="#263547" HorizontalAlignment="Center" Margin="0,2,0,1"><TextBlock x:Name="PlayerStatusIcon" Text="—" Foreground="#D4E5FF" FontSize="10" FontWeight="Bold" HorizontalAlignment="Center" VerticalAlignment="Center"/></Border>
                    <TextBlock x:Name="PlayerStatusName" Text="—" FontSize="9" Foreground="#B9C6DE" TextAlignment="Center" TextWrapping="Wrap" MaxWidth="68"/>
                  </StackPanel>
                  <StackPanel Grid.Column="2" HorizontalAlignment="Center" VerticalAlignment="Top">
                    <TextBlock Text="WEATHER" FontSize="9" Foreground="#89A8DD" HorizontalAlignment="Center"/>
                    <TextBlock x:Name="WeatherIcon" Text="—" FontFamily="Segoe UI Symbol" FontSize="25" Height="32" Foreground="#B9C6DE" HorizontalAlignment="Center"/>
                    <TextBlock x:Name="WeatherName" Text="—" FontSize="9" Foreground="#B9C6DE" TextAlignment="Center"/>
                  </StackPanel>
                </Grid>
                <Grid Grid.Row="2"><Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions><ProgressBar x:Name="PlayerHpBar" Minimum="0" Maximum="100" Value="0" Height="16" Background="#2A3445" Foreground="#39E66C"/><TextBlock Grid.Column="1" x:Name="PlayerHp" Text="HP — / —" FontSize="14" FontWeight="Bold" Margin="7,0,0,0"/></Grid>
                <Border Grid.Row="3" Background="{DynamicResource Bg}" BorderBrush="#35445D" BorderThickness="1" Padding="7" Margin="0,9,0,0"><StackPanel><TextBlock Text="NATURA" Foreground="#91A0B7" FontSize="10"/><TextBlock x:Name="PlayerDetails" Text="Natura: —" Foreground="#D8F46B" FontSize="13" Margin="0,2,0,0" TextWrapping="Wrap"/><TextBlock Text="OGGETTO" Foreground="#91A0B7" FontSize="10" Margin="0,6,0,0"/><TextBlock x:Name="PlayerItem" Text="Oggetto —" Foreground="#D8F46B" FontSize="13" Margin="0,2,0,0" TextWrapping="Wrap"/><TextBlock Text="ABILITY" Foreground="#91A0B7" FontSize="10" Margin="0,6,0,0"/><TextBlock x:Name="PlayerAbility" Text="Ability —" Foreground="#D8F46B" FontSize="13" Margin="0,2,0,0" TextWrapping="Wrap"/><TextBlock x:Name="PlayerAbilityDescription" Text="" Foreground="#B9C6DE" FontSize="11" Margin="0,3,0,0" TextWrapping="Wrap"/></StackPanel></Border>
              </Grid>
              <Border Grid.Column="2" BorderBrush="#60708C" BorderThickness="1,0,0,0" Padding="9,0,0,0"><Grid><Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="*"/></Grid.RowDefinitions><TextBlock Text="STAT LIVE" Foreground="#89A8DD" FontSize="11" FontWeight="Bold"/><Grid Grid.Row="1" Margin="0,7,0,0"><Grid.RowDefinitions><RowDefinition/><RowDefinition/><RowDefinition/><RowDefinition/><RowDefinition/><RowDefinition/><RowDefinition/><RowDefinition/></Grid.RowDefinitions><Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions><TextBlock x:Name="StatAtkLabel" Text="ATK" Foreground="#D4E5FF"/><TextBlock x:Name="StatAtk" Grid.Column="1" Text="—" FontWeight="Bold"/><TextBlock x:Name="StatDefLabel" Grid.Row="1" Text="DEF" Foreground="#D4E5FF"/><TextBlock x:Name="StatDef" Grid.Row="1" Grid.Column="1" Text="—" FontWeight="Bold"/><TextBlock x:Name="StatSpaLabel" Grid.Row="2" Text="SPA" Foreground="#D4E5FF"/><TextBlock x:Name="StatSpa" Grid.Row="2" Grid.Column="1" Text="—" FontWeight="Bold"/><TextBlock x:Name="StatSpdLabel" Grid.Row="3" Text="SPD" Foreground="#D4E5FF"/><TextBlock x:Name="StatSpd" Grid.Row="3" Grid.Column="1" Text="—" FontWeight="Bold"/><TextBlock x:Name="StatSpeLabel" Grid.Row="4" Text="SPE" Foreground="#D4E5FF"/><TextBlock x:Name="StatSpe" Grid.Row="4" Grid.Column="1" Text="—" FontWeight="Bold"/><Border Grid.Row="5" Grid.ColumnSpan="2" BorderBrush="#52627A" BorderThickness="0,1,0,0" Margin="0,5,0,0"/><TextBlock Grid.Row="5" Text="BST" Foreground="#D4E5FF" Margin="0,7,0,0"/><TextBlock x:Name="StatBst" Grid.Row="5" Grid.Column="1" Text="—" FontWeight="Bold" Margin="0,7,0,0"/><TextBlock Grid.Row="6" Text="ACC" Foreground="#D4E5FF" Margin="0,7,0,0"/><TextBlock x:Name="StatAcc" Grid.Row="6" Grid.Column="1" Text="—" FontWeight="Bold" Margin="0,7,0,0"/><TextBlock Grid.Row="7" Text="EVA" Foreground="#D4E5FF" Margin="0,7,0,0"/><TextBlock x:Name="StatEva" Grid.Row="7" Grid.Column="1" Text="—" FontWeight="Bold" Margin="0,7,0,0"/></Grid></Grid></Border>
            </Grid>
          </Border>

          <Border Grid.Column="2" Background="{DynamicResource BgPanel}" BorderBrush="#FF9D69" BorderThickness="2" Padding="10">
            <Grid><Grid.ColumnDefinitions><ColumnDefinition Width="0.60*"/><ColumnDefinition Width="14"/><ColumnDefinition Width="0.40*"/></Grid.ColumnDefinitions>
              <Grid Grid.Column="0"><Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/><RowDefinition Height="*"/></Grid.RowDefinitions>
                <Grid Grid.Row="0"><Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions><Viewbox Height="25" Stretch="Uniform" StretchDirection="DownOnly" HorizontalAlignment="Left" VerticalAlignment="Center" Margin="0,0,6,0"><StackPanel Orientation="Horizontal"><TextBlock x:Name="EnemyName" Text="NESSUN AVVERSARIO" FontSize="21" FontWeight="Bold" TextWrapping="NoWrap"/><TextBlock x:Name="EnemyShiny" Text="★" Foreground="#4DA6FF" FontSize="18" Margin="6,0,0,0" VerticalAlignment="Center" ToolTip="Shiny" AutomationProperties.Name="Shiny" Visibility="Collapsed"/></StackPanel></Viewbox><TextBlock Grid.Column="1" x:Name="EnemyLevel" Text="LV. —" Foreground="#FFE1D4" FontSize="15" FontWeight="Bold" VerticalAlignment="Center"/></Grid>
                <Grid Grid.Row="1" Height="75" Margin="0,5">
                  <Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="68"/></Grid.ColumnDefinitions>
                  <Viewbox StretchDirection="DownOnly" HorizontalAlignment="Left" VerticalAlignment="Top"><StackPanel Orientation="Horizontal"><Grid Width="70" Height="70"><Image x:Name="EnemySprite" Width="70" Height="70" Stretch="Uniform" Visibility="Collapsed"/></Grid><StackPanel x:Name="EnemyTypes" VerticalAlignment="Center" Margin="5,0,0,0"/></StackPanel></Viewbox>
                  <StackPanel Grid.Column="1" HorizontalAlignment="Center" VerticalAlignment="Top">
                    <TextBlock Text="STATUS" FontSize="9" Foreground="#FF9D69" HorizontalAlignment="Center"/>
                    <Border x:Name="EnemyStatusBadge" Width="29" Height="29" CornerRadius="15" Background="#263547" HorizontalAlignment="Center" Margin="0,2,0,1"><TextBlock x:Name="EnemyStatusIcon" Text="—" Foreground="#D4E5FF" FontSize="10" FontWeight="Bold" HorizontalAlignment="Center" VerticalAlignment="Center"/></Border>
                    <TextBlock x:Name="EnemyStatusName" Text="—" FontSize="9" Foreground="#C9A59A" TextAlignment="Center" TextWrapping="Wrap" MaxWidth="68"/>
                  </StackPanel>
                </Grid>
                <Grid Grid.Row="2"><Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions><ProgressBar x:Name="EnemyHpBar" Minimum="0" Maximum="100" Value="0" Height="16" Background="#2A3445" Foreground="#FF9D69"/><TextBlock Grid.Column="1" x:Name="EnemyHp" Text="HP — / —" FontSize="14" FontWeight="Bold" Margin="7,0,0,0"/></Grid>
                <Border Grid.Row="3" Background="{DynamicResource Bg}" BorderBrush="#5A3D38" BorderThickness="1" Padding="7" Margin="0,9,0,0"><StackPanel><TextBlock Text="NATURA" Foreground="#C9A59A" FontSize="10"/><TextBlock x:Name="EnemyDetails" Text="Natura: —" Foreground="#FFD18A" FontSize="13" Margin="0,2,0,0" TextWrapping="Wrap"/><TextBlock Text="OGGETTO" Foreground="#C9A59A" FontSize="10" Margin="0,6,0,0"/><TextBlock x:Name="EnemyItem" Text="Oggetto —" Foreground="#FFD18A" FontSize="13" Margin="0,2,0,0" TextWrapping="Wrap"/><TextBlock Text="ABILITY" Foreground="#C9A59A" FontSize="10" Margin="0,6,0,0"/><TextBlock x:Name="EnemyAbility" Text="Ability —" Foreground="#FFD18A" FontSize="13" Margin="0,2,0,0" TextWrapping="Wrap"/><TextBlock x:Name="EnemyAbilityDescription" Text="" Foreground="#C9A59A" FontSize="11" Margin="0,3,0,0" TextWrapping="Wrap"/></StackPanel></Border>
              </Grid>
              <Border Grid.Column="2" BorderBrush="#854E45" BorderThickness="1,0,0,0" Padding="9,0,0,0"><Grid><Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="*"/></Grid.RowDefinitions><TextBlock Text="STAT LIVE" Foreground="#FF9D69" FontSize="11" FontWeight="Bold"/><Grid Grid.Row="1" Margin="0,7,0,0"><Grid.RowDefinitions><RowDefinition/><RowDefinition/><RowDefinition/><RowDefinition/><RowDefinition/><RowDefinition/><RowDefinition/><RowDefinition/></Grid.RowDefinitions><Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions><TextBlock x:Name="EnemyStatAtkLabel" Text="ATK" Foreground="#D4E5FF"/><TextBlock x:Name="EnemyStatAtk" Grid.Column="1" Text="—" FontWeight="Bold"/><TextBlock x:Name="EnemyStatDefLabel" Grid.Row="1" Text="DEF" Foreground="#D4E5FF"/><TextBlock x:Name="EnemyStatDef" Grid.Row="1" Grid.Column="1" Text="—" FontWeight="Bold"/><TextBlock x:Name="EnemyStatSpaLabel" Grid.Row="2" Text="SPA" Foreground="#D4E5FF"/><TextBlock x:Name="EnemyStatSpa" Grid.Row="2" Grid.Column="1" Text="—" FontWeight="Bold"/><TextBlock x:Name="EnemyStatSpdLabel" Grid.Row="3" Text="SPD" Foreground="#D4E5FF"/><TextBlock x:Name="EnemyStatSpd" Grid.Row="3" Grid.Column="1" Text="—" FontWeight="Bold"/><TextBlock x:Name="EnemyStatSpeLabel" Grid.Row="4" Text="SPE" Foreground="#D4E5FF"/><TextBlock x:Name="EnemyStatSpe" Grid.Row="4" Grid.Column="1" Text="—" FontWeight="Bold"/><Border Grid.Row="5" Grid.ColumnSpan="2" BorderBrush="#52627A" BorderThickness="0,1,0,0" Margin="0,5,0,0"/><TextBlock Grid.Row="5" Text="BST" Foreground="#D4E5FF" Margin="0,7,0,0"/><TextBlock x:Name="EnemyStatBst" Grid.Row="5" Grid.Column="1" Text="—" FontWeight="Bold" Margin="0,7,0,0"/><TextBlock Grid.Row="6" Text="ACC" Foreground="#D4E5FF" Margin="0,7,0,0"/><TextBlock x:Name="EnemyStatAcc" Grid.Row="6" Grid.Column="1" Text="—" FontWeight="Bold" Margin="0,7,0,0"/><TextBlock Grid.Row="7" Text="EVA" Foreground="#D4E5FF" Margin="0,7,0,0"/><TextBlock x:Name="EnemyStatEva" Grid.Row="7" Grid.Column="1" Text="—" FontWeight="Bold" Margin="0,7,0,0"/></Grid></Grid></Border>
            </Grid>
          </Border>
        </Grid>

        <Grid Grid.Row="1">
          <Grid.ColumnDefinitions><ColumnDefinition Width="0.5*"/><ColumnDefinition Width="10"/><ColumnDefinition Width="0.5*"/></Grid.ColumnDefinitions>
          <Border Grid.Column="0" Background="{DynamicResource BgPanel}" BorderBrush="#91A0B7" BorderThickness="2" Padding="7">
            <Grid><Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition/><RowDefinition/><RowDefinition/><RowDefinition/></Grid.RowDefinitions><Grid.ColumnDefinitions><ColumnDefinition Width="56"/><ColumnDefinition Width="*"/><ColumnDefinition Width="58"/><ColumnDefinition Width="72"/><ColumnDefinition Width="80"/></Grid.ColumnDefinitions><TextBlock Text="TIPO" Foreground="#89A8DD" FontSize="9" FontWeight="Bold"/><TextBlock Grid.Column="1" Text="MOSSE" Foreground="#89A8DD" FontSize="10" FontWeight="Bold"/><TextBlock Grid.Column="2" Text="CLASSE" Foreground="#89A8DD" FontSize="9" FontWeight="Bold" TextAlignment="Right"/><TextBlock Grid.Column="3" Text="POT./PREC." Foreground="#89A8DD" FontSize="9" FontWeight="Bold" TextAlignment="Right"/><TextBlock Grid.Column="4" Text="PP" Foreground="#89A8DD" FontSize="10" FontWeight="Bold" TextAlignment="Right"/><TextBlock Grid.Row="1" x:Name="MoveType1" Text="—" FontSize="10" FontWeight="Bold"/><Grid Grid.Row="1" Grid.Column="1" HorizontalAlignment="Left"><Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions><TextBlock x:Name="Move1" Text="—" FontSize="13" TextTrimming="CharacterEllipsis"/><TextBlock Grid.Column="1" x:Name="MoveEffect1" Text="" FontSize="11" Foreground="#D4E5FF" Margin="3,0,2,0"/></Grid><TextBlock Grid.Row="1" Grid.Column="2" x:Name="MoveClass1" Text="—" FontSize="10" TextAlignment="Right"/><TextBlock Grid.Row="1" Grid.Column="3" x:Name="MoveData1" Text="— / —" FontSize="12" TextAlignment="Right"/><TextBlock Grid.Row="1" Grid.Column="4" x:Name="MovePp1" Text="—" FontSize="13" TextAlignment="Right"/><TextBlock Grid.Row="2" x:Name="MoveType2" Text="—" FontSize="10" FontWeight="Bold"/><Grid Grid.Row="2" Grid.Column="1" HorizontalAlignment="Left"><Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions><TextBlock x:Name="Move2" Text="—" FontSize="13" TextTrimming="CharacterEllipsis"/><TextBlock Grid.Column="1" x:Name="MoveEffect2" Text="" FontSize="11" Foreground="#D4E5FF" Margin="3,0,2,0"/></Grid><TextBlock Grid.Row="2" Grid.Column="2" x:Name="MoveClass2" Text="—" FontSize="10" TextAlignment="Right"/><TextBlock Grid.Row="2" Grid.Column="3" x:Name="MoveData2" Text="— / —" FontSize="12" TextAlignment="Right"/><TextBlock Grid.Row="2" Grid.Column="4" x:Name="MovePp2" Text="—" FontSize="13" TextAlignment="Right"/><TextBlock Grid.Row="3" x:Name="MoveType3" Text="—" FontSize="10" FontWeight="Bold"/><Grid Grid.Row="3" Grid.Column="1" HorizontalAlignment="Left"><Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions><TextBlock x:Name="Move3" Text="—" FontSize="13" TextTrimming="CharacterEllipsis"/><TextBlock Grid.Column="1" x:Name="MoveEffect3" Text="" FontSize="11" Foreground="#D4E5FF" Margin="3,0,2,0"/></Grid><TextBlock Grid.Row="3" Grid.Column="2" x:Name="MoveClass3" Text="—" FontSize="10" TextAlignment="Right"/><TextBlock Grid.Row="3" Grid.Column="3" x:Name="MoveData3" Text="— / —" FontSize="12" TextAlignment="Right"/><TextBlock Grid.Row="3" Grid.Column="4" x:Name="MovePp3" Text="—" FontSize="13" TextAlignment="Right"/><TextBlock Grid.Row="4" x:Name="MoveType4" Text="—" FontSize="10" FontWeight="Bold"/><Grid Grid.Row="4" Grid.Column="1" HorizontalAlignment="Left"><Grid.ColumnDefinitions><ColumnDefinition Width="*"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions><TextBlock x:Name="Move4" Text="—" FontSize="13" TextTrimming="CharacterEllipsis"/><TextBlock Grid.Column="1" x:Name="MoveEffect4" Text="" FontSize="11" Foreground="#D4E5FF" Margin="3,0,2,0"/></Grid><TextBlock Grid.Row="4" Grid.Column="2" x:Name="MoveClass4" Text="—" FontSize="10" TextAlignment="Right"/><TextBlock Grid.Row="4" Grid.Column="3" x:Name="MoveData4" Text="— / —" FontSize="12" TextAlignment="Right"/><TextBlock Grid.Row="4" Grid.Column="4" x:Name="MovePp4" Text="—" FontSize="13" TextAlignment="Right"/></Grid>
          </Border>
          <Border Grid.Column="2" Background="{DynamicResource BgPanel}" BorderBrush="#FF9D69" BorderThickness="2" Padding="7">
            <Grid><Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition/><RowDefinition/><RowDefinition/><RowDefinition/></Grid.RowDefinitions><Grid.ColumnDefinitions><ColumnDefinition Width="56"/><ColumnDefinition Width="*"/><ColumnDefinition Width="58"/><ColumnDefinition Width="72"/><ColumnDefinition Width="80"/></Grid.ColumnDefinitions><TextBlock Text="TIPO" Foreground="#FF9D69" FontSize="9" FontWeight="Bold"/><TextBlock Grid.Column="1" Text="MOSSE" Foreground="#FF9D69" FontSize="10" FontWeight="Bold"/><TextBlock Grid.Column="2" Text="CLASSE" Foreground="#FF9D69" FontSize="9" FontWeight="Bold" TextAlignment="Right"/><TextBlock Grid.Column="3" Text="POT./PREC." Foreground="#FF9D69" FontSize="9" FontWeight="Bold" TextAlignment="Right"/><TextBlock Grid.Column="4" Text="PP" Foreground="#FF9D69" FontSize="10" FontWeight="Bold" TextAlignment="Right"/><TextBlock Grid.Row="1" x:Name="EnemyMoveType1" Text="—" FontSize="10" FontWeight="Bold"/><TextBlock Grid.Row="1" Grid.Column="1" x:Name="EnemyMove1" Text="—" FontSize="13" TextTrimming="CharacterEllipsis"/><TextBlock Grid.Row="1" Grid.Column="2" x:Name="EnemyMoveClass1" Text="—" FontSize="10" TextAlignment="Right"/><TextBlock Grid.Row="1" Grid.Column="3" x:Name="EnemyMoveData1" Text="— / —" FontSize="12" TextAlignment="Right"/><TextBlock Grid.Row="1" Grid.Column="4" x:Name="EnemyMovePp1" Text="—" FontSize="13" TextAlignment="Right"/><TextBlock Grid.Row="2" x:Name="EnemyMoveType2" Text="—" FontSize="10" FontWeight="Bold"/><TextBlock Grid.Row="2" Grid.Column="1" x:Name="EnemyMove2" Text="—" FontSize="13" TextTrimming="CharacterEllipsis"/><TextBlock Grid.Row="2" Grid.Column="2" x:Name="EnemyMoveClass2" Text="—" FontSize="10" TextAlignment="Right"/><TextBlock Grid.Row="2" Grid.Column="3" x:Name="EnemyMoveData2" Text="— / —" FontSize="12" TextAlignment="Right"/><TextBlock Grid.Row="2" Grid.Column="4" x:Name="EnemyMovePp2" Text="—" FontSize="13" TextAlignment="Right"/><TextBlock Grid.Row="3" x:Name="EnemyMoveType3" Text="—" FontSize="10" FontWeight="Bold"/><TextBlock Grid.Row="3" Grid.Column="1" x:Name="EnemyMove3" Text="—" FontSize="13" TextTrimming="CharacterEllipsis"/><TextBlock Grid.Row="3" Grid.Column="2" x:Name="EnemyMoveClass3" Text="—" FontSize="10" TextAlignment="Right"/><TextBlock Grid.Row="3" Grid.Column="3" x:Name="EnemyMoveData3" Text="— / —" FontSize="12" TextAlignment="Right"/><TextBlock Grid.Row="3" Grid.Column="4" x:Name="EnemyMovePp3" Text="—" FontSize="13" TextAlignment="Right"/><TextBlock Grid.Row="4" x:Name="EnemyMoveType4" Text="—" FontSize="10" FontWeight="Bold"/><TextBlock Grid.Row="4" Grid.Column="1" x:Name="EnemyMove4" Text="—" FontSize="13" TextTrimming="CharacterEllipsis"/><TextBlock Grid.Row="4" Grid.Column="2" x:Name="EnemyMoveClass4" Text="—" FontSize="10" TextAlignment="Right"/><TextBlock Grid.Row="4" Grid.Column="3" x:Name="EnemyMoveData4" Text="— / —" FontSize="12" TextAlignment="Right"/><TextBlock Grid.Row="4" Grid.Column="4" x:Name="EnemyMovePp4" Text="—" FontSize="13" TextAlignment="Right"/></Grid>
          </Border>
        </Grid>

        <Border Grid.Row="2" Background="{DynamicResource BgPanel}" BorderBrush="#60708C" BorderThickness="1" Padding="9">
          <Grid>
            <Grid.ColumnDefinitions><ColumnDefinition Width="0.5*"/><ColumnDefinition Width="18"/><ColumnDefinition Width="0.5*"/></Grid.ColumnDefinitions>
            <Grid Grid.Column="0">
              <Grid.RowDefinitions><RowDefinition Height="Auto"/><RowDefinition Height="Auto"/><RowDefinition Height="*"/></Grid.RowDefinitions>
              <TextBlock Text="MOVE DESCRIPTION" Foreground="#89A8DD" FontSize="10" FontWeight="Bold"/>
              <TextBlock x:Name="MoveDescriptionName" Grid.Row="1" Text="Select a move" Foreground="#D4E5FF" FontSize="12" FontWeight="Bold" TextTrimming="CharacterEllipsis" Margin="0,2,0,0"/>
              <ScrollViewer x:Name="MoveDescriptionScroll" Grid.Row="2" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled" Margin="0,3,0,0"><TextBlock x:Name="MoveDescriptionText" Text="Click a move to see its effect." Foreground="#B9C6DE" FontSize="12" TextWrapping="Wrap"/></ScrollViewer>
            </Grid>
            <Border Grid.Column="1" BorderBrush="#35445D" BorderThickness="1,0,0,0" HorizontalAlignment="Center"/>
            <ScrollViewer Grid.Column="2" VerticalScrollBarVisibility="Auto" HorizontalScrollBarVisibility="Disabled"><StackPanel><TextBlock Text="LEVEL-UP SCHEDULE" Foreground="#89A8DD" FontSize="10" FontWeight="Bold"/><TextBlock x:Name="LevelUpSchedule" Text="WAITING FOR DATA" Foreground="#4CEB76" FontSize="13" FontWeight="Bold" TextWrapping="Wrap" Margin="0,2,0,0"/><TextBlock x:Name="LevelUpScheduleHint" Text="Moves are randomized when learned." Foreground="#91A0B7" FontSize="10" TextWrapping="Wrap" Margin="0,2,0,0"/></StackPanel></ScrollViewer>
          </Grid>
        </Border>
      </Grid>
      <ContentControl x:Name="ExtrasNavigation" Grid.Row="3" Margin="0,6,0,0"/>
      <DockPanel Grid.Row="4" Margin="0,10,0,0"><TextBlock x:Name="Version" Foreground="#6E829F" FontSize="10" Margin="0,0,14,0"/><TextBlock x:Name="LastUpdate" Text="Nessun dato ricevuto." Foreground="#6E829F" FontSize="10"/></DockPanel>
    </Grid>
  </Border>
</Window>
'@

# Testi fissi della finestra: testo nello XAML -> @(italiano, inglese).
Convert-TrackerXaml $xaml @{
    'STREAM OVERLAY · RAM BRIDGE' = @('OVERLAY PER LO STREAM · BRIDGE RAM', 'STREAM OVERLAY · RAM BRIDGE')
    'Aggancia a mGBA' = @('Aggancia a mGBA', 'Dock to mGBA')
    'Il tracker segue la finestra di mGBA e le due finestre si riducono a icona e tornano insieme' = @('Il tracker segue la finestra di mGBA e le due finestre si riducono a icona e tornano insieme', 'The tracker follows the mGBA window, and the two windows minimize and restore together')
    'Finestra unica' = @('Finestra unica', 'Single window')
    'Il tracker sta dentro la finestra di mGBA, a destra del gioco. Senza la spunta torna in una finestra sua' = @('Il tracker sta dentro la finestra di mGBA, a destra del gioco. Senza la spunta torna in una finestra sua', 'The tracker sits inside the mGBA window, to the right of the game. Untick it to give it its own window back')
    'Nascondi informazioni del nemico' = @('Nascondi informazioni del nemico', 'Hide enemy info')
    'Nasconde statistiche, natura e abilità del Pokémon avversario. Una mossa compare quando la usa; se una statistica cambia si vede solo la freccia' = @('Nasconde statistiche, natura e abilità del Pokémon avversario. Una mossa compare quando la usa; se una statistica cambia si vede solo la freccia', "Hides the opponent's stats, nature and ability. A move appears once it is used; when a stat changes only the arrow is shown")
    "Ogni 10 secondi e all'inizio di ogni lotta la run si salva sul PC: la ritrovi quando riapri tutto" = @("Ogni 10 secondi e all'inizio di ogni lotta la run si salva sul PC: la ritrovi quando riapri tutto", 'Every 10 seconds and at the start of every battle the run is saved on this PC: it is there when you open everything again')
    'New run' = @('Nuova run', 'New run')
    'Premi AVVIA LA ROM nel launcher: mGBA si apre con il bridge già caricato.' = @('Premi AVVIA LA ROM nel launcher: mGBA si apre con il bridge già caricato.', 'Press LAUNCH ROM in the launcher: mGBA opens with the bridge already loaded.')
    "Opponent's Pokémon" = @("Pokémon dell'avversario", "Opponent's Pokémon")
    'Il mio Pokémon   —' = @('Il mio Pokémon   —', 'My Pokémon   —')
    'Wild Pokémon' = @('Pokémon selvatico', 'Wild Pokémon')
    'STATUS' = @('STATO', 'STATUS'); 'WEATHER' = @('METEO', 'WEATHER')
    'NESSUN SEGNALE' = @('NESSUN SEGNALE', 'NO SIGNAL'); 'NESSUN AVVERSARIO' = @('NESSUN AVVERSARIO', 'NO OPPONENT')
    'NATURA' = @('NATURA', 'NATURE'); 'Natura: —' = @('Natura: —', 'Nature: —')
    'OGGETTO' = @('OGGETTO', 'ITEM'); 'Oggetto —' = @('Oggetto —', 'Item —')
    'ABILITY' = @('ABILITÀ', 'ABILITY'); 'Ability —' = @('Abilità —', 'Ability —')
    'HP — / —' = @('PS — / —', 'HP — / —')
    'STAT LIVE' = @('STATISTICHE', 'STAT LIVE')
    'ATK' = @('ATT', 'ATK'); 'DEF' = @('DIF', 'DEF'); 'SPA' = @('ATT SP', 'SPA'); 'SPD' = @('DIF SP', 'SPD'); 'SPE' = @('VEL', 'SPE'); 'ACC' = @('PREC', 'ACC')
    'TIPO' = @('TIPO', 'TYPE'); 'MOSSE' = @('MOSSE', 'MOVES'); 'CLASSE' = @('CLASSE', 'CLASS'); 'POT./PREC.' = @('POT./PREC.', 'PWR./ACC.')
    'MOVE DESCRIPTION' = @('DESCRIZIONE DELLA MOSSA', 'MOVE DESCRIPTION')
    'Select a move' = @('Scegli una mossa', 'Select a move')
    'Click a move to see its effect.' = @("Fai clic su una mossa per vederne l'effetto.", 'Click a move to see its effect.')
    'LEVEL-UP SCHEDULE' = @('LIVELLI DELLE NUOVE MOSSE', 'LEVEL-UP SCHEDULE')
    'WAITING FOR DATA' = @('IN ATTESA DI DATI', 'WAITING FOR DATA')
    'Moves are randomized when learned.' = @('Le mosse imparate sono casuali.', 'Moves are randomized when learned.')
    'Nessun dato ricevuto.' = @('Nessun dato ricevuto.', 'No data received.')
}
$reader = New-Object System.Xml.XmlNodeReader $xaml
$window = [Windows.Markup.XamlReader]::Load($reader)
$controls = @{}
@('LiveState','BridgeHint','OpponentParty','OpponentBalls','OpponentWild','OpponentNone','WildMega','MyMega','PlayerSprite','PlayerName','PlayerLevel','PlayerTypes','PlayerHpBar','PlayerHp','PlayerDetails','PlayerItem','PlayerAbility','PlayerAbilityDescription','PlayerShiny','StatAtk','StatDef','StatSpa','StatSpd','StatSpe','StatBst','StatAcc','StatEva','StatAtkLabel','StatDefLabel','StatSpaLabel','StatSpdLabel','StatSpeLabel','Move1','Move2','Move3','Move4','MoveType1','MoveType2','MoveType3','MoveType4','MoveClass1','MoveClass2','MoveClass3','MoveClass4','MoveData1','MoveData2','MoveData3','MoveData4','MovePp1','MovePp2','MovePp3','MovePp4','MoveEffect1','MoveEffect2','MoveEffect3','MoveEffect4','EnemySprite','EnemyName','EnemyLevel','EnemyTypes','EnemyHpBar','EnemyHp','EnemyDetails','EnemyItem','EnemyAbility','EnemyAbilityDescription','EnemyShiny','EnemyStatAtk','EnemyStatDef','EnemyStatSpa','EnemyStatSpd','EnemyStatSpe','EnemyStatBst','EnemyStatAcc','EnemyStatEva','EnemyStatAtkLabel','EnemyStatDefLabel','EnemyStatSpaLabel','EnemyStatSpdLabel','EnemyStatSpeLabel','EnemyMove1','EnemyMove2','EnemyMove3','EnemyMove4','EnemyMoveType1','EnemyMoveType2','EnemyMoveType3','EnemyMoveType4','EnemyMoveClass1','EnemyMoveClass2','EnemyMoveClass3','EnemyMoveClass4','EnemyMoveData1','EnemyMoveData2','EnemyMoveData3','EnemyMoveData4','EnemyMovePp1','EnemyMovePp2','EnemyMovePp3','EnemyMovePp4','LevelUpSchedule','LevelUpScheduleHint','LastUpdate','NewRun') | ForEach-Object { $controls[$_] = $window.FindName($_) }
@('PlayerStatusBadge','PlayerStatusIcon','PlayerStatusName','EnemyStatusBadge','EnemyStatusIcon','EnemyStatusName','WeatherIcon','WeatherName') | ForEach-Object { $controls[$_] = $window.FindName($_) }
@('MoveDescriptionName','MoveDescriptionText','MoveDescriptionScroll','MainContent','ExtrasNavigation','HideEnemy') | ForEach-Object { $controls[$_] = $window.FindName($_) }
$controls.StarterPreview = $window.FindName('StarterPreview')
# Scelta della lingua accanto alle due caselle: cambiandola il tracker si riapre nella lingua nuova.
$languageBox = New-TrackerLanguageBox -ScriptPath $PSCommandPath -Window $window
$languageBox.Margin = '0,0,12,0'
$window.FindName('NewRun').Parent.Children.Insert(0, $languageBox)
$window.FindName('NewRun').Parent.Children.Insert(0, (New-TrackerBackgroundPicker $window))

function Parse-Mon {
    param([string]$Value)
    if ([string]::IsNullOrWhiteSpace($Value)) { return $null }
    $parts = $Value -split ',', 15
    if ($parts.Count -lt 14) { return $null }
    try {
        $hasAbility = $parts.Count -ge 15
        return [pscustomobject]@{ Name = $parts[0]; Species = [int]$parts[1]; Level = [int]$parts[2]; Hp = [int]$parts[3]; MaxHp = [int]$parts[4]; Atk = [int]$parts[5]; Def = [int]$parts[6]; Spa = [int]$parts[7]; Spd = [int]$parts[8]; Spe = [int]$parts[9]; Nature = [int]$parts[10]; Shiny = [int]$parts[11]; Item = [int]$parts[12]; Ability = if ($hasAbility) { [int]$parts[13] } else { -1 }; Moves = if ($hasAbility) { $parts[14] } else { $parts[13] } }
    } catch { return $null }
}

function Get-AbilityName {
    param([int]$Ability = -1)
    if ($Ability -ge 1 -and $Ability -lt $abilityNames.Count -and -not [string]::IsNullOrWhiteSpace($abilityNames[$Ability])) { return Get-TrackerAbilityName $abilityNames[$Ability] }
    if ($Ability -gt 0) { return (L 'Abilità' 'Ability') + " #$Ability" }
    return '—'
}

function Get-AbilityDescription {
    param([int]$Ability = -1)
    if ($Ability -ge 0 -and $Ability -lt $abilityDescriptions.Count -and -not [string]::IsNullOrWhiteSpace($abilityDescriptions[$Ability])) {
        $name = if ($Ability -lt $abilityNames.Count) { [string]$abilityNames[$Ability] } else { '' }
        return Get-TrackerAbilityDescription $name ([string]$abilityDescriptions[$Ability])
    }
    if ($Ability -gt 0) { return L 'Il gioco non ha una descrizione per questa abilità.' 'No in-game description is available for this ability.' }
    return ''
}

function Parse-LevelUpSchedule {
    param([string]$Value)
    $levels = [System.Collections.Generic.List[int]]::new()
    if ([string]::IsNullOrWhiteSpace($Value)) { return @($levels) }
    foreach ($part in ($Value -split ':')) {
        $level = 0
        if ([int]::TryParse($part, [ref]$level) -and $level -ge 1 -and $level -le 100) {
            $levels.Add($level)
        }
    }
    return @($levels)
}

function Set-LevelUpSchedule {
    param(
        [int[]]$Levels = @(),
        [int]$CurrentLevel = -1,
        [switch]$NoBridgeData
    )
    $schedule = $controls.LevelUpSchedule
    $schedule.Inlines.Clear()
    if ($Levels.Count -eq 0) {
        $run = [System.Windows.Documents.Run]::new($(if ($NoBridgeData) { L 'CARICA IL BRIDGE R63' 'LOAD R63 BRIDGE' } else { L 'LIVELLI NON DISPONIBILI' 'LEVEL-UP DATA UNAVAILABLE' }))
        $run.Foreground = [System.Windows.Media.BrushConverter]::new().ConvertFromString('#B9C6DE')
        $schedule.Inlines.Add($run) | Out-Null
        $controls.LevelUpScheduleHint.Text = if ($NoBridgeData) { L 'Il bridge deve pubblicare la tabella dei livelli della ROM.' 'The bridge needs to publish the ROM level-up table.' } else { L 'Non ci sono livelli da mostrare.' 'No level-up data is available to display.' }
        return
    }
    for ($index = 0; $index -lt $Levels.Count; $index++) {
        if ($index -gt 0) {
            $separator = [System.Windows.Documents.Run]::new('  ')
            $separator.Foreground = [System.Windows.Media.BrushConverter]::new().ConvertFromString('#60708C')
            $schedule.Inlines.Add($separator) | Out-Null
        }
        $run = [System.Windows.Documents.Run]::new("LV.$($Levels[$index])")
        $color = if ($Levels[$index] -le $CurrentLevel) { '#A86A6A' } else { '#4CEB76' }
        $run.Foreground = [System.Windows.Media.BrushConverter]::new().ConvertFromString($color)
        $schedule.Inlines.Add($run) | Out-Null
    }
    $controls.LevelUpScheduleHint.Text = L 'Le mosse imparate sono casuali. I livelli passati sono spenti, quelli futuri in verde.' 'Moves are randomized when learned. Past levels are muted; future levels are green.'
}

function Set-NatureStatColors {
    param(
        [int]$Nature = -1,
        [switch]$Enemy
    )
    $change = $natureStatChanges[$Nature]
    $prefix = if ($Enemy) { 'EnemyStat' } else { 'Stat' }
    foreach ($stat in 'Atk','Def','Spa','Spd','Spe') {
        $color = '#D4E5FF'
        if ($change -and $change.Up -eq $stat) { $color = '#4CEB76' }
        elseif ($change -and $change.Down -eq $stat) { $color = '#FF5A5A' }
        $controls[($prefix + $stat + 'Label')].Foreground = [System.Windows.Media.BrushConverter]::new().ConvertFromString($color)
    }
}

# Gli stadi sono relativi (-6..+6). In assenza del campo non si indovina
# alcuna modifica: viene mostrato soltanto il valore base del Pokémon.
# Dopo le cinque statistiche il bridge R107 manda precisione ed evasione.
function Parse-StatStages {
    param([string]$Value)
    if ([string]::IsNullOrWhiteSpace($Value)) { return $null }
    $parts = @($Value -split ':')
    if ($parts.Count -notin 5, 7) { return $null }
    $stages = [int[]]::new($parts.Count)
    for ($i = 0; $i -lt $parts.Count; $i++) {
        $stage = 0
        if (-not [int]::TryParse($parts[$i], [ref]$stage) -or $stage -lt -6 -or $stage -gt 6) { return $null }
        $stages[$i] = $stage
    }
    return ,$stages
}

# Precisione ed evasione in percentuale, da -6 a +6: è la tabella della ROM, uguale in tutte le settimane.
$accuracyPercent = @(33, 36, 43, 50, 60, 75, 100, 133, 166, 200, 233, 266, 300)

function Set-BattleStatValue {
    param([string]$ControlName, [int]$BaseValue, [AllowNull()]$Stage, [switch]$Percent, [switch]$Hidden)
    $unit = if ($Percent) { '%' } else { '' }
    $control = $controls[$ControlName]
    $control.Inlines.Clear()
    if (-not $Hidden -and $null -ne $Stage -and [int]$Stage -ne 0) {
        $stageValue = [int]$Stage
        $multiplier = if ($stageValue -gt 0) { (2.0 + $stageValue) / 2.0 } else { 2.0 / (2.0 - $stageValue) }
        $effective = if ($Percent) { $accuracyPercent[$stageValue + 6] } else { [int][Math]::Max(1, [Math]::Floor($BaseValue * $multiplier)) }
        $modifiedRun = [System.Windows.Documents.Run]::new("($effective$unit) ")
        $modifiedRun.Foreground = if ($stageValue -gt 0) { '#4CEB76' } else { '#FF5A5A' }
        $control.Inlines.Add($modifiedRun) | Out-Null
    }
    $control.Inlines.Add([System.Windows.Documents.Run]::new($(if ($Hidden) { '?' } else { "$BaseValue$unit" }))) | Out-Null
    if ($null -ne $Stage -and [int]$Stage -ne 0) {
        $stageValue = [int]$Stage
        $arrow = if ($stageValue -gt 0) { '▲' } else { '▼' }
        $arrows = [System.Windows.Documents.Run]::new(" $($arrow * [Math]::Abs($stageValue))")
        $arrows.FontSize = 10
        $arrows.Foreground = if ($stageValue -gt 0) { '#4CEB76' } else { '#FF5A5A' }
        $control.Inlines.Add($arrows) | Out-Null
    }
}

function Set-BattleStats {
    param($Mon, [AllowNull()]$Stages, [switch]$Enemy, [switch]$Hidden)
    $prefix = if ($Enemy) { 'EnemyStat' } else { 'Stat' }
    $names = @('Atk','Def','Spa','Spd','Spe','Acc','Eva')
    for ($i = 0; $i -lt $names.Count; $i++) {
        $stage = if ($null -ne $Stages) { $Stages[$i] } else { $null }
        # Precisione ed evasione valgono solo in lotta e partono dal 100%: senza dati resta il trattino.
        $percent = $i -ge 5
        if ($percent -and $null -eq $stage) { $controls[$prefix + $names[$i]].Text = '—'; continue }
        Set-BattleStatValue -ControlName ($prefix + $names[$i]) -BaseValue $(if ($percent) { 100 } else { $Mon.($names[$i]) }) -Stage $stage -Percent:$percent -Hidden:$Hidden
    }
}

function Set-WeatherIndicator {
    param([string]$Value, [bool]$Available, [bool]$Pending = $false)
    $icon = $controls.WeatherIcon
    $name = $controls.WeatherName
    $icon.Text = '—'; $icon.Foreground = '#60708C'; $name.Text = if ($Available) { L 'Nessuno' 'None' } else { '—' }; $name.ToolTip = $null
    $weatherValue = ($Value + '').ToLowerInvariant()
    if ($weatherValue.EndsWith(':pending')) {
        $Pending = $true
        $weatherValue = $weatherValue.Substring(0, $weatherValue.Length - 8)
    }
    switch ($weatherValue) {
        'rain'      { $icon.Text = '☂'; $icon.Foreground = '#81B9EF'; $name.Text = L 'Pioggia' 'Rain' }
        'sun'       { $icon.Text = '☀'; $icon.Foreground = '#FFCF4A'; $name.Text = L 'Sole' 'Sunny' }
        'hail'      { $icon.Text = '❄'; $icon.Foreground = '#A8E6FF'; $name.Text = L 'Grandine' 'Hail' }
        'sandstorm' { $icon.Text = '≋'; $icon.Foreground = '#D2A568'; $name.Text = L 'Tempesta di sabbia' 'Sandstorm' }
        'snow'      { $icon.Text = '❄'; $icon.Foreground = '#A8E6FF'; $name.Text = L 'Neve' 'Snow' }
        'strongwinds' { $icon.Text = '≋'; $icon.Foreground = '#81B9EF'; $name.Text = L 'Venti forti' 'Strong Winds' }
    }
    if ($Pending -and $icon.Text -ne '—') {
        $name.Text += '…'
        $name.ToolTip = L 'Meteo della mappa, in attesa di quello della lotta.' 'Map weather; waiting for battle weather.'
    }
}

function Set-StatusIndicator {
    param([string]$Value, [bool]$Available, [switch]$Enemy)
    $prefix = if ($Enemy) { 'Enemy' } else { 'Player' }
    $icon = $controls[($prefix + 'StatusIcon')]
    $badge = $controls[($prefix + 'StatusBadge')]
    $name = $controls[($prefix + 'StatusName')]
    $icon.Text = '—'; $icon.FontSize = 10; $badge.Width = 29; $badge.Background = '#263547'; $badge.ToolTip = $null
    $name.Text = if ($Available) { L 'Nessuno' 'None' } else { '—' }
    if (-not $Available -or [string]::IsNullOrWhiteSpace($Value)) { return }
    $labels = [System.Collections.Generic.List[string]]::new()
    $codes = [System.Collections.Generic.List[string]]::new()
    foreach ($status in ($Value.ToLowerInvariant() -split ':')) {
        switch ($status) {
            'poison'    { $labels.Add((L 'Avvelenato' 'Poison')); $codes.Add((L 'AVV' 'PSN')); $badge.Background = '#9141CB' }
            'toxic'     { $labels.Add((L 'Avvelenato' 'Poison')); $codes.Add((L 'AVV' 'PSN')); $badge.Background = '#9141CB' }
            'paralysis' { $labels.Add((L 'Paralizzato' 'Paralysis')); $codes.Add('PAR'); $badge.Background = '#B88C00' }
            'frozen'    { $labels.Add((L 'Congelato' 'Frozen')); $codes.Add((L 'GEL' 'FRZ')); $badge.Background = '#278BA8' }
            'sleeping'  { $labels.Add((L 'Addormentato' 'Sleeping')); $codes.Add((L 'SON' 'SLP')); $badge.Background = '#62758E' }
            'sleep'     { $labels.Add((L 'Addormentato' 'Sleeping')); $codes.Add((L 'SON' 'SLP')); $badge.Background = '#62758E' }
            'burn'      { $labels.Add((L 'Scottato' 'Burn')); $codes.Add((L 'SCO' 'BRN')); $badge.Background = '#C45C29' }
            'confusion' { $labels.Add((L 'Confuso' 'Confusion')); $codes.Add((L 'CON' 'CNF')); if ($codes.Count -eq 1) { $badge.Background = '#8C71BD' } }
        }
    }
    if ($labels.Count -gt 0) {
        $icon.Text = $codes[0]
        if ($codes.Count -gt 1) {
            $badge.Width = 52
            $icon.FontSize = 9
            $icon.Text = $codes -join '+'
        }
        $name.Text = $labels -join "`n"
        $badge.ToolTip = $labels -join ' + '
    }
}

# I nomi della squadra sono limitati a 10 caratteri dalla ROM. Usiamo un
# prefisso solo quando tutte le voci compatibili hanno lo stesso valore:
# forme o specie diverse non devono essere indovinate.
function Get-PokemonLookupValue {
    param([string]$PokemonName, [hashtable]$Map, [hashtable]$Cache)
    $key = ($PokemonName.Normalize([Text.NormalizationForm]::FormD) -replace '[^A-Za-z0-9]', '').ToUpperInvariant()
    if ($Map.ContainsKey($key)) { return [string]$Map[$key] }
    if ($PokemonName.Trim().Length -ne 10 -or $key.Length -eq 0) { return '' }
    if ($Cache.ContainsKey($key)) { return [string]$Cache[$key] }
    $values = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($candidate in $Map.Keys) {
        if ($candidate.StartsWith($key, [System.StringComparison]::OrdinalIgnoreCase)) {
            [void]$values.Add([string]$Map[$candidate])
            if ($values.Count -gt 1) { break }
        }
    }
    $result = if ($values.Count -eq 1) { [string](@($values)[0]) } else { '' }
    $Cache[$key] = $result
    return $result
}

# Un rettangolo per tipo, uno sopra l'altro: il colore è quello del tipo, la scritta è bianca.
function Set-PokemonTypes {
    param(
        [string]$ControlName,
        [string]$TypeValue
    )
    $panel = $controls[$ControlName]
    $panel.Children.Clear()
    foreach ($typeName in @($TypeValue -split '\|' | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })) {
        $badge = [System.Windows.Controls.TextBlock]::new()
        $badge.Text = (Get-TrackerTypeName $typeName).ToUpperInvariant()
        $badge.Background = if ($moveTypeColors[$typeName]) { $moveTypeColors[$typeName] } else { '#60708C' }
        $badge.Foreground = 'White'
        $badge.FontSize = 12; $badge.FontWeight = 'Bold'; $badge.TextAlignment = 'Center'
        $badge.Width = 74; $badge.Padding = '0,3'; $badge.Margin = '0,2'
        $panel.Children.Add($badge) | Out-Null
    }
}

# Le immagini mancanti si scaricano in sottofondo: un download lento non deve fermare il tracker
# (16/12: 12 s per lo sprite di Lickitung, con avversario e moltiplicatori fermi a inizio lotta).
# Risponde 'ready' (il file c'è), 'pending' (download in corso) o 'failed'.
$spriteDownloads = @{}
$menuIconFailureUntil = @{}
function Get-SpriteFile([string]$Path, [string]$Url) {
    if (Test-Path -LiteralPath $Path) { return 'ready' }
    $download = $script:spriteDownloads[$Path]
    if ($null -eq $download) {
        Remove-Item -LiteralPath "$Path.download" -Force -ErrorAction SilentlyContinue
        $client = New-Object System.Net.WebClient
        $client.Headers['User-Agent'] = 'KaizoLiveTracker/1.0'
        $script:spriteDownloads[$Path] = @{ Client = $client; Task = $client.DownloadFileTaskAsync($Url, "$Path.download") }
        return 'pending'
    }
    if (-not $download.Task.IsCompleted) { return 'pending' }
    $download.Client.Dispose(); $script:spriteDownloads.Remove($Path)
    if ($download.Task.Status -eq 'RanToCompletion') {
        try { Move-Item -LiteralPath "$Path.download" -Destination $Path -Force; return 'ready' } catch {}
    }
    Remove-Item -LiteralPath "$Path.download" -Force -ErrorAction SilentlyContinue
    return 'failed'
}

function Set-PokemonSprite {
    param(
        [string]$PokemonName,
        [bool]$Shiny,
        [string]$ControlName,
        [int]$Species = 0
    )
    $control = $controls[$ControlName]
    $key = ($PokemonName.Normalize([Text.NormalizationForm]::FormD) -replace '[^A-Za-z0-9]', '').ToUpperInvariant()
    $menuOverride = @()
    $spriteId = Get-PokemonLookupValue -PokemonName $PokemonName -Map $pokemonSpriteIdByKey -Cache $pokemonSpriteLookupCache
    if ($Species -gt 0 -and $romSpeciesSpriteData.ContainsKey($Species)) {
        $entry = $romSpeciesSpriteData[$Species]
        $expectedName = [string]$entry[1]
        if ($key -eq $expectedName -or ($key.Length -ge 7 -and ($key.StartsWith($expectedName) -or $expectedName.StartsWith($key)))) {
            $spriteId = [int]$entry[0]
            if ($entry.Count -ge 4) { $menuOverride = @([int]$entry[2], [int]$entry[3]) }
        }
    }
    if ([string]::IsNullOrWhiteSpace($spriteId)) {
        $control.Source = $null
        $control.Tag = "missing:$key"
        $control.Visibility = 'Collapsed'
        return
    }

    $spriteKey = "menu|$spriteId|$Shiny|$($menuOverride -join ',')"
    if ($control.Tag -eq $spriteKey) { return }
    $control.Tag = $spriteKey
    $candidates = if ($Shiny) {
        @(
            @{ File = "champions-menu-$spriteId-shiny.png"; Url = "https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/versions/generation-ix/champions/icons/shiny/$spriteId.png"; MenuIcon = $true },
            @{ File = "home-$spriteId-shiny.png"; Url = "https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/home/shiny/$spriteId.png"; MenuIcon = $true },
            @{ File = "home-$spriteId.png"; Url = "https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/home/$spriteId.png" }
        )
    } else {
        $menu = if ($menuOverride.Count -eq 2) { $menuOverride } elseif ([int]$spriteId -ge 1 -and [int]$spriteId -le 1025) { @([int]$spriteId, 0) } elseif ($pokemonHomeMenuForms.ContainsKey([int]$spriteId)) { @($pokemonHomeMenuForms[[int]$spriteId]) } else { @() }
        if ($menu.Count -eq 2) {
            $number = '{0:D4}' -f [int]$menu[0]
            $form = '{0:D2}' -f [int]$menu[1]
            @(
                @{ File = "home-menu-$number-$form.png"; Url = "https://resource.pokemon-home.com/battledata/img/pokei128/icon${number}_f${form}_s0.png"; MenuIcon = $true },
                @{ File = "champions-menu-$spriteId.png"; Url = "https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/versions/generation-ix/champions/icons/$spriteId.png"; MenuIcon = $true },
                @{ File = "home-$spriteId.png"; Url = "https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/home/$spriteId.png" }
            )
        } else {
            @(
                @{ File = "champions-menu-$spriteId.png"; Url = "https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/versions/generation-ix/champions/icons/$spriteId.png"; MenuIcon = $true },
                @{ File = "home-$spriteId.png"; Url = "https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/pokemon/other/home/$spriteId.png" }
            )
        }
    }

    $spritePath = $null
    foreach ($candidate in $candidates) {
        $cachePath = Join-Path $spriteCachePath $candidate.File
        if ($candidate.MenuIcon -and $script:menuIconFailureUntil[$cachePath] -gt [DateTime]::UtcNow) { continue }
        $state = Get-SpriteFile $cachePath $candidate.Url
        if ($candidate.MenuIcon -and $state -eq 'failed') { $script:menuIconFailureUntil[$cachePath] = [DateTime]::UtcNow.AddSeconds(60) }
        if ($state -eq 'pending') {
            # Senza sprite per ora; il prossimo aggiornamento (250 ms) riguarda se il download è finito.
            $control.Tag = "pending:$spriteKey"
            $control.Source = $null
            $control.Visibility = 'Collapsed'
            return
        }
        if ($state -eq 'ready') {
            $spritePath = $cachePath
            break
        }
    }

    if ($null -eq $spritePath) {
        $control.Source = $null
        $control.Visibility = 'Collapsed'
        return
    }
    try {
        $bitmap = [System.Windows.Media.Imaging.BitmapImage]::new()
        $bitmap.BeginInit()
        $bitmap.CacheOption = [System.Windows.Media.Imaging.BitmapCacheOption]::OnLoad
        $bitmap.DecodePixelWidth = 140
        $bitmap.UriSource = [System.Uri]::new([System.IO.Path]::GetFullPath($spritePath))
        $bitmap.EndInit()
        $bitmap.Freeze()
        $control.Source = $bitmap
        $control.Visibility = 'Visible'
    } catch {
        $control.Source = $null
        $control.Visibility = 'Collapsed'
    }
}

function Get-MoveId {
    param([string]$Move)
    $match = [regex]::Match($Move, '^(\d+):')
    if ($match.Success) { return $match.Groups[1].Value }
    return ''
}

function Merge-DisplayMoves {
    param(
        [psobject]$Mon,
        [string[]]$Moves,
        [bool]$InBattle,
        [string]$Side = 'Player'
    )
    $currentMoves = @($Moves | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
    # Durante la transizione Poly può presentare un record BattleMon con una
    # statistica transitoria diversa, pur essendo lo stesso Pokémon. Per la
    # cache delle mosse l'identità stabile è nome + livello, non le statistiche.
    $signature = "$Side|$($Mon.Name.ToUpperInvariant())|$($Mon.Level)"
    $knownSignature = if ($Side -eq 'Enemy') { $script:lastEnemyMoveSignature } else { $script:lastPlayerMoveSignature }
    $knownMoves = if ($Side -eq 'Enemy') { @($script:lastEnemyMoves) } else { @($script:lastPlayerMoves) }

    if ($knownSignature -eq $signature -and $InBattle -and $currentMoves.Count -lt $knownMoves.Count) {
        $usedCurrentIndexes = @{}
        $restoredMoves = [System.Collections.Generic.List[string]]::new()
        foreach ($knownMove in $knownMoves) {
            $knownId = Get-MoveId $knownMove
            $matchingIndex = -1
            for ($i = 0; $i -lt $currentMoves.Count; $i++) {
                if (-not $usedCurrentIndexes.ContainsKey($i) -and (Get-MoveId $currentMoves[$i]) -eq $knownId) {
                    $matchingIndex = $i
                    break
                }
            }
            if ($matchingIndex -ge 0) {
                $usedCurrentIndexes[$matchingIndex] = $true
                $restoredMoves.Add($currentMoves[$matchingIndex])
            } else {
                # L'assenza transitoria di uno slot BattleMon non equivale a
                # PP esauriti. R41 segnala esplicitamente gli slot a zero.
                $restoredMoves.Add($knownMove)
            }
        }
        if ($currentMoves.Count -gt 0) {
            foreach ($i in 0..($currentMoves.Count - 1)) {
                if (-not $usedCurrentIndexes.ContainsKey($i)) { $restoredMoves.Add($currentMoves[$i]) }
            }
        }
        $currentMoves = @($restoredMoves)
    }

    if ($Side -eq 'Enemy') {
        $script:lastEnemyMoveSignature = $signature
        $script:lastEnemyMoves = @($currentMoves)
    } else {
        $script:lastPlayerMoveSignature = $signature
        $script:lastPlayerMoves = @($currentMoves)
    }
    return $currentMoves
}

# Il tipo con cui la mossa colpisce; '' se dipende da qualcosa che lo snapshot non dice.
function Get-MoveActualType {
    param([string]$MoveType, [string]$MoveKey, [int]$UserItem = -1, [string]$UserTypes = '')
    # Queste mosse sono Normal solo se non c'e' uno strumento che ne cambia
    # il tipo. Un valore ignoto (-1) non basta per dedurlo.
    if ($MoveKey -in @('JUDGMENT','MULTIATTACK','TECHNOBLAST')) { $MoveType = if ($UserItem -eq 0) { 'Normal' } else { '' } }
    # Revelation Dance segue il primo tipo corrente del Pokémon in lotta.
    if ($MoveKey -eq 'REVELATIONDANCE') { $MoveType = @($UserTypes -split '\|')[0] }
    # Per queste mosse il tipo effettivo dipende da condizioni non incluse
    # nello snapshot: il tipo nominale della tabella non è sufficiente.
    if ($MoveKey -in @('WEATHERBALL','TERABLAST','TERRAINPULSE','NATURALGIFT','HIDDENPOWER','RAGINGBULL','IVYCUDGEL')) { return '' }
    if (-not $typeMatchups.ContainsKey($MoveType)) { return '' }
    return $MoveType
}

# STAB: la mossa fa danni ed è di uno dei tipi che il Pokémon ha adesso (dopo la Mega Evoluzione, quelli della Mega).
function Test-MoveStab {
    param([string]$MoveType, [string]$MoveKey, [string]$Category, [int]$UserItem = -1, [string]$UserTypes = '')
    if ($Category -ne 'Physical' -and $Category -ne 'Special') { return $false }
    # Danno fisso, KO in un colpo e Scontro: il gioco non applica lo STAB.
    if ($MoveKey -in @('GUILLOTINE','HORNDRILL','FISSURE','SHEERCOLD','SONICBOOM','DRAGONRAGE','SEISMICTOSS','NIGHTSHADE','PSYWAVE','SUPERFANG','NATURESMADNESS','RUINATION','GUARDIANOFALOLA','ENDEAVOR','FINALGAMBIT','COUNTER','MIRRORCOAT','METALBURST','COMEUPPANCE','BIDE','STRUGGLE')) { return $false }
    $type = Get-MoveActualType -MoveType $MoveType -MoveKey $MoveKey -UserItem $UserItem -UserTypes $UserTypes
    return $type -ne '' -and $type -in ($UserTypes -split '\|')
}

function Get-MoveEffectiveness {
    param([string]$MoveType, [string]$DefenderTypes, [string]$MoveKey, [string]$Category, [int]$UserItem = -1, [string]$UserTypes = '')
    if ($Category -ne 'Physical' -and $Category -ne 'Special') { return '' }
    if ([string]::IsNullOrWhiteSpace($DefenderTypes)) { return '' }
    $MoveType = Get-MoveActualType -MoveType $MoveType -MoveKey $MoveKey -UserItem $UserItem -UserTypes $UserTypes
    if (-not $MoveType) { return '' }
    $types = @($DefenderTypes -split '\|' | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Select-Object -Unique)
    if ($types.Count -lt 1 -or $types.Count -gt 2) { return '' }
    $multiplier = 1.0
    foreach ($defender in $types) {
        if (-not $typeMatchups.ContainsKey($defender)) { return '' }
        $attackTypes = if ($MoveKey -eq 'FLYINGPRESS') { @('Fighting', 'Flying') } else { @($MoveType) }
        foreach ($attack in $attackTypes) {
            $matchup = $typeMatchups[$attack]
            $factor = if ($defender -in ($matchup[2] -split ' ')) { 0.0 } elseif ($defender -in ($matchup[0] -split ' ')) { 2.0 } elseif ($defender -in ($matchup[1] -split ' ')) { 0.5 } else { 1.0 }
            if ($MoveKey -eq 'FREEZEDRY' -and $defender -eq 'Water') { $factor = 2.0 }
            if ($MoveKey -eq 'THOUSANDARROWS' -and $defender -eq 'Flying') { $factor = 1.0 }
            $multiplier *= $factor
        }
    }
    return '(x' + $multiplier.ToString('0.##', [System.Globalization.CultureInfo]::InvariantCulture) + ')'
}

function Clear-MoveSelection {
    $script:selectedMove = $null
    if ($null -ne $controls.MoveDescriptionName) { $controls.MoveDescriptionName.Text = L 'Scegli una mossa' 'Select a move' }
    if ($null -ne $controls.MoveDescriptionText) { $controls.MoveDescriptionText.Text = L "Fai clic su una mossa per vederne l'effetto." 'Click a move to see its effect.' }
    foreach ($prefix in @('Move', 'EnemyMove')) {
        foreach ($index in 1..4) {
            $control = $controls[($prefix + $index)]
            if ($null -ne $control) { $control.FontWeight = [System.Windows.FontWeights]::Normal }
        }
    }
    if ($null -ne $controls.MoveDescriptionScroll) { $controls.MoveDescriptionScroll.ScrollToVerticalOffset(0) }
}

function Select-MoveDescription {
    param([object]$Entry)
    if ($null -eq $Entry -or $Entry.Id -lt 1) { return }
    Clear-MoveSelection
    $script:selectedMove = $Entry
    $control = $controls[($Entry.Prefix + $Entry.Index)]
    if ($null -ne $control) { $control.FontWeight = [System.Windows.FontWeights]::Bold }
    if ($null -ne $controls.MoveDescriptionName) { $controls.MoveDescriptionName.Text = $Entry.Name }
    $description = if ($Entry.Id -lt $moveDescriptions.Count) { [string]$moveDescriptions[$Entry.Id] } else { '' }
    $description = Get-TrackerMoveDescription $Entry.RomName $description
    if ([string]::IsNullOrWhiteSpace($description)) { $description = L 'Descrizione non disponibile.' 'Description not available.' }
    if ($null -ne $controls.MoveDescriptionText) { $controls.MoveDescriptionText.Text = $description }
}

function Register-MoveSelectionHandlers {
    foreach ($prefix in @('Move', 'EnemyMove')) {
        foreach ($index in 1..4) {
            $control = $controls[($prefix + $index)]
            if ($null -eq $control) { continue }
            $control.Focusable = $true
            $control.Add_MouseLeftButtonUp({ param($sender, $eventArgs) if ($null -ne $sender.Tag) { Select-MoveDescription $sender.Tag } })
            $control.Add_KeyDown({ param($sender, $eventArgs)
                if ($null -ne $sender.Tag -and ($eventArgs.Key -eq [System.Windows.Input.Key]::Enter -or $eventArgs.Key -eq [System.Windows.Input.Key]::Space)) {
                    Select-MoveDescription $sender.Tag
                    $eventArgs.Handled = $true
                }
            })
        }
    }
}

function Set-MoveRow {
    param([int]$Index, [string]$Value, [string]$Prefix = 'Move', [string]$DefenderTypes = '', [int]$UserItem = -1, [string]$UserTypes = '', [string]$OwnerName = '')
    $nameControl = $controls[($Prefix + $Index)]
    $typeControl = $controls[($Prefix + 'Type' + $Index)]
    $classControl = $controls[($Prefix + 'Class' + $Index)]
    $dataControl = $controls[($Prefix + 'Data' + $Index)]
    $ppControl = $controls[($Prefix + 'Pp' + $Index)]
    $effectControl = if ($Prefix -eq 'Move') { $controls[('MoveEffect' + $Index)] } else { $null }
    if ($null -ne $effectControl) { $effectControl.Text = '' }
    # A stale/partial XAML map must never stop the periodic RAM refresh.  The
    # expected controls are registered above, but leave that single row alone
    # if a future layout deliberately removes one of them.
    if ($null -eq $nameControl -or $null -eq $typeControl -or $null -eq $classControl -or $null -eq $dataControl -or $null -eq $ppControl) { return }
    if ([string]::IsNullOrWhiteSpace($Value)) {
        $nameControl.Tag = $null; $nameControl.Cursor = $null; $nameControl.ToolTip = $null
        if ($script:selectedMove -and $script:selectedMove.Prefix -eq $Prefix -and $script:selectedMove.Index -eq $Index) { Clear-MoveSelection }
        $nameControl.Text = '—'; $nameControl.Foreground = '#F7F8FF'; $typeControl.Text = '—'; $typeControl.Foreground = '#F7F8FF'; $classControl.Text = '—'; $classControl.Foreground = '#F7F8FF'; $dataControl.Text = '— / —'; $dataControl.Foreground = '#F7F8FF'; $ppControl.Text = '—'; $ppControl.Foreground = '#F7F8FF'; return
    }
    # R41 aggiunge lo slot sorgente come quinto campo: il quarto rimane il
    # nome della mossa e gli apostrofi vengono passati intatti.
    # R100 aggiunge in coda i dati della ROM: potenza e precisione (vuote se il gioco non le mostra), tipo e classe.
    $parts = $Value -split ':', 9
    $moveName = $moveNames[[string]$parts[0]]
    # R35: ID:PP attuali:PP massimi:nome. I vecchi snapshot ID:PP:nome
    # restano leggibili per non mostrare valori sbagliati nel passaggio.
    $isR35Format = $parts.Count -ge 4
    $nameFromRom = if ($isR35Format) { $parts[3] } elseif ($parts.Count -gt 2) { $parts[2] } else { '' }
    $romName = if (-not [string]::IsNullOrWhiteSpace($nameFromRom)) { $nameFromRom } elseif ($moveName) { $moveName } else { '' }
    $nameControl.Text = if ($romName) { Get-TrackerMoveName $romName } else { (L 'Mossa' 'Move') + " #$($parts[0])" }
    $moveId = 0
    if ([int]::TryParse($parts[0], [ref]$moveId) -and $moveId -gt 0) {
        $entry = [pscustomobject]@{ Id = $moveId; Name = $nameControl.Text; RomName = $romName; Prefix = $Prefix; Index = $Index; OwnerName = $OwnerName }
        $nameControl.Tag = $entry
        $nameControl.Cursor = [System.Windows.Input.Cursors]::Hand
        $nameControl.ToolTip = L 'Fai clic per la descrizione della mossa.' 'Click to view this move description.'
    } else {
        $entry = $null; $nameControl.Tag = $null; $nameControl.Cursor = $null; $nameControl.ToolTip = $null
    }
    if ($script:selectedMove -and $script:selectedMove.Prefix -eq $Prefix -and $script:selectedMove.Index -eq $Index) {
        if ($null -eq $entry -or $script:selectedMove.Id -ne $entry.Id -or $script:selectedMove.OwnerName -ne $entry.OwnerName) {
            Clear-MoveSelection
        } elseif ($script:selectedMove.Name -ne $entry.Name) {
            Select-MoveDescription $entry
        }
    }
    $currentPp = if ($parts.Count -gt 1) { $parts[1] } else { '' }
    $maximumPp = if ($isR35Format) { $parts[2] } else { '' }
    $ppControl.Text = if ([string]::IsNullOrWhiteSpace($currentPp)) { '—' } elseif ([string]::IsNullOrWhiteSpace($maximumPp)) { $currentPp } else { "$currentPp / $maximumPp" }

    # Dal nome della ROM (inglese), non da quello a schermo che può essere tradotto.
    $moveKey = ($romName -replace '[^A-Za-z0-9]', '').ToUpperInvariant()
    $powerText = if ($parts[5]) { $parts[5] } else { '—' }
    $accuracyText = if ($parts[6]) { "$($parts[6])%" } else { '—' }
    $dataControl.Text = "$powerText / $accuracyText"

    # [string]: se il bridge è più vecchio tipo e classe mancano, e non devono svuotare le altre righe.
    $typeName = [string]$parts[7]
    if ($moveKey -eq 'REVELATIONDANCE' -and -not [string]::IsNullOrWhiteSpace($UserTypes)) {
        $primaryType = @($UserTypes -split '\|')[0]
        if ($typeMatchups.ContainsKey($primaryType)) { $typeName = $primaryType }
    }
    $typeColor = $moveTypeColors[$typeName]
    if ([string]::IsNullOrWhiteSpace($typeColor)) { $typeColor = '#F7F8FF' }
    $typeBrush = [System.Windows.Media.BrushConverter]::new().ConvertFromString($typeColor)
    $nameControl.Foreground = $typeBrush
    $typeControl.Text = if ([string]::IsNullOrWhiteSpace($typeName)) { '—' } else { (Get-TrackerTypeName $typeName).ToUpperInvariant() }
    $typeControl.Foreground = $typeBrush
    $category = [string]$parts[8]
    if ($null -ne $effectControl) { $effectControl.Text = Get-MoveEffectiveness -MoveType $typeName -DefenderTypes $DefenderTypes -MoveKey $moveKey -Category $category -UserItem $UserItem -UserTypes $UserTypes }
    # Potenza, precisione e PP in verde quando la mossa ha lo STAB.
    $stab = Test-MoveStab -MoveType $typeName -MoveKey $moveKey -Category $category -UserItem $UserItem -UserTypes $UserTypes
    $dataControl.Foreground = if ($stab) { '#4CEB76' } else { '#F7F8FF' }
    $ppControl.Foreground = $dataControl.Foreground
    $classControl.Text = if ([string]::IsNullOrWhiteSpace($category)) { '—' } else { (L $moveCategoryNames[$category] $category).ToUpperInvariant() }
    $classColor = $moveCategoryColors[$category]
    if ([string]::IsNullOrWhiteSpace($classColor)) { $classColor = '#F7F8FF' }
    $classControl.Foreground = [System.Windows.Media.BrushConverter]::new().ConvertFromString($classColor)
}

function Clear-EnemyMon {
    $script:lastEnemyMoveSignature = $null
    $script:lastEnemyMoves = @()
    $controls.EnemySprite.Source = $null
    $controls.EnemySprite.Tag = $null
    $controls.EnemySprite.Visibility = 'Collapsed'
    $controls.EnemyName.Text = L 'NESSUN AVVERSARIO' 'NO OPPONENT'
    Set-PokemonTypes 'EnemyTypes' ''
    $controls.EnemyLevel.Text = 'LV. —'
    $controls.EnemyHp.Text = (L 'PS' 'HP') + ' — / —'
    $controls.EnemyHpBar.Value = 0
    $controls.EnemyDetails.Text = (L 'Natura' 'Nature') + ': —'
    $controls.EnemyItem.Text = (L 'Oggetto' 'Item') + ' —'
    $controls.EnemyAbility.Text = (L 'Abilità' 'Ability') + ' —'
    $controls.EnemyAbilityDescription.Text = ''
    $controls.EnemyShiny.Visibility = 'Collapsed'
    $controls.EnemyStatAtk.Text = '—'; $controls.EnemyStatDef.Text = '—'; $controls.EnemyStatSpa.Text = '—'; $controls.EnemyStatSpd.Text = '—'; $controls.EnemyStatSpe.Text = '—'; $controls.EnemyStatBst.Text = '—'; $controls.EnemyStatAcc.Text = '—'; $controls.EnemyStatEva.Text = '—'
    Set-StatusIndicator -Value '' -Available $false -Enemy
    Set-NatureStatColors -Enemy
    1..4 | ForEach-Object { Set-MoveRow $_ '' 'EnemyMove' }
}

# Oggetto tenuto, col nome che il bridge legge nella ROM; con un bridge vecchio resta il numero.
function Get-HeldItemText([int]$Item, [string]$Name) {
    if ($Item -le 0) { return (L 'Oggetto' 'Item') + ' —' }
    return (L 'Oggetto' 'Item') + $(if ($Name) { ": $(Get-TrackerItemName $Name)" } else { " #$Item" })
}

# Barra accanto a quella dell'avversario: il tuo Pokémon, se ha una Mega e in quale città trovi la megapietra.
$myMegaState = @{ Name = $null; Species = 0; Stones = '' }
function Set-MyMega($Player, [bool]$InBattle) {
    $species = if ($Player) { [int]$Player.Species } else { 0 }
    # In lotta la Mega Evoluzione e Trasformazione cambiano la specie ma non il Pokémon: resta la riga di prima.
    if ("$($Player.Name)" -eq $myMegaState.Name -and ($InBattle -or $species -eq $myMegaState.Species)) { return }
    $myMegaState.Name = "$($Player.Name)"
    $myMegaState.Species = $species
    $myMegaState.Stones = if ($Player) { Get-TrackerMegaStones $script:trackerExtras $species } else { '' }
    $line = $controls.MyMega.Inlines
    $line.Clear()
    $line.Add([System.Windows.Documents.Run]::new((L 'Il mio Pokémon' 'My Pokémon') + '   '))
    if (-not $Player) { $line.Add([System.Windows.Documents.Run]::new('—')); return }
    $name = [System.Windows.Documents.Run]::new($Player.Name.ToUpper())
    $name.FontWeight = [System.Windows.FontWeights]::Bold
    $name.Foreground = '#F7F8FF'
    $mega = [System.Windows.Documents.Run]::new(' · ' + $(if ($myMegaState.Stones) { 'Mega: ' + $myMegaState.Stones } else { L 'nessuna Mega' 'no Mega' }))
    if ($myMegaState.Stones) { $mega.Foreground = '#D8F46B' }
    $line.Add($name)
    $line.Add($mega)
}

# Indice forme con Mega, comprese le Mega già trasformate; richiede una
# coppia esplicita nella tabella sprite per non confondere Yanmega con una Mega.
$wildMegaSpriteIds = @{}
$wildKnownSpriteIds = @{}
foreach ($spriteKey in $pokemonSpriteIdByKey.Keys) {
    $spriteId = [int]$pokemonSpriteIdByKey[$spriteKey]
    $wildKnownSpriteIds[$spriteId] = $true
    if ($spriteKey -match '^(.+)MEGA(?:X|Y|Z)?$') {
        $baseKey = $Matches[1]
        if ($pokemonSpriteIdByKey.ContainsKey($baseKey)) {
            $wildMegaSpriteIds[[int]$pokemonSpriteIdByKey[$baseKey]] = $true
            $wildMegaSpriteIds[$spriteId] = $true
        }
    }
}

# L'indicazione Mega riguarda solo un avversario selvatico confermato dal bridge.
function Set-WildMega($Enemy, [bool]$IsWild) {
    if (-not $IsWild -or -not $Enemy -or [int]$Enemy.Species -le 0) {
        $controls.WildMega.Visibility = 'Collapsed'
        $controls.WildMega.Text = ''
        return
    }
    $key = (([string]$Enemy.Name).Normalize([Text.NormalizationForm]::FormD) -replace '[^A-Za-z0-9]', '').ToUpperInvariant()
    $entry = $romSpeciesSpriteData[[int]$Enemy.Species]
    $expectedName = if ($entry) { ([string]$entry[1]).Normalize([Text.NormalizationForm]::FormD).ToUpperInvariant() -replace '[^A-Z0-9]', '' } else { '' }
    $matchingName = $key -eq $expectedName -or (([string]$Enemy.Name).Trim().Length -eq 10 -and $key.Length -gt 0 -and $expectedName.StartsWith($key))
    if (-not $expectedName -or -not $matchingName) {
        $controls.WildMega.Text = '· Mega: —'
        $controls.WildMega.Visibility = 'Visible'
        return
    }
    $stones = Get-TrackerMegaStones $script:trackerExtras ([int]$Enemy.Species)
    # Confronta la forma effettiva, non soltanto il nome: Slowbro di Galar,
    # ad esempio, non può usare la Mega del normale. Anche Rayquaza e una
    # Mega già evoluta sono riconosciuti senza dipendere dalle megapietre.
    $spriteId = [int]$entry[0]
    $hasMega = [bool]$stones -or $wildMegaSpriteIds.ContainsKey($spriteId)
    $controls.WildMega.Text = if ($hasMega) { L '· Mega disponibile' '· Mega available' } elseif ($wildKnownSpriteIds.ContainsKey($spriteId)) { L '· nessuna Mega' '· no Mega' } else { '· Mega: —' }
    $controls.WildMega.Visibility = 'Visible'
}

function Clear-LiveMon {
    # Il file del bridge può contenere player= vuoto. Non lasciare a schermo
    # l'ultimo Pokémon letto: sarebbe un dato vecchio e fuorviante.
    Set-MyMega $null
    $controls.PlayerSprite.Source = $null
    $controls.PlayerSprite.Tag = $null
    $controls.PlayerSprite.Visibility = 'Collapsed'
    $controls.PlayerName.Text = L 'NESSUN SEGNALE' 'NO SIGNAL'
    Set-PokemonTypes 'PlayerTypes' ''
    $controls.PlayerLevel.Text = 'LV. —'
    $controls.PlayerHp.Text = (L 'PS' 'HP') + ' — / —'
    $controls.PlayerHpBar.Value = 0
    $controls.PlayerDetails.Text = (L 'Natura' 'Nature') + ': —'
    $controls.PlayerItem.Text = (L 'Oggetto' 'Item') + ' —'
    $controls.PlayerAbility.Text = (L 'Abilità' 'Ability') + ' —'
    $controls.PlayerAbilityDescription.Text = ''
    $controls.PlayerShiny.Visibility = 'Collapsed'
    $controls.StatAtk.Text = '—'; $controls.StatDef.Text = '—'; $controls.StatSpa.Text = '—'; $controls.StatSpd.Text = '—'; $controls.StatSpe.Text = '—'; $controls.StatBst.Text = '—'; $controls.StatAcc.Text = '—'; $controls.StatEva.Text = '—'
    Set-StatusIndicator -Value '' -Available $false
    Set-WeatherIndicator -Value '' -Available $false
    Set-NatureStatColors
    $script:lastPlayerMoveSignature = $null
    $script:lastPlayerMoves = @()
    $script:missingEnemySinceUtc = $null
    $script:lastEnemyMoveSignature = $null
    $script:lastEnemyMoves = @()
    1..4 | ForEach-Object { Set-MoveRow $_ '' }
    Set-LevelUpSchedule -Levels @() -NoBridgeData
    Clear-EnemyMon
}

function Set-StarterPreview([string]$Payload, [string]$RivalPayload = '') {
    if ($Payload -match '^([012]):([^:;,\r\n]{1,60})$') {
        $sides = @((L 'SINISTRA' 'LEFT'), (L 'CENTRO' 'CENTER'), (L 'DESTRA' 'RIGHT'))
        $rival = L 'RIVALE' 'RIVAL'
        $position = $sides[[int]$Matches[1]]
        $name = $Matches[2]
        $text = (L 'ANTEPRIMA STARTER' 'STARTER PREVIEW') + ": $position · $name"
        if ($RivalPayload -match '^([012?]):([^:;,\r\n]{1,60})$') {
            $rivalIndex = $Matches[1]; $rivalName = $Matches[2]
            if ($rivalIndex -eq '?') { $text += "   |   ${rival}: $rivalName" }
            else { $rivalPosition = $sides[[int]$rivalIndex]; $text += "   |   ${rival}: $rivalPosition · $rivalName" }
        }
        $controls.StarterPreview.Text = $text
        $controls.StarterPreview.Visibility = 'Visible'
    } else {
        $controls.StarterPreview.Text = ''
        $controls.StarterPreview.Visibility = 'Collapsed'
    }
}

$pokeBallImages = $null
$pokeBallRetryUtc = [DateTime]::MinValue
$opponentPartyShown = $null

# Icona della Poké Ball (PokeAPI, in cache come gli sprite) e la sua copia grigia per i Pokémon esausti.
function Get-PokeBallImages {
    if ($null -ne $script:pokeBallImages -or [DateTime]::UtcNow -lt $script:pokeBallRetryUtc) { return $script:pokeBallImages }
    $path = Join-Path $spriteCachePath 'item-poke-ball.png'
    # Finché il download è in corso restano i pallini disegnati; la riga si ridisegna quando arriva.
    if ((Get-SpriteFile $path 'https://raw.githubusercontent.com/PokeAPI/sprites/master/sprites/items/poke-ball.png') -eq 'pending') { return $null }
    try {
        $live = [System.Windows.Media.Imaging.BitmapImage]::new()
        $live.BeginInit()
        $live.CacheOption = [System.Windows.Media.Imaging.BitmapCacheOption]::OnLoad
        $live.UriSource = [Uri]::new($path)
        $live.EndInit()
        $live.Freeze()
        $gray = [System.Windows.Media.Imaging.FormatConvertedBitmap]::new($live, [System.Windows.Media.PixelFormats]::Gray8, $null, 0)
        $gray.Freeze()
        # Gray8 perde la trasparenza: la sagoma torna con la maschera dell'immagine a colori.
        $mask = [System.Windows.Media.ImageBrush]::new($live)
        $mask.Freeze()
        $script:pokeBallImages = @{ Live = $live; Fainted = $gray; Mask = $mask }
    } catch {
        # Senza rete: pallini disegnati, nuovo tentativo fra un minuto.
        $script:pokeBallRetryUtc = [DateTime]::UtcNow.AddMinutes(1)
    }
    return $script:pokeBallImages
}

# enemyparty del bridge: "wild", "trainer:1,0,…" (1 = in forze, 0 = esausto) o vuoto fuori lotta.
function Set-OpponentParty([string]$Value) {
    $images = if ($Value -like 'trainer:*') { Get-PokeBallImages } else { $null }
    $key = "$Value|$($null -ne $images)"
    if ($script:opponentPartyShown -eq $key) { return }
    $script:opponentPartyShown = $key
    $controls.OpponentBalls.Children.Clear()
    $controls.OpponentWild.Visibility = if ($Value -eq 'wild') { 'Visible' } else { 'Collapsed' }
    $controls.OpponentNone.Visibility = if ($Value -eq 'wild' -or $Value -match '^trainer:([01](,[01])*)$') { 'Collapsed' } else { 'Visible' }
    if ($Value -notmatch '^trainer:([01](,[01])*)$') { return }
    foreach ($slot in ($Matches[1] -split ',')) {
        $alive = $slot -eq '1'
        if ($null -ne $images) {
            $ball = [System.Windows.Controls.Image]::new()
            $ball.Source = if ($alive) { $images.Live } else { $images.Fainted }
            if (-not $alive) { $ball.OpacityMask = $images.Mask }
            $ball.Width = 26
            $ball.Height = 26
            $ball.Margin = [System.Windows.Thickness]::new(-4,-7,-2,-7)
        } else {
            $ball = [System.Windows.Shapes.Ellipse]::new()
            $ball.Width = 12
            $ball.Height = 12
            $ball.Fill = if ($alive) { '#E8403A' } else { '#6B6F78' }
            $ball.Stroke = '#F0F0F0'
            $ball.Margin = [System.Windows.Thickness]::new(0,0,4,0)
        }
        $ball.ToolTip = if ($alive) { L 'In forze' 'Healthy' } else { L 'Esausto' 'Fainted' }
        [void]$controls.OpponentBalls.Children.Add($ball)
    }
}

function Update-Overlay {
    param([switch]$Paused)   # ridisegna anche l'ultimo frame di un mGBA in pausa
    if (-not (Test-Path -LiteralPath $livePath)) {
        Set-WildMega $null $false
        Set-OpponentParty ''
        $controls.BridgeHint.Visibility = 'Collapsed'
        $controls.OpponentParty.Visibility = 'Visible'
        Sync-TrackerExtrasCoverage $null ''
        Set-StarterPreview ''
        $script:missingPlayerSinceUtc = $null
        Clear-LiveMon
        $controls.LiveState.Text = L 'IN ATTESA' 'WAITING'
        $controls.LiveState.Foreground = '#FFCF4A'
        $controls.BridgeHint.Text = L 'Premi AVVIA LA ROM nel launcher.' 'Press LAUNCH ROM in the launcher.'
        $controls.LastUpdate.Text = L 'Nessun dato ricevuto.' 'No data received.'
        return
    }
    try {
        $liveFile = Get-Item -LiteralPath $livePath -ErrorAction Stop
        # Se mGBA si chiude o la ROM va in crash, il file resta con l'ultimo
        # frame. Non lasciare quindi a schermo dati morti della run precedente.
        if (-not $Paused -and ([DateTime]::UtcNow - $liveFile.LastWriteTimeUtc).TotalSeconds -gt $bridgeStaleAfterSeconds) {
            Set-WildMega $null $false
            Sync-TrackerExtrasCoverage $null ''
            Set-StarterPreview ''
            # Brevi pause di mGBA (caricamenti, menu o una lettura RAM
            # incompleta) non devono svuotare il nemico e lasciare solo dati
            # apparentemente mancanti. Dopo dieci secondi manteniamo l'ultimo
            # frame valido, chiaramente marcato come sospeso, e riprendiamo
            # automaticamente appena il bridge torna a scrivere.
            $controls.LiveState.Text = L 'BRIDGE IN PAUSA' 'BRIDGE PAUSED'
            $controls.LiveState.Foreground = '#FF9D69'
            $controls.BridgeHint.Text = L "In attesa di un frame nuovo di mGBA; restano gli ultimi dati validi." 'Waiting for a fresh mGBA frame; displaying the last valid data.'
            $controls.BridgeHint.Visibility = 'Collapsed'
            $controls.OpponentParty.Visibility = 'Visible'
            $controls.LastUpdate.Text = L "L'ultimo frame valido è in pausa per ora." 'Last valid frame is temporarily paused.'
            return
        }
        $lines = Get-Content -LiteralPath $livePath -Encoding UTF8 -ErrorAction Stop
        $data = @{}
        foreach ($line in $lines) { $pair = $line -split '=', 2; if ($pair.Count -eq 2) { $data[$pair[0]] = $pair[1] } }
        # Il bridge riscrive il file molto spesso. Se Windows lo legge mentre
        # contiene solo le prime righe, conserva l'ultimo frame completo
        # invece di far lampeggiare il pannello su "nessun segnale".
        if (-not ($data.ContainsKey('version') -and $data.ContainsKey('status') -and $data.ContainsKey('player') -and $data.ContainsKey('enemy'))) { return }
        # Le città delle megapietre seguono la settimana in gioco; quando cambiano si riscrive anche la barra del mio Pokémon.
        if ($data.ContainsKey('megashops') -and (Set-TrackerMegaShops $script:trackerExtras $data.megashops)) { $myMegaState.Name = $null }
        # La barra indica solo la squadra avversaria, anche se il Pokémon del
        # giocatore non è ancora disponibile. Un frame parziale conserva i dati.
        $controls.BridgeHint.Visibility = 'Collapsed'
        $controls.OpponentParty.Visibility = 'Visible'
        if ($data.status -eq 'reset' -or $data.status -eq 'read_error') {
            Set-OpponentParty ''
        } elseif ($data.bridge -eq 'mGBA' -and $data.ContainsKey('enemyparty')) {
            Set-OpponentParty ([string]$data.enemyparty)
        }
        # Fine della run (KO, poi lo schermo si scurisce): il pannello FINE RUN si apre da solo, una volta.
        # Solo con runover presente: un file troncato dopo "enemy=" non deve far credere che la run sia ripresa.
        if ($data.ContainsKey('runover')) {
            $runEndState.CanRetry = $data.retry -eq '1'
            if ($data.runover -eq '1') {
                if (-not $runEndState.RunOver) {
                    $runEndState.RunOver = $true
                    $runEndState.AutoError = $false
                    try {
                        if (-not (Invoke-TrackerAutoStartOver -RunEndState $runEndState -ResetRequestPath $resetRequestPath)) {
                            Show-TrackerExtrasView -State $script:trackerExtras -Key 'runEnd'
                        }
                    } catch {
                        # Se non possiamo comunicare col bridge, lascia disponibili
                        # le scelte manuali e segnala il problema.
                        $runEndState.AutoError = $true
                        Show-TrackerExtrasView -State $script:trackerExtras -Key 'runEnd'
                    }
                }
            } else {
                $runEndState.RunOver = $false
                $runEndState.AutoResetSent = $false
            }
        }
        # Borsa uova: si apre da sola quando parli con l'addetto e, se è a schermo, si ridisegna quando cambia qualcosa.
        if ($data.ContainsKey('eggmenu')) {
            $bagStamp = if ([IO.File]::Exists($eggBagPath)) { [IO.File]::GetLastWriteTimeUtc($eggBagPath).Ticks } else { 0 }
            $eggKey = "$($data.eggmenu)|$($data.eggmenukind)|$($data.eggnote)|$bagStamp"
            if ($eggKey -ne $eggState.Key) {
                $opened = $data.eggmenu -and $data.eggmenu -ne $eggState.Menu
                $eggState.Key = $eggKey; $eggState.Menu = [string]$data.eggmenu; $eggState.MenuKind = [string]$data.eggmenukind; $eggState.Note = [string]$data.eggnote
                if ($opened -or $script:trackerExtras.ActiveView -eq 'eggBag') { Show-TrackerExtrasView -State $script:trackerExtras -Key 'eggBag' }
            }
        }
        if ($data.status -in @('active_no_player','active','active_scanned') -and $data.ContainsKey('starterpreview')) { Set-StarterPreview $data.starterpreview $data.rivalstarter } else { Set-StarterPreview '' }
        $player = Parse-Mon $data.player
        $enemy = Parse-Mon $data.enemy
        # Richiede un frame completo con flag selvatico esplicito: mai negli
        # incontri con allenatori o quando l'avversario non è ancora noto.
        $isWild = $data.bridge -eq 'mGBA' -and $data.status -notin @('reset','read_error') -and $data.ContainsKey('enemyparty') -and $data.enemyparty -eq 'wild' -and $data.wildconfirmed -eq '1'
        Set-WildMega $enemy $isWild
        # Dal bridge: i tipi veri della ROM e, in lotta, quelli del momento (Mega Evoluzione compresa). Dal nome solo se mancano.
        $playerTypes = if (-not $player) { '' } elseif ($data.playertypes) { [string]$data.playertypes } else { Get-PokemonLookupValue -PokemonName $player.Name -Map $pokemonTypeByKey -Cache $pokemonTypeLookupCache }
        Sync-TrackerExtrasCoverage $player $playerTypes
        $enemyTypes = if (-not $enemy) { '' } elseif ($data.ContainsKey('enemytypes')) { [string]$data.enemytypes } else { Get-PokemonLookupValue -PokemonName $enemy.Name -Map $pokemonTypeByKey -Cache $pokemonTypeLookupCache }
        if ($enemyTypes) {
            $defenderTypeParts = @($enemyTypes -split '\|')
            if ($defenderTypeParts.Count -gt 2 -or @($defenderTypeParts | Where-Object { -not $typeMatchups.ContainsKey($_) }).Count -gt 0) { $enemyTypes = '' }
        }
        $levelUpSchedule = if ($data.ContainsKey('learnlevels')) { Parse-LevelUpSchedule $data.learnlevels } else { @() }
        if ($data.status -eq 'reset') {
            $script:missingPlayerSinceUtc = $null
            Clear-LiveMon
            $controls.LiveState.Text = L 'RUN AZZERATA' 'RUN RESET'
            $controls.LiveState.Foreground = '#7DEBDB'
            $controls.BridgeHint.Text = L "Run azzerata: il bridge di mGBA ha riavviato l'emulatore." 'Run reset: emulator restarted by the mGBA bridge.'
            $controls.LastUpdate.Text = (L 'Nuova run · aggiornato alle' 'New run · updated') + " $(Get-Date -Format 'HH:mm:ss')"
            return
        }
        if ($null -eq $player) {
            # A velocità elevata mGBA può produrre un singolo snapshot vuoto
            # nel cambio campo -> battaglia. Mantieni il frame precedente per
            # un secondo, poi svuota davvero il pannello se non arriva nulla.
            $nowUtc = [DateTime]::UtcNow
            if ($null -eq $script:missingPlayerSinceUtc) { $script:missingPlayerSinceUtc = $nowUtc }
            $inShortTransition = (($nowUtc - $script:missingPlayerSinceUtc).TotalMilliseconds -lt 1000)
            if (-not $inShortTransition) { Clear-LiveMon }
            if ($data.bridge -eq 'mGBA') {
                $controls.LiveState.Text = if ($data.status -eq 'read_error') { L 'ERRORE RAM' 'RAM ERROR' } else { L 'BRIDGE ATTIVO' 'BRIDGE ACTIVE' }
                $controls.LiveState.Foreground = if ($data.status -eq 'read_error') { '#FF9D69' } else { '#7DEBDB' }
                $controls.BridgeHint.Text = if ($data.status -eq 'read_error') { (L 'mGBA ha caricato lo script, ma la lettura della RAM ha dato:' 'mGBA loaded the script, but the RAM read returned:') + " $($data.error)" } elseif ($inShortTransition) { L 'Entrata in lotta: in attesa del prossimo frame valido.' 'Battle transition: waiting for the next valid frame.' } else { (L "mGBA ha caricato il bridge, ma agli indirizzi di BPRE non c'è un Pokémon valido." 'mGBA loaded the bridge. No valid Pokémon at the BPRE addresses.') + " $($data.diagnostic)" }
                $controls.LastUpdate.Text = if ($data.status -eq 'read_error') {
                    (L 'Errore lettura RAM:' 'RAM read error:') + " $($data.error)"
                } else {
                    (L 'Bridge di mGBA attivo · frame' 'mGBA bridge active · frame') + " $($data.frame) · " + (L 'aggiornato alle' 'updated') + " $(Get-Date -Format 'HH:mm:ss')"
                }
            }
            return
        }
        $script:missingPlayerSinceUtc = $null
        if ($player.Hp -le 0) {
            Clear-LiveMon
            $controls.LiveState.Text = L 'RUN FINITA' 'RUN OVER'
            $controls.LiveState.Foreground = '#FF9D69'
            $controls.BridgeHint.Text = L 'Il tuo Pokémon è esausto: scegli in FINE RUN cosa fare.' 'Your Pokémon fainted: choose in RUN END what to do next.'
            $controls.LastUpdate.Text = (L 'KO rilevato · aggiornato alle' 'Faint detected · updated') + " $(Get-Date -Format 'HH:mm:ss')"
            return
        }
        $ratio = if ($player.MaxHp -gt 0) { [Math]::Max(0, [Math]::Min(100, ($player.Hp / $player.MaxHp) * 100)) } else { 0 }
        $controls.PlayerName.Text = $player.Name.ToUpper()
        Set-MyMega $player ($null -ne $enemy)
        Set-PokemonTypes -ControlName 'PlayerTypes' -TypeValue $playerTypes
        Set-PokemonSprite -PokemonName $player.Name -Shiny ($player.Shiny -eq 1) -ControlName 'PlayerSprite' -Species $player.Species
        $controls.PlayerLevel.Text = "LV.$($player.Level)"
        $controls.PlayerHp.Text = (L 'PS' 'HP') + " $($player.Hp)/$($player.MaxHp)"
        $controls.PlayerHpBar.Value = $ratio
        $playerNature = if ($player.Nature -ge 0 -and $player.Nature -lt $natures.Count) { Get-TrackerNatureName $player.Nature $natures[$player.Nature] } else { '—' }
        $controls.PlayerDetails.Text = (L 'Natura' 'Nature') + ": $playerNature"
        $controls.PlayerItem.Text = Get-HeldItemText $player.Item $data.playeritem
        $controls.PlayerAbility.Text = (L 'Abilità' 'Ability') + ": $(Get-AbilityName $player.Ability)"
        $controls.PlayerAbilityDescription.Text = Get-AbilityDescription $player.Ability
        $controls.PlayerShiny.Visibility = if ($player.Shiny -eq 1) { 'Visible' } else { 'Collapsed' }
        $playerStages = Parse-StatStages -Value $data.playerstages
        Set-BattleStats -Mon $player -Stages $playerStages
        Set-WeatherIndicator -Value $data.weather -Available ($data.ContainsKey('weather')) -Pending ($data.weatherpending -eq '1')
        Set-StatusIndicator -Value $data.playerstatus -Available ($data.ContainsKey('playerstatus'))
        $controls.StatBst.Text = $player.Atk + $player.Def + $player.Spa + $player.Spd + $player.Spe
        Set-NatureStatColors -Nature $player.Nature
        # La lettura delle mosse e della tabella level-up non deve impedire la
        # visualizzazione dell'avversario se un record della ROM e' anomalo.
        try {
            $moves = if ($player.Moves) { $player.Moves -split ';' } else { @() }
            # @(): con una mossa sola PowerShell darebbe il testo della riga, non un elenco.
            $moves = @(Merge-DisplayMoves -Mon $player -Moves $moves -InBattle ($null -ne $enemy) -Side 'Player')
            1..4 | ForEach-Object { Set-MoveRow $_ $(if ($_ -le $moves.Count) { $moves[$_ - 1] } else { '' }) -DefenderTypes $enemyTypes -UserItem $player.Item -UserTypes $playerTypes -OwnerName $player.Name }
        } catch {
            1..4 | ForEach-Object { Set-MoveRow $_ '' }
        }
        try {
            Set-LevelUpSchedule -Levels $levelUpSchedule -CurrentLevel $player.Level -NoBridgeData:(-not $data.ContainsKey('learnlevels'))
        } catch {
            Set-LevelUpSchedule -Levels @()
        }
        if ($enemy) {
            $script:missingEnemySinceUtc = $null
            $enemyRatio = if ($enemy.MaxHp -gt 0) { [Math]::Max(0, [Math]::Min(100, ($enemy.Hp / $enemy.MaxHp) * 100)) } else { 0 }
            # Prima i dati fondamentali. Sprite, tipi e righe mosse sono
            # opzionali: un download mancante o una voce nuova nella ROM non
            # puo' piu' cancellare l'intero pannello avversario.
            $controls.EnemyName.Text = $enemy.Name.ToUpper()
            $controls.EnemyLevel.Text = "LV.$($enemy.Level)"
            $controls.EnemyHp.Text = (L 'PS' 'HP') + " $($enemy.Hp)/$($enemy.MaxHp)"
            $controls.EnemyHpBar.Value = $enemyRatio
            # «Nascondi informazioni del nemico»: al posto di numeri, natura e abilità c'è un «?»; di una statistica che cambia restano le frecce.
            $hidden = [bool]$controls.HideEnemy.IsChecked
            $enemyNature = if ($hidden) { '?' } elseif ($enemy.Nature -ge 0 -and $enemy.Nature -lt $natures.Count) { Get-TrackerNatureName $enemy.Nature $natures[$enemy.Nature] } else { '—' }
            $controls.EnemyDetails.Text = (L 'Natura' 'Nature') + ": $enemyNature"
            $controls.EnemyItem.Text = Get-HeldItemText $enemy.Item $data.enemyitem
            $controls.EnemyAbility.Text = (L 'Abilità' 'Ability') + ": $(if ($hidden) { '?' } else { Get-AbilityName $enemy.Ability })"
            $controls.EnemyAbilityDescription.Text = if ($hidden) { '' } else { Get-AbilityDescription $enemy.Ability }
            $controls.EnemyShiny.Visibility = if ($enemy.Shiny -eq 1) { 'Visible' } else { 'Collapsed' }
            $enemyStages = Parse-StatStages -Value $data.enemystages
            Set-BattleStats -Mon $enemy -Stages $enemyStages -Enemy -Hidden:$hidden
            Set-StatusIndicator -Value $data.enemystatus -Available ($data.ContainsKey('enemystatus')) -Enemy
            $controls.EnemyStatBst.Text = if ($hidden) { '?' } else { $enemy.Atk + $enemy.Def + $enemy.Spa + $enemy.Spd + $enemy.Spe }
            try { Set-PokemonTypes -ControlName 'EnemyTypes' -TypeValue $enemyTypes } catch { $controls.EnemyTypes.Children.Clear() }
            try { Set-PokemonSprite -PokemonName $enemy.Name -Shiny ($enemy.Shiny -eq 1) -ControlName 'EnemySprite' -Species $enemy.Species } catch {
                $controls.EnemySprite.Source = $null
                $controls.EnemySprite.Visibility = 'Collapsed'
            }
            try { Set-NatureStatColors -Nature $(if ($hidden) { -1 } else { $enemy.Nature }) -Enemy } catch { Set-NatureStatColors -Enemy }
            try {
                $enemyMoves = if ($enemy.Moves) { $enemy.Moves -split ';' } else { @() }
                $enemyMoves = @(Merge-DisplayMoves -Mon $enemy -Moves $enemyMoves -InBattle $true -Side 'Enemy')
                # Una mossa nascosta si vede da quando il nemico l'ha usata. Le righe con «?» sono sempre le altre, anche se ne conosce meno di quattro.
                $usedMoves = [string]$data.enemyused -split ','
                1..4 | ForEach-Object {
                    $move = if ($_ -le $enemyMoves.Count) { $enemyMoves[$_ - 1] } else { '' }
                    $unseen = $hidden -and -not ($move -and (Get-MoveId $move) -in $usedMoves)
                    Set-MoveRow $_ $(if ($unseen) { '' } else { $move }) 'EnemyMove' -UserItem $enemy.Item -UserTypes $enemyTypes -OwnerName $enemy.Name
                    if ($unseen) { $controls["EnemyMove$_"].Text = '?' }
                }
            } catch {
                1..4 | ForEach-Object { Set-MoveRow $_ '' 'EnemyMove' }
            }
        } else {
            # Anche durante il breve debounce del pannello, uno status della
            # lotta appena conclusa non deve restare visibile come corrente.
            Set-StatusIndicator -Value '' -Available $false -Enemy
            # Il bridge riscrive il file continuamente: per qualche istante
            # puo' essere letto senza il BattleMon avversario. Non azzerare il
            # pannello per un singolo frame incompleto durante una battaglia.
            $nowUtc = [DateTime]::UtcNow
            if ($null -eq $script:missingEnemySinceUtc) { $script:missingEnemySinceUtc = $nowUtc }
            # Se il bridge dice che la lotta è finita (fuga, cattura, ultimo avversario KO) via subito, senza attesa.
            if ($data.battleover -eq '1' -or (($nowUtc - $script:missingEnemySinceUtc).TotalMilliseconds -ge 1000) -or $null -eq $script:lastEnemyMoveSignature) {
                Clear-EnemyMon
            }
        }
        $controls.LiveState.Text = 'LIVE · RAM'
        $controls.LiveState.Foreground = '#7DEBDB'
        if ($data.bridge -eq 'mGBA') {
            $controls.BridgeHint.Visibility = 'Collapsed'
            $controls.OpponentParty.Visibility = 'Visible'
            # File troncato prima di enemyparty: restano le Poké Ball di prima.
            if ($data.ContainsKey('enemyparty')) { Set-OpponentParty ([string]$data.enemyparty) }
        } else {
            $controls.BridgeHint.Text = L 'Bridge di VBA-M attivo: dati letti in locale dalla RAM.' 'VBA-M bridge active. Data updated locally from RAM.'
        }
        $controls.LastUpdate.Text = (L "Ultimo frame dell'emulatore:" 'Latest emulator frame:') + " $($data.frame) · " + (L 'aggiornato alle' 'updated') + " $(Get-Date -Format 'HH:mm:ss')"
    } catch {
        $controls.LiveState.Text = L 'IN ATTESA' 'WAITING'
        $controls.LiveState.Foreground = '#FFCF4A'
        $controls.BridgeHint.Text = (L "Errore nel disegnare l'overlay:" 'Overlay rendering error:') + " $($_.Exception.Message)"
        $controls.BridgeHint.Visibility = 'Collapsed'
        $controls.OpponentParty.Visibility = 'Visible'
        $controls.LastUpdate.Text = (L "Errore nel disegnare l'overlay:" 'Overlay rendering error:') + " $($_.Exception.Message)"
    }
}


# Additional pages are modular: the active bridge and ROM are unchanged.
. (Join-Path $PSScriptRoot 'TrackerExtras.ps1')
. (Join-Path $PSScriptRoot 'CoverageFeature.ps1')
. (Join-Path $PSScriptRoot 'TrackerInventory.ps1')
. (Join-Path $PSScriptRoot 'TrackerCollections.ps1')
. (Join-Path $PSScriptRoot 'TrackerEggBag.ps1')
. (Join-Path $PSScriptRoot 'TrackerHistoryView.ps1')
$script:latestCoverageMoves = @()
$script:trackerExtras = New-TrackerExtrasPanel -OnMon { }
$controls.ExtrasNavigation.Content = $script:trackerExtras.Navigation
[System.Windows.Controls.Grid]::SetRow($script:trackerExtras.Content, 0)
[System.Windows.Controls.Grid]::SetRowSpan($script:trackerExtras.Content, 3)
[System.Windows.Controls.Panel]::SetZIndex($script:trackerExtras.Content, 50)
[void]$controls.MainContent.Children.Add($script:trackerExtras.Content)
$coverageResolver = {
    param($move, $defender)
    Get-MoveEffectiveness -MoveType $move.Type -DefenderTypes $defender -MoveKey $move.Key -Category $move.Category -UserItem $move.UserItem -UserTypes $move.UserTypes
}
$script:coveragePanel = New-CoveragePanel -TypeMatchups $typeMatchups -ResolveEffectiveness $coverageResolver -PokemonTypeByKey $pokemonTypeByKey
Register-TrackerExtrasProvider -State $script:trackerExtras -Key 'clipboard' -Provider {
    param($State)
    Update-CoveragePanel -Panel $script:coveragePanel -Moves @($script:latestCoverageMoves)
    return $script:coveragePanel.Element
}
$manualInventoryPath = Join-Path $appRoot 'manual-healing-inventory.json'
Register-TrackerExtrasProvider -State $script:trackerExtras -Key 'heals' -Provider ({
    param($State)
    New-TrackerManualInventoryPanel -DataPath $manualInventoryPath
}.GetNewClosure())
Register-TrackerCollections -State $script:trackerExtras -DataDirectory $PSScriptRoot -StorePath (Join-Path $appRoot 'tracker-collections.json')
$eggBagPath = Join-Path $appRoot 'egg-bag.txt'
$eggRequestPath = Join-Path $appRoot 'egg-request.txt'
$eggState = @{ Key = ''; Menu = ''; MenuKind = ''; Note = '' }
Register-TrackerExtrasProvider -State $script:trackerExtras -Key 'eggBag' -Provider ({
    param($State)
    New-TrackerEggBagView -BagPath $eggBagPath -RequestPath $eggRequestPath -Menu $eggState.Menu -MenuKind $eggState.MenuKind -Note $eggState.Note
}.GetNewClosure())
$historyPath = Join-Path $appRoot 'run-history.jsonl'
Register-TrackerExtrasProvider -State $script:trackerExtras -Key 'history' -Provider ({
    param($State)
    New-TrackerHistoryView -Path $historyPath -ShinyRateText (L '1 su 8192 per un controllo uniforme; tasso per incontro da verificare' '1 in 8192 per uniform check; per-encounter rate not verified') 
}.GetNewClosure())
$autoStartOverPath = Join-Path $appRoot 'auto-start-over.txt'
$runEndState = @{ RunOver = $false; CanRetry = $false; AutoStartOver = (Read-TrackerSwitch $autoStartOverPath); AutoResetSent = $false; AutoError = $false }
$runLogPath = Join-Path $appRoot 'run-log.jsonl'
$retryRequestPath = Join-Path $appRoot 'retry-request.txt'
# Auto-save della run: lo fa il bridge, che rilegge questa scelta prima di ogni salvataggio.
$autoSavePath = Join-Path $appRoot 'auto-save.txt'
$autoSave = $window.FindName('AutoSave')
$autoSave.IsChecked = Read-TrackerSwitch $autoSavePath
$autoSave.Add_Click({
    try { Save-TrackerSwitch $autoSavePath $autoSave.IsChecked } catch { $autoSave.IsChecked = -not $autoSave.IsChecked }
})
# Nascondi informazioni del nemico: spenta finché non la si accende. Con mGBA in pausa si ridisegna l'avversario già a schermo.
$hideEnemyPath = Join-Path $appRoot 'hide-enemy-info.txt'
$controls.HideEnemy.IsChecked = [IO.File]::Exists($hideEnemyPath) -and (Read-TrackerSwitch $hideEnemyPath)
$controls.HideEnemy.Add_Click({
    try { Save-TrackerSwitch $hideEnemyPath $controls.HideEnemy.IsChecked } catch { $controls.HideEnemy.IsChecked = -not $controls.HideEnemy.IsChecked }
    if ($null -ne $script:lastEnemyMoveSignature) { Update-Overlay -Paused }
})
$savedAttemptsPath = Join-Path $appRoot 'tentativi-salvati'
Register-TrackerExtrasProvider -State $script:trackerExtras -Key 'runEnd' -Provider ({
    param($State)
    New-TrackerRunEndView -State $State -HistoryPath $historyPath -LogPath $runLogPath -SaveDirectory $savedAttemptsPath -ResetRequestPath $resetRequestPath -RetryRequestPath $retryRequestPath -RunOver $runEndState.RunOver -CanRetry $runEndState.CanRetry -RunEndState $runEndState -AutoStartOverPath $autoStartOverPath
}.GetNewClosure())

function Sync-TrackerExtrasCoverage {
    param($Player, [string]$PlayerTypes)
    try {
        $script:latestCoverageMoves = if ($null -eq $Player) { @() } else {
            @(ConvertTo-CoverageMoves -SnapshotMoves $Player.Moves -UserItem $Player.Item -UserTypes $PlayerTypes)
        }
        if ($script:trackerExtras.ActiveView -eq 'clipboard') {
            Update-CoveragePanel -Panel $script:coveragePanel -Moves @($script:latestCoverageMoves)
        }
    } catch {
        $script:latestCoverageMoves = @()
        if ($script:trackerExtras.ActiveView -eq 'clipboard') { Update-CoveragePanel -Panel $script:coveragePanel -Moves @() }
    }
}

Register-MoveSelectionHandlers
$controls.NewRun.Add_Click({
    try {
        "requested=$([DateTime]::UtcNow.ToString('o'))" | Set-Content -LiteralPath $resetRequestPath -Encoding ASCII
        $controls.LiveState.Text = L 'NUOVA RUN…' 'NEW RUN…'
        $controls.LiveState.Foreground = '#FFCF4A'
        $controls.BridgeHint.Text = L 'Reset chiesto: in attesa della conferma del bridge di mGBA.' 'Reset requested: waiting for confirmation from the mGBA bridge.'
    } catch {
        $controls.LiveState.Text = L 'ERRORE DEL RESET' 'RESET ERROR'
        $controls.LiveState.Foreground = '#FF9D69'
        $controls.BridgeHint.Text = L 'Impossibile inviare al bridge la richiesta di reset.' 'Unable to send the reset request to the bridge.'
        $controls.LastUpdate.Text = $controls.BridgeHint.Text
    }
})
$timer = New-Object Windows.Threading.DispatcherTimer
$timer.Interval = [TimeSpan]::FromMilliseconds(250)
$timer.Add_Tick({ Update-Overlay })
$timer.Start()
$window.Add_Closed({ $timer.Stop() })
Show-TrackerVersion $window.FindName('Version')
Update-Overlay
$single = $window.FindName('SingleWindow')
if (-not $canJoin) { $single.Visibility = 'Collapsed' }
function Open-TrackerAgain { Start-Process -FilePath powershell.exe -ArgumentList @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', ('"' + $PSCommandPath + '"')) -WindowStyle Hidden }
# Come per la lingua, il tracker si riapre: in una finestra sua o dentro quella di mGBA.
$single.Add_Click({
    try { Save-TrackerSwitch $singlePath $single.IsChecked } catch { $single.IsChecked = -not $single.IsChecked; return }
    [MgbaDockNative]::Shrink()
    Open-TrackerAgain
    $window.Close()
})
# Se mGBA gira come amministratore Windows non lo permette, e il tracker resta in una finestra sua.
if ($joined) { $joined = Join-MgbaWindow -Window $window -Mgba $mgbaWindow }
$single.IsChecked = $joined
if ($joined) {
    $window.FindName('DockToMgba').Visibility = 'Collapsed'
    $mgba = Get-Process -Id ([MgbaDockNative]::ProcessOf($mgbaWindow)); $mgbaConfig = Get-MgbaConfig $mgba.Path
} else { Start-MgbaDock -Window $window -Toggle $window.FindName('DockToMgba') -Mgba $mgbaWindow }
$window.ShowDialog() | Out-Null
# Chiuso insieme a mGBA: quando ha finito di salvare, nella sua configurazione torna la misura del solo gioco.
if ($joined -and $window.Dispatcher.HasShutdownStarted -and $mgba.WaitForExit(5000)) {
    try { Restore-MgbaSize $mgbaConfig } catch { }
    if ([MgbaDockNative]::Find() -ne [IntPtr]::Zero) { Open-TrackerAgain }   # un altro mGBA è rimasto aperto: il tracker passa a quello
}
