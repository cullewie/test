# Ends an unfinished test, puts its values back, removes its files and starts from the beginning. As administrator:
#   iwr https://raw.githubusercontent.com/cullewie/test/main/bastan.ps1 -useb | iex
# ASCII only: "iwr | iex" does not keep other letters.
& {
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$ps = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
$root = Join-Path $env:ProgramFiles 'cs2bench'
$state = Join-Path $root 'calisma\durum.xml'
try {
    if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { throw "PowerShell'i yonetici olarak ac" }
    if (Test-Path -LiteralPath $state) {
        $m = $null
        if ([Threading.Mutex]::TryOpenExisting('Global\cs2bench', [ref]$m)) { $m.Dispose(); throw 'Test penceresi hala acik. Kapat, komutu yeniden calistir' }
        # did Windows start with test values?
        $restart = Select-String -LiteralPath $state -Pattern '<S N="BootSet">[^<]' -Quiet
        Write-Host 'Eski test kapatiliyor, ayarlar geri yaziliyor'
        # the test's own question "D / B" is answered with B: put everything back and finish
        & $ps -NoLogo -NoProfile -ExecutionPolicy Bypass -Command "function Read-Host { 'B' }; & '$(Join-Path $root 'app\Test.ps1')'"
        if (Test-Path -LiteralPath $state) { throw 'Eski test kapatilamadi' }
        # its cleanup runs in the background and removes the folder last
        for ($i = 0; (Test-Path -LiteralPath $root) -and $i -lt 300; $i++) { Start-Sleep -Seconds 1 }
        if (Test-Path -LiteralPath $root) { throw 'Temizlik bitmedi. Bir dakika sonra komutu yeniden calistir' }
        if ($restart) { Write-Host 'Ayarlar geri yazildi. Bilgisayari yeniden baslat, sonra ayni komutu yeniden calistir' -ForegroundColor Yellow; return }
    }
    Invoke-Expression (Invoke-WebRequest 'https://raw.githubusercontent.com/cullewie/test/main/test.ps1' -UseBasicParsing).Content
}
catch { Write-Host "DURDU: $($_.Exception.Message)" -ForegroundColor Red }
}
