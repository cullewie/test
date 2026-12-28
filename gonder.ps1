# Sends the log of a running test, or the newest result on the desktop when no test is running. Changes nothing.
#   iwr https://raw.githubusercontent.com/cullewie/test/main/gonder.ps1 -useb | iex
# ASCII only: "iwr | iex" does not keep other letters.
& {
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    Invoke-Expression (Invoke-WebRequest 'https://raw.githubusercontent.com/cullewie/test/main/app/Send.ps1' -UseBasicParsing).Content
    $log = Join-Path $env:ProgramFiles 'cs2bench\calisma\gunluk.txt'
    $file = if (Test-Path -LiteralPath $log) { $log } else { Get-ChildItem -LiteralPath ([Environment]::GetFolderPath('Desktop')) -Filter 'CS2TEST_*.zip' -File | Sort-Object LastWriteTime -Descending | Select-Object -First 1 -ExpandProperty FullName }
    if (-not $file) { throw 'Suren test ya da sonuc yok' }
    $id = Send-TestFiles 'elle' @($file)
    Write-Host "Gonderildi: $([IO.Path]::GetFileName($file)) ($id)" -ForegroundColor Green
}
catch { Write-Host "DURDU: $($_.Exception.Message)" -ForegroundColor Red }
}
