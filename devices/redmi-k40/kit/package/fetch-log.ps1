$ErrorActionPreference = "Stop"
$Root = Split-Path -Parent $MyInvocation.MyCommand.Path
$Fastboot = Join-Path $Root "bin\fastboot.exe"
if (-not (Test-Path -LiteralPath $Fastboot)) { throw "fastboot.exe not found at $Fastboot" }

$lines = (& $Fastboot devices 2>&1) | Out-String
$devs = @($lines -split "`r?`n" | Where-Object { $_ -match '\s+fastboot\s*$' } | ForEach-Object { ($_ -split '\s+')[0] })
if ($devs.Count -ne 1) {
    throw "Esperado 1 dispositivo em fastboot (xnuloader), encontrado $($devs.Count): $($devs -join ', '). Segure 5 dedos na tela do iOS (se iniciado com start-log.bat) para voltar ao loader."
}
$serial = $devs[0]
$outFile = Join-Path $Root "modem-boot.log"
& $Fastboot -s $serial oem log
if ($LASTEXITCODE -ne 0) { throw "fastboot oem log falhou ($LASTEXITCODE)" }
& $Fastboot -s $serial get_staged $outFile
if ($LASTEXITCODE -ne 0) { throw "fastboot get_staged falhou ($LASTEXITCODE)" }
$info = Get-Item -LiteralPath $outFile
Write-Host ("Log salvo em {0} ({1:N0} bytes)" -f $info.FullName, $info.Length) -ForegroundColor Green
