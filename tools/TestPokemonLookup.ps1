$ErrorActionPreference = 'Stop'
$overlayPath = Join-Path $PSScriptRoot '..\LiveOverlay.ps1'
$tokens = $null; $errors = $null
$ast = [System.Management.Automation.Language.Parser]::ParseFile($overlayPath, [ref]$tokens, [ref]$errors)
if ($errors.Count) { throw $errors[0] }
$function = $ast.Find({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Get-PokemonLookupValue' }, $true)
if ($null -eq $function) { throw 'Lookup function not found' }
Invoke-Expression $function.Extent.Text
. (Join-Path $PSScriptRoot '..\PokemonTypeData.ps1')
. (Join-Path $PSScriptRoot '..\PokemonSpriteData.ps1')
function Assert-Equal($actual, $expected, $case) {
    if ($actual -cne $expected) { throw "$case : expected '$expected', got '$actual'" }
}
$typeCache = @{}; $spriteCache = @{}
foreach ($role in @('player', 'opponent')) {
    Assert-Equal (Get-PokemonLookupValue 'BARRASKEWD' $pokemonTypeByKey $typeCache) 'Water' "$role truncated type"
    Assert-Equal (Get-PokemonLookupValue 'BARRASKEWD' $pokemonSpriteIdByKey $spriteCache) '847' "$role truncated sprite"
    Assert-Equal (Get-PokemonLookupValue 'STAKATAKA' $pokemonTypeByKey $typeCache) 'Rock|Steel' "$role exact type"
    Assert-Equal (Get-PokemonLookupValue 'STAKATAKA' $pokemonSpriteIdByKey $spriteCache) '805' "$role exact sprite"
}
Assert-Equal (Get-PokemonLookupValue 'CORVIKNIGH' $pokemonSpriteIdByKey $spriteCache) '' 'ambiguous form sprite'
Assert-Equal (Get-PokemonLookupValue 'CORVIKNIGH' $pokemonTypeByKey $typeCache) 'Flying|Steel' 'matching form types'
Assert-Equal (Get-PokemonLookupValue 'BARRASKEW' $pokemonSpriteIdByKey $spriteCache) '' 'short nickname'
Assert-Equal (Get-PokemonLookupValue 'SOMETHINGX' @{ SOMETHINGX = 5; SOMETHINGXX = 6 } @{}) '5' 'exact key first'
Write-Output 'Pokemon lookup: truncation, both sides, forms and exact names OK'
