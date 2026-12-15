param(
    [string]$OutputPath = (Join-Path $PSScriptRoot '..\PokemonSpriteData.ps1')
)

$pokemonSource = 'https://raw.githubusercontent.com/PokeAPI/pokeapi/master/data/v2/csv/pokemon.csv'
$speciesSource = 'https://raw.githubusercontent.com/PokeAPI/pokeapi/master/data/v2/csv/pokemon_species.csv'
$rows = (Invoke-WebRequest -UseBasicParsing -Uri $pokemonSource -TimeoutSec 30).Content | ConvertFrom-Csv
$speciesRows = (Invoke-WebRequest -UseBasicParsing -Uri $speciesSource -TimeoutSec 30).Content | ConvertFrom-Csv
$spriteIdByKey = @{}
foreach ($row in $rows | Sort-Object { [int]$_.id }) {
    $key = (($row.identifier -replace '[^A-Za-z0-9]', '')).ToUpperInvariant()
    if (-not [string]::IsNullOrWhiteSpace($key) -and -not $spriteIdByKey.ContainsKey($key)) {
        $spriteIdByKey[$key] = [int]$row.id
    }
}
# Alcune specie hanno in PokeAPI solo forme con suffisso (per esempio
# basculegion-male). Il bridge usa il nome di specie, quindi lo associamo
# alla prima forma disponibile, in genere quella standard mostrata da HOME.
$firstPokemonBySpecies = @{}
foreach ($row in $rows | Sort-Object { [int]$_.id }) {
    if (-not $firstPokemonBySpecies.ContainsKey($row.species_id)) {
        $firstPokemonBySpecies[$row.species_id] = [int]$row.id
    }
}
foreach ($species in $speciesRows) {
    $key = (($species.identifier -replace '[^A-Za-z0-9]', '')).ToUpperInvariant()
    if (-not [string]::IsNullOrWhiteSpace($key) -and $firstPokemonBySpecies.ContainsKey($species.id) -and -not $spriteIdByKey.ContainsKey($key)) {
        $spriteIdByKey[$key] = $firstPokemonBySpecies[$species.id]
    }
}
$lines = [System.Collections.Generic.List[string]]::new()
$lines.Add('# Tabella locale nome Pokémon -> ID sprite HOME PokeAPI.')
$lines.Add('$pokemonSpriteIdByKey = @{')
foreach ($key in $spriteIdByKey.Keys | Sort-Object) {
    $lines.Add("    '$key' = $($spriteIdByKey[$key])")
}
$lines.Add('}')
$lines | Set-Content -LiteralPath $OutputPath -Encoding UTF8
