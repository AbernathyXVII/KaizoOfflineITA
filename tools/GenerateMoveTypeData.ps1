param(
    [Parameter(Mandatory = $true)]
    [string]$Destination
)

$source = 'https://raw.githubusercontent.com/PokeAPI/pokeapi/master/data/v2/csv/moves.csv'
$typeNames = @{
    '1' = 'Normal'; '2' = 'Fighting'; '3' = 'Flying'; '4' = 'Poison'; '5' = 'Ground'; '6' = 'Rock'
    '7' = 'Bug'; '8' = 'Ghost'; '9' = 'Steel'; '10' = 'Fire'; '11' = 'Water'; '12' = 'Grass'
    '13' = 'Electric'; '14' = 'Psychic'; '15' = 'Ice'; '16' = 'Dragon'; '17' = 'Dark'; '18' = 'Fairy'
}

function ConvertTo-MoveKey([string]$Name) {
    return (($Name -replace '[^A-Za-z0-9]', '').ToUpperInvariant())
}

$moves = Invoke-RestMethod -Uri $source -ErrorAction Stop | ConvertFrom-Csv
$lines = [System.Collections.Generic.List[string]]::new()
$lines.Add('# Generated from PokeAPI move.csv; do not edit by hand.')
$lines.Add('$moveTypeByKey = @{')
foreach ($move in $moves) {
    $type = $typeNames[[string]$move.type_id]
    if ($type) {
        $key = ConvertTo-MoveKey $move.identifier
        $lines.Add("    '$key' = '$type'")
    }
}
$lines.Add('}')

$directory = Split-Path -Parent $Destination
if (-not [string]::IsNullOrWhiteSpace($directory)) {
    New-Item -ItemType Directory -Path $directory -Force | Out-Null
}
[System.IO.File]::WriteAllLines($Destination, $lines, [System.Text.UTF8Encoding]::new($false))
