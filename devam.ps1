# For a test that was started before app\Parts.ps1 existed: from the next restart on, the parts are measured only when everything together was better.
#   iwr https://raw.githubusercontent.com/cullewie/test/main/devam.ps1 -useb | iex
# ASCII only: "iwr | iex" does not keep other letters.
& {
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
try {
    $app = Join-Path $env:ProgramFiles 'cs2bench\app'
    $file = Join-Path $app 'Test.ps1'
    if (-not (Test-Path -LiteralPath (Join-Path $env:ProgramFiles 'cs2bench\calisma\durum.xml'))) { throw 'Suren test yok' }
    $text = [IO.File]::ReadAllText($file)
    if ($text.Contains('Update-Parts')) { Write-Host 'Zaten guncel' -ForegroundColor Green; return }
    $load = ". (Join-Path `$PSScriptRoot 'Check.ps1')"
    $loop = "while (`$State.Queue.Count) {`r`n        `$item = `$State.Queue[0]"
    foreach ($x in $load, $loop) { if (([regex]::Matches($text, [regex]::Escape($x))).Count -ne 1) { throw 'Beklenmeyen surum, hicbir sey degismedi' } }
    $new = $text.Replace($load, ". (Join-Path `$PSScriptRoot 'Parts.ps1')`r`n" + $load).Replace($loop, $loop.Replace('$item', "Update-Parts`r`n        `$item"))
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $parts = Join-Path $app 'Parts.ps1'
    Invoke-WebRequest 'https://raw.githubusercontent.com/cullewie/test/main/app/Parts.ps1' -OutFile $parts -UseBasicParsing -TimeoutSec 60
    if (-not [IO.File]::ReadAllText($parts).Contains('function Update-Parts')) { throw 'Dosya eksik indi, hicbir sey degismedi' }
    Unblock-File -LiteralPath $parts
    [IO.File]::WriteAllText("$file.yeni", $new, (New-Object Text.UTF8Encoding $true))
    Move-Item -LiteralPath "$file.yeni" -Destination $file -Force
    Write-Host 'Tamam. Bu pencereyi kapat, test devam ediyor' -ForegroundColor Green
}
catch { Write-Host "DURDU: $($_.Exception.Message)" -ForegroundColor Red }
}
