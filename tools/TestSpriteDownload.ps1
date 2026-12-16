# Get-SpriteFile non deve fermare il tracker: risponde subito 'pending', poi 'ready' (o 'failed') quando il download finisce.
$ErrorActionPreference = 'Stop'
$overlay = Join-Path $PSScriptRoot '..\LiveOverlay.ps1'
$tokens = $null; $errors = $null
$ast = [System.Management.Automation.Language.Parser]::ParseFile($overlay, [ref]$tokens, [ref]$errors)
if ($errors.Count) { throw $errors[0] }
$fn = $ast.Find({ param($node) $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Get-SpriteFile' }, $true)
if ($null -eq $fn) { throw 'Get-SpriteFile not found' }
Invoke-Expression $fn.Extent.Text
$spriteDownloads = @{}

$root = Join-Path ([IO.Path]::GetTempPath()) ('kaizo-sprite-test-' + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $root | Out-Null
try {
    $source = Join-Path $root 'source.png'
    [IO.File]::WriteAllBytes($source, [byte[]](1..200))
    $target = Join-Path $root 'home-1.png'
    $first = Get-SpriteFile $target ([Uri]::new($source).AbsoluteUri)
    if ($first -ne 'pending') { throw "First call: expected pending, got $first" }
    $state = $first
    for ($i = 0; $i -lt 100 -and $state -eq 'pending'; $i++) { Start-Sleep -Milliseconds 50; $state = Get-SpriteFile $target ([Uri]::new($source).AbsoluteUri) }
    if ($state -ne 'ready') { throw "Download: expected ready, got $state" }
    if ((Get-Item $target).Length -ne 200 -or (Test-Path "$target.download")) { throw 'Downloaded file wrong or temporary file left' }
    if ((Get-SpriteFile $target 'http://unused.invalid/') -ne 'ready') { throw 'Cached file: expected ready' }

    $missing = Join-Path $root 'home-2.png'
    $state = Get-SpriteFile $missing ([Uri]::new((Join-Path $root 'nothing.png')).AbsoluteUri)
    for ($i = 0; $i -lt 100 -and $state -eq 'pending'; $i++) { Start-Sleep -Milliseconds 50; $state = Get-SpriteFile $missing ([Uri]::new((Join-Path $root 'nothing.png')).AbsoluteUri) }
    if ($state -ne 'failed' -or (Test-Path $missing) -or (Test-Path "$missing.download")) { throw "Missing source: expected failed and no files, got $state" }
    if ($spriteDownloads.Count -ne 0) { throw 'Finished downloads must leave the pending list' }
} finally {
    Remove-Item -LiteralPath $root -Recurse -Force -ErrorAction SilentlyContinue
}
'Sprite download OK: pending, then ready or failed, without blocking.'
