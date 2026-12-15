param(
    [Parameter(Mandatory = $true)]
    [string]$Destination
)

$source = 'https://raw.githubusercontent.com/PokeAPI/pokeapi/master/data/v2/csv/moves.csv'
$categoryNames = @{ '1' = 'Stato'; '2' = 'Fisica'; '3' = 'Speciale' }

function ConvertTo-MoveKey([string]$Name) {
    return (($Name -replace '[^A-Za-z0-9]', '').ToUpperInvariant())
}

$moves = Invoke-RestMethod -Uri $source -ErrorAction Stop | ConvertFrom-Csv
$lines = [System.Collections.Generic.List[string]]::new()
$lines.Add('# Tabella locale generata dai dati delle mosse di PokeAPI.')
$lines.Add('# Formato: chiave normalizzata = categoria di danno.')
$lines.Add('$moveCategoryByKey = @{')
foreach ($move in $moves) {
    $category = $categoryNames[[string]$move.damage_class_id]
    if ($category) {
        $key = ConvertTo-MoveKey $move.identifier
        $lines.Add("    '$key' = '$category'")
    }
}
$lines.Add('}')

$directory = Split-Path -Parent $Destination
if (-not [string]::IsNullOrWhiteSpace($directory)) {
    New-Item -ItemType Directory -Path $directory -Force | Out-Null
}
[System.IO.File]::WriteAllLines($Destination, $lines, [System.Text.UTF8Encoding]::new($false))
