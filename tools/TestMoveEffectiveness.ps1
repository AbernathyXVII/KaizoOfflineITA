$ErrorActionPreference = 'Stop'
$overlay = Join-Path $PSScriptRoot '..\LiveOverlay.ps1'
$tokens = $null; $errors = $null
$ast = [System.Management.Automation.Language.Parser]::ParseFile($overlay, [ref]$tokens, [ref]$errors)
if ($errors.Count) { throw $errors[0] }
$chart = $ast.Find({ param($node) $node -is [System.Management.Automation.Language.AssignmentStatementAst] -and $node.Left.Extent.Text -eq '$typeMatchups' }, $true)
$fn = $ast.FindAll({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -in 'Get-MoveActualType','Test-MoveStab','Get-MoveEffectiveness' }, $true)
if ($null -eq $chart -or @($fn).Count -ne 3) { throw 'Type chart or effectiveness calculation missing' }
Invoke-Expression $chart.Extent.Text
$fn | ForEach-Object { Invoke-Expression $_.Extent.Text }
$cases = @(
    @('Fire','Grass|Bug','FLAMETHROWER','Special','(x4)'),
    @('Electric','Water|Flying','THUNDERBOLT','Special','(x4)'),
    @('Ice','Dragon|Flying','ICEBEAM','Special','(x4)'),
    @('Water','Fire|Flying','SURF','Special','(x2)'),
    @('Fire','Grass|Water','FLAMETHROWER','Special','(x1)'),
    @('Fire','Water','FLAMETHROWER','Special','(x0.5)'),
    @('Fire','Water|Dragon','FLAMETHROWER','Special','(x0.25)'),
    @('Normal','Ghost','TACKLE','Physical','(x0)'),
    @('Electric','Water|Ground','THUNDERBOLT','Special','(x0)'),
    @('Dragon','Fairy|Dragon','DRAGONCLAW','Physical','(x0)'),
    @('Ice','Water|Dragon','FREEZEDRY','Special','(x4)'),
    @('Fighting','Grass|Fighting','FLYINGPRESS','Physical','(x4)'),
    @('Ground','Flying|Fire','THOUSANDARROWS','Physical','(x2)'),
    @('Ground','Flying|Fire','EARTHQUAKE','Physical','(x0)'),
    @('Normal','Ghost','GROWL','Status',''),
    @('Normal','Water','WEATHERBALL','Special',''),
    @('Fire','','FLAMETHROWER','Special',''),
    @('','Water','UNKNOWN','Special',''),
    @('Fire','Unknown','FLAMETHROWER','Special',''),
    @('Fire','Grass|Water|Rock','FLAMETHROWER','Special','')
)
foreach ($case in $cases) {
    $actual = Get-MoveEffectiveness -MoveType $case[0] -DefenderTypes $case[1] -MoveKey $case[2] -Category $case[3]
    if ($actual -cne $case[4]) { throw "$($case[2]) vs $($case[1]): expected '$($case[4])', got '$actual'" }
}
if ((Get-MoveEffectiveness -MoveType 'Normal' -DefenderTypes 'Fire|Ghost' -MoveKey 'MULTIATTACK' -Category 'Physical' -UserItem 0) -cne '(x0)') { throw 'Unheld Multi-Attack against Ghost must be immune' }
foreach ($move in @('MULTIATTACK','JUDGMENT','TECHNOBLAST')) {
    if ((Get-MoveEffectiveness -MoveType 'Normal' -DefenderTypes 'Rock' -MoveKey $move -Category 'Special' -UserItem 0) -cne '(x0.5)') { throw "$move without held item" }
    if ((Get-MoveEffectiveness -MoveType 'Normal' -DefenderTypes 'Rock' -MoveKey $move -Category 'Special' -UserItem 1) -cne '') { throw "$move with unknown held item should not be guessed" }
    if ((Get-MoveEffectiveness -MoveType 'Normal' -DefenderTypes 'Rock' -MoveKey $move -Category 'Special') -cne '') { throw "$move with unknown item should not be guessed" }
}
if ((Get-MoveEffectiveness -MoveType 'Normal' -DefenderTypes 'Water|Ground' -MoveKey 'REVELATIONDANCE' -Category 'Special' -UserTypes 'Grass') -cne '(x4)') { throw 'Revelation Dance must use the live primary type' }
if ((Get-MoveEffectiveness -MoveType 'Normal' -DefenderTypes 'Ghost' -MoveKey 'REVELATIONDANCE' -Category 'Special') -cne '') { throw 'Revelation Dance must not guess an unknown type' }
if ((Get-MoveEffectiveness -MoveType 'Normal' -DefenderTypes 'Rock' -MoveKey 'RAGINGBULL' -Category 'Physical' -UserItem 0) -cne '') { throw 'Raging Bull user species is not verified' }
# STAB: tipo della mossa, mossa, classe, tipi di chi la usa, strumento, atteso.
$stabCases = @(
    @('Steel','METEORMASH','Physical','Steel|Psychic',0,$true),
    @('Psychic','PSYCHIC','Special','Steel|Psychic',0,$true),
    @('Ground','EARTHQUAKE','Physical','Steel|Psychic',0,$false),
    @('Steel','IRONDEFENSE','Status','Steel|Psychic',0,$false),
    @('Dragon','DRAGONCLAW','Physical','Grass',0,$false),
    @('Dragon','DRAGONCLAW','Physical','Grass|Dragon',0,$true),
    @('Dragon','DRAGONRAGE','Special','Grass|Dragon',0,$false),
    @('Ghost','NIGHTSHADE','Special','Ghost',0,$false),
    @('Normal','GUILLOTINE','Physical','Normal',0,$false),
    @('Normal','JUDGMENT','Special','Normal',0,$true),
    @('Normal','JUDGMENT','Special','Normal',5,$false),
    @('Normal','REVELATIONDANCE','Special','Fire|Flying',0,$true),
    @('Normal','REVELATIONDANCE','Special','',0,$false),
    @('Normal','WEATHERBALL','Special','Normal',0,$false),
    @('Fire','FLAMETHROWER','Special','',0,$false),
    @('','UNKNOWN','Physical','Normal',0,$false)
)
foreach ($case in $stabCases) {
    $actual = Test-MoveStab -MoveType $case[0] -MoveKey $case[1] -Category $case[2] -UserTypes $case[3] -UserItem $case[4]
    if ($actual -ne $case[5]) { throw "STAB of $($case[1]) used by '$($case[3])': expected $($case[5]), got $actual" }
}
Write-Host 'Type effectiveness: standard, dual types, immunity, special moves, unknowns and STAB OK'
