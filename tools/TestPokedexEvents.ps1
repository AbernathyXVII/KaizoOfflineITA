$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationFramework,PresentationCore,WindowsBase
$root = Split-Path -Parent $PSScriptRoot
. (Join-Path $root 'TrackerExtras.ps1')
. (Join-Path $root 'TrackerLanguage.ps1'); $global:TrackerLanguage = 'it'
. (Join-Path $root 'TrackerCollections.ps1')
$dir = Join-Path ([IO.Path]::GetTempPath()) ('pokedex-event-test-' + [guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($dir)
$window = $null
try {
    $collection = Join-Path $dir 'tracker-collections.json'
    $events = Join-Path $dir 'pokedex-events.jsonl'
    $store = Read-TrackerCollectionStore $collection
    Set-TrackerPokedexMark $store $collection 25 $true
    $null = Set-TrackerCollectionEgg $store $collection '' 'Uovo' 'Normale' 'test'
    $lines = @(
        '{"version":1,"kind":"seen","speciesId":6,"shiny":false}',
        '{"version":1,"kind":"seen","speciesId":6,"shiny":true}',
        '{"version":1,"kind":"caught","speciesId":6,"shiny":true}',
        '{"version":1,"kind":"caught","speciesId":6,"shiny":true}',
        '{"version":1,"kind":"seen","speciesId":1435,"shiny":true}',
        '{"version":"invalid","kind":"seen","speciesId":9,"shiny":true}',
        '{"version":1,"kind":"seen","speciesId":"invalid","shiny":true}',
        '{"version":1,"kind":"caught","speciesId":25,"shiny":false}'
    )
    [IO.File]::WriteAllText($events, (($lines -join "`n") + "`n" + '{"version":1,"kind":"seen","speciesId":10,"shiny":true}'), [Text.UTF8Encoding]::new($false))
    $records = Read-TrackerPokedexEvents $events
    if ($records.Count -ne 2 -or -not $records['6'].ShinyCaught -or -not $records['25'].Caught -or $records.ContainsKey('10')) { throw 'Incorrect event merge or partial line accepted' }
    [IO.File]::AppendAllText($events, "`n")
    $records = Read-TrackerPokedexEvents $events
    if (-not $records['10'].ShinySeen -or $records['10'].Caught) { throw 'Completed partial event not recorded as seen' }
    $again = Read-TrackerCollectionStore $collection
    if (-not $again.Pokedex.ContainsKey('25') -or @($again.Eggs).Count -ne 1) { throw 'Existing collections changed' }
    $species = @([pscustomobject]@{id=6;name='CHARIZARD'},[pscustomobject]@{id=25;name='PIKACHU'})
    $view = New-TrackerPokedexView -Store $again -Path $collection -Species $species -EventsPath $events
    $items = @($view.Children[1].ItemsSource)
    if ($items[0].Label -notlike '*shiny catturato*' -or $items[1].Label -notlike '*manuale*' -or $items[1].Label -notlike '*catturato*') { throw 'Pokédex status labels incorrect' }
    if ($view.Children[0].Children[4].Text -notlike '*Visti: 3*') { throw 'Seen count incorrect' }
    # La vista aperta aggiorna le nuove voci senza cancellare la ricerca.
    $window=[Windows.Window]::new(); $window.Left=-16000; $window.Top=-16000; $window.ShowActivated=$false; $window.ShowInTaskbar=$false
    $window.Content=$view; $window.Show(); $window.UpdateLayout()
    $search=$view.Children[0].Children[2]; $search.Text='PIKACHU'
    [IO.File]::AppendAllText($events, '{"version":1,"kind":"seen","speciesId":25,"shiny":true}' + "`n")
    [IO.File]::SetLastWriteTimeUtc($events, [DateTime]::UtcNow.AddSeconds(1))
    $frame=[Windows.Threading.DispatcherFrame]::new()
    $wait=[Windows.Threading.DispatcherTimer]::new(); $wait.Interval=[TimeSpan]::FromMilliseconds(2500)
    $wait.Add_Tick({ $wait.Stop(); $frame.Continue=$false }.GetNewClosure()); $wait.Start()
    [Windows.Threading.Dispatcher]::PushFrame($frame)
    $items=@($view.Children[1].ItemsSource)
    if ($search.Text -ne 'PIKACHU' -or $items.Count -ne 1 -or $items[0].Label -notlike '*shiny visto*' -or $items[0].Label -notlike '*manuale*') { throw 'Open Pokédex did not refresh while preserving the search and manual mark' }
    $locked=[IO.File]::Open($events,[IO.FileMode]::Open,[IO.FileAccess]::ReadWrite,[IO.FileShare]::None)
    try {
        $search.Text='CHARIZARD'
        $items=@($view.Children[1].ItemsSource)
        if ($items.Count -ne 1 -or $items[0].Label -notlike '*visto*' -or -not $view.Children[0].Children[5].Text) { throw 'A temporary read error lost previous Pokédex data' }
    } finally { $locked.Dispose() }
    $search.Text='PIKACHU'
    if ($view.Children[0].Children[5].Text) { throw 'Pokédex read error did not clear after recovery' }
    'Pokédex event persistence, partial lines and manual marks OK'
} finally {
    if ($window) { $window.Close() }
    $resolved=[IO.Path]::GetFullPath($dir).TrimEnd([IO.Path]::DirectorySeparatorChar)
    $parent=[IO.Path]::GetFullPath([IO.Path]::GetTempPath()).TrimEnd([IO.Path]::DirectorySeparatorChar)
    if ([IO.Path]::GetDirectoryName($resolved) -cne $parent -or [IO.Path]::GetFileName($resolved) -cnotmatch '^pokedex-event-test-[0-9a-f]{32}$') { throw 'Unexpected test directory.' }
    if ([IO.Directory]::Exists($resolved)) { [IO.Directory]::Delete($resolved,$true) }
}
