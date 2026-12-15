# Prova New-KaizoRom con i file veri: .\tools\TestKaizoRomBuilder.ps1 <Rossofuoco.gba> <patch.mxp>
param([Parameter(Mandatory)][string]$FireRed, [Parameter(Mandatory)][string]$Mxp)
. (Join-Path $PSScriptRoot '..\KaizoRomBuilder.ps1')
$out = Join-Path ([IO.Path]::GetTempPath()) "kaizo-test-$PID.gba"
try {
    $time = Measure-Command { New-KaizoRom -FireRedPath $FireRed -MxpPath $Mxp -OutputPath $out }
    if ((Get-FileHash $out -Algorithm SHA256).Hash.ToLower() -ne $KaizoFinalSha256) { throw 'SHA-256 diverso' }
    "OK: ROM corretta in $([int]$time.TotalSeconds) s"
    # Una patch .mxp sbagliata (Rossofuoco al posto della patch) deve fermarsi senza scrivere nulla.
    Remove-Item $out
    try { New-KaizoRom -FireRedPath $FireRed -MxpPath $FireRed -OutputPath $out; throw 'accettata una patch falsa' }
    catch { if (Test-Path $out) { throw 'file scritto con una patch falsa' }; "OK: patch falsa rifiutata ($($_.Exception.Message))" }
} finally { Remove-Item $out -ErrorAction SilentlyContinue }
