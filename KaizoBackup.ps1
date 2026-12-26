# Copia dei dati dell'utente in uno ZIP e ripristino, dai pulsanti del launcher.
Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem

# Le copie prendono e rimettono solo questi file della cartella dati. Restano fuori le ROM, le immagini, i percorsi di questo PC
# (settings.json) e tutto il resto: uno ZIP di altri non deve poter toccare, per esempio, KaizoOfflineITA-map.lua, che il bridge esegue.
$KaizoDataPattern = '^(egg-bag\.txt|(pokedex-events|run-history|run-log)\.jsonl|(runs|tracker-collections|manual-healing-inventory)\.json|(language|background|auto-start-over|auto-save|hide-enemy-info|single-window|poly-tutorial-preference)\.txt|[^\\/:]+\.(sav|ss\d)|tentativi-salvati/[^\\/:]+\.txt)$'

function Export-KaizoData([string]$Folder, [string]$Path) {
    # Prima in un file a parte: se la copia non riesce, quella di prima con lo stesso nome resta.
    $temporary = "$Path.tmp"
    try {
        $zip = [IO.Compression.ZipFile]::Open($temporary, 'Create')
        try {
            foreach ($sub in '', 'tentativi-salvati/') {
                foreach ($file in Get-ChildItem -LiteralPath (Join-Path $Folder $sub) -File -ErrorAction SilentlyContinue) {
                    if (($sub + $file.Name) -notmatch $KaizoDataPattern) { continue }
                    # Si può copiare anche mentre si gioca: il bridge e il tracker possono avere il file aperto.
                    $source = [IO.File]::Open($file.FullName, 'Open', 'Read', 'ReadWrite, Delete')
                    try {
                        $entry = $zip.CreateEntry($sub + $file.Name); $entry.LastWriteTime = $file.LastWriteTime
                        $target = $entry.Open()
                        try { $source.CopyTo($target) } finally { $target.Dispose() }
                    } finally { $source.Dispose() }
                }
            }
        } finally { $zip.Dispose() }
        Move-Item -LiteralPath $temporary -Destination $Path -Force
    } finally { Remove-Item -LiteralPath $temporary -Force -ErrorAction SilentlyContinue }
}

# Risponde con lo ZIP in cui ha messo i dati di prima.
function Import-KaizoData([string]$Folder, [string]$Path) {
    $zip = [IO.Compression.ZipFile]::OpenRead($Path)
    try {
        $entries = @($zip.Entries | Where-Object { $_.FullName -match $KaizoDataPattern })
        if (-not $entries) { throw (L 'non è una copia dei dati di KaizoOfflineITA.' 'it is not a copy of KaizoOfflineITA data.') }
        $previous = Join-Path $Folder "dati-prima-del-ripristino-$(Get-Date -Format 'yyyyMMdd-HHmmss').zip"
        Export-KaizoData $Folder $previous
        New-Item -ItemType Directory -Force -Path (Join-Path $Folder 'tentativi-salvati') | Out-Null
        foreach ($entry in $entries) { [IO.Compression.ZipFileExtensions]::ExtractToFile($entry, (Join-Path $Folder $entry.FullName), $true) }
        return $previous
    } finally { $zip.Dispose() }
}
