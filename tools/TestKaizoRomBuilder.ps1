# Prova New-KaizoRom con i file veri, anche su una patch nuova di Poly:
#   .\tools\TestKaizoRomBuilder.ps1 <Rossofuoco.gba> <patch.mxp> [<altra patch.mxp> ...]
# Dice cosa il bridge ritrova in ogni patch e cosa resta spento.
param([Parameter(Mandatory)][string]$FireRed, [Parameter(Mandatory, ValueFromRemainingArguments)][string[]]$Mxp)
. (Join-Path $PSScriptRoot '..\KaizoRomBuilder.ps1')
# La patch del 5/12/2026 deve dare esattamente la ROM che giocavamo, più il blocco della schermata Save failed (2 byte) il controllo nella routine degli script dei personaggi (40 byte), il tutorial spento (3 byte) e Volo tolto dalla Zona Safari (1 byte).
$known = @{ '6e8196fd8bc5939f5b2cbbb38037a0baf2d68ae8d8199af70fa2a859ba880de6' = '84ae6af7a3026b533c36b5cc8e9b816f2e498b9d609e6f37c7a763d2579be556' }
$out = Join-Path ([IO.Path]::GetTempPath()) "kaizo-test-$PID.gba"; $mapFile = "$out.lua"
try {
    foreach ($patch in $Mxp) {
        $time = Measure-Command { $map = New-KaizoRom -FireRedPath $FireRed -MxpPath $patch -OutputPath $out -MapPath $mapFile }
        "== $([IO.Path]::GetFileName($patch)): ROM e mappa in $([math]::Round($time.TotalSeconds, 1)) s"
        $expected = $known[(Get-FileHash $patch -Algorithm SHA256).Hash.ToLower()]
        if ($expected) {
            if ((Get-FileHash $out -Algorithm SHA256).Hash.ToLower() -ne $expected) { throw 'SHA-256 diverso dalla ROM del 5/12' }
            'OK: identica alla ROM del 5/12'
        }
        $off = @($map.Keys | Where-Object { $null -eq $map[$_] })
        if ($off) { "Non trovati (funzioni spente): $($off -join ', ')" } else { 'Tutti gli indirizzi trovati.' }
        Get-Content $mapFile | Select-Object -Skip 1
    }
    # Una patch .mxp sbagliata (Rossofuoco al posto della patch) deve fermarsi senza scrivere nulla.
    Remove-Item $out, $mapFile -ErrorAction SilentlyContinue
    try { $null = New-KaizoRom -FireRedPath $FireRed -MxpPath $FireRed -OutputPath $out -MapPath $mapFile; throw 'accettata una patch falsa' }
    catch { if ((Test-Path $out) -or (Test-Path $mapFile)) { throw 'file scritto con una patch falsa' }; "OK: patch falsa rifiutata ($($_.Exception.Message))" }
} finally { Remove-Item $out, $mapFile -ErrorAction SilentlyContinue }
