# Copia dei dati e ripristino: solo i file dell'utente, anche mentre si gioca; niente si perde e uno ZIP di altri non tocca il resto.
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\TrackerLanguage.ps1'); $global:TrackerLanguage = 'it'
. (Join-Path $PSScriptRoot '..\KaizoBackup.ps1')
$temp = Join-Path ([IO.Path]::GetTempPath()) ("kaizo-backup-" + [Guid]::NewGuid())
$data = Join-Path $temp "Niccolò d'Angelo [prova]\KaizoIronmonRunDesk"
[void][IO.Directory]::CreateDirectory("$data\tentativi-salvati"); [void][IO.Directory]::CreateDirectory("$data\home-sprites")
function Set-Data([string]$Name, [string]$Text) { [IO.File]::WriteAllText("$data\$Name", $Text) }
function Get-Data([string]$Name) { if ([IO.File]::Exists("$data\$Name")) { [IO.File]::ReadAllText("$data\$Name") } }
function Get-Names([string]$Path) { $zip = [IO.Compression.ZipFile]::OpenRead($Path); try { @($zip.Entries.FullName | Sort-Object) } finally { $zip.Dispose() } }
function Assert-Fails([scriptblock]$Block, [string]$Why) { try { & $Block | Out-Null } catch { return $_.Exception.Message }; throw "No error: $Why" }
try {
    $mine = 'egg-bag.txt', 'pokedex-events.jsonl', 'run-history.jsonl', 'run-log.jsonl', 'runs.json', 'tracker-collections.json', 'manual-healing-inventory.json', 'language.txt', 'background.txt',
        'auto-start-over.txt', 'auto-save.txt', 'hide-enemy-info.txt', 'poly-tutorial-preference.txt', 'KaizoOfflineITA-2026-12-15.sav', 'KaizoOfflineITA-2026-12-15.ss1', 'KaizoOfflineITA-2026-12-15-autosave.ss0', 'tentativi-salvati\tentativo-3-20261222-190000.txt'
    $others = 'KaizoOfflineITA-2026-12-15.gba', 'KaizoOfflineITA-2026-12-15-autosave.ss0.tmp', 'KaizoOfflineITA-map.lua', 'settings.json', 'vbam-live.txt', 'reset-request.txt', 'enemy-hp-probe.bin', 'home-sprites\1.png'
    foreach ($name in $mine + $others) { Set-Data $name "prima: $name" }
    $saved = [datetime]'2026-12-19T15:56:08'
    [IO.File]::SetLastWriteTime("$data\KaizoOfflineITA-2026-12-15-autosave.ss0", $saved)

    # La copia sopra una vecchia con lo stesso nome, mentre il bridge tiene aperto un file in scrittura.
    $copy = Join-Path $temp 'copia.zip'; [IO.File]::WriteAllText($copy, 'vecchia')
    $open = [IO.File]::Open("$data\run-log.jsonl", 'Open', 'ReadWrite', 'ReadWrite')
    try { Export-KaizoData $data $copy } finally { $open.Dispose() }
    $expected = @($mine -replace '\\', '/' | Sort-Object) -join ' '
    if ((Get-Names $copy) -join ' ' -cne $expected) { throw "Wrong files in the copy: $(Get-Names $copy)" }

    # Una copia che non riesce lascia intatta quella di prima e nessun file a metà.
    $before = [IO.File]::ReadAllBytes($copy)
    $lock = [IO.File]::Open("$data\runs.json", 'Open', 'Read', 'None')
    try { [void](Assert-Fails { Export-KaizoData $data $copy } 'unreadable file') } finally { $lock.Dispose() }
    if ([Convert]::ToBase64String([IO.File]::ReadAllBytes($copy)) -cne [Convert]::ToBase64String($before) -or [IO.File]::Exists("$copy.tmp")) { throw 'A failed copy damaged the old one' }

    # Ripristino: tornano i dati della copia, il resto non si tocca e quelli di prima restano in un altro ZIP.
    foreach ($name in $mine + $others) { Set-Data $name "dopo: $name" }
    Set-Data 'KaizoOfflineITA-2026-12-15.ss2' 'dopo: nuovo'
    [IO.File]::Delete("$data\egg-bag.txt"); [IO.Directory]::Delete("$data\tentativi-salvati", $true)
    $previous = Import-KaizoData $data $copy
    foreach ($name in $mine) { if ((Get-Data $name) -cne "prima: $name") { throw "Not restored: $name = $(Get-Data $name)" } }
    foreach ($name in $others) { if ((Get-Data $name) -cne "dopo: $name") { throw "Changed by the restore: $name = $(Get-Data $name)" } }
    if ((Get-Data 'KaizoOfflineITA-2026-12-15.ss2') -cne 'dopo: nuovo') { throw 'The restore lost a state that was not in the copy' }
    # Il launcher mostra questa data quando chiede se riprendere la run.
    if ([IO.File]::GetLastWriteTime("$data\KaizoOfflineITA-2026-12-15-autosave.ss0") -ne $saved) { throw 'The date of the saved run was lost' }
    Start-Sleep -Milliseconds 1100   # la copia dei dati di prima ha i secondi nel nome
    [void](Import-KaizoData $data $previous)
    if ((Get-Data 'runs.json') -cne 'dopo: runs.json') { throw 'The previous data cannot be put back' }

    # Uno ZIP preparato da altri: fuori dalla cartella, sopra la mappa del bridge o le impostazioni non arriva niente.
    $evil = Join-Path $temp 'altri.zip'; $zip = [IO.Compression.ZipFile]::Open($evil, 'Create')
    foreach ($name in '../fuori.sav', '..\fuori2.sav', 'tentativi-salvati/../../fuori3.txt', 'C:/fuori4.sav', 'KaizoOfflineITA-map.lua', 'settings.json', 'KaizoOfflineITA-2026-12-15.gba', 'background.txt') {
        $writer = [IO.StreamWriter]::new($zip.CreateEntry($name).Open()); $writer.Write('altri'); $writer.Dispose()
    }
    $zip.Dispose()
    Start-Sleep -Milliseconds 1100
    [void](Import-KaizoData $data $evil)
    if ((Get-Data 'background.txt') -cne 'altri') { throw 'A good entry was skipped' }
    foreach ($name in $others) { if ((Get-Data $name) -cne "dopo: $name") { throw "Changed by a foreign ZIP: $name" } }
    if (Get-ChildItem -LiteralPath $temp -Recurse -File -Filter 'fuori*') { throw 'A foreign ZIP wrote outside the folder' }

    # Uno ZIP qualsiasi o rovinato: un errore, e i dati restano com'erano.
    $empty = Join-Path $temp 'foto.zip'; $zip = [IO.Compression.ZipFile]::Open($empty, 'Create'); [void]$zip.CreateEntry('foto.jpg'); $zip.Dispose()
    $message = Assert-Fails { Import-KaizoData $data $empty } 'a ZIP without data'
    if ($message -cne 'non è una copia dei dati di KaizoOfflineITA.') { throw "Unclear message: $message" }
    [IO.File]::WriteAllText($empty, 'non uno ZIP'); [void](Assert-Fails { Import-KaizoData $data $empty } 'a damaged ZIP')
    if ((Get-Data 'runs.json') -cne 'dopo: runs.json') { throw 'A wrong ZIP changed the data' }
    'Data copy: user files only, open files, failed copy, restore, undo, foreign and damaged ZIPs OK'
} finally { Remove-Item -LiteralPath $temp -Recurse -Force -ErrorAction SilentlyContinue }
