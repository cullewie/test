# Tests a set of Windows and driver values that this PC does not have, one command as administrator:
#   iwr https://raw.githubusercontent.com/cullewie/test/main/test.ps1 -useb | iex
# Puts the folder app (a copy of cullewie/cs2bench with app\Paket.ps1) into C:\Program Files\cs2bench and starts it.
# The same command continues an unfinished test. app\Clean.ps1 removes everything afterwards. cekirdek.ps1 starts another test ($Test) through this file.
# ASCII only: "iwr | iex" does not keep other letters.
& {
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$repo = 'cullewie/test'
$ps = "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe"
$icacls = "$env:SystemRoot\System32\icacls.exe"
$protocol = [Net.ServicePointManager]::SecurityProtocol
$stage = ''
if (-not $Test) { $Test = 'PAKET' }
function Test-Mutex([string]$Name) { $m = $null; if ([Threading.Mutex]::TryOpenExisting("Global\$Name", [ref]$m)) { $m.Dispose(); $true } else { $false } }

try {
    if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { throw "PowerShell'i yonetici olarak ac, komutu yeniden calistir" }
    if (-not [Environment]::Is64BitProcess) { throw "64 bit PowerShell'de calistir" }
    # the last two are the names before cs2bench
    foreach ($name in 'cs2bench-window', 'cs2bench', 'cs2-compare-setting-window', 'cs2-test-system') { if (Test-Mutex $name) { throw 'CS2 Latency Test zaten acik. Pencereyi kapat, komutu yeniden calistir' } }
    for ($i = 0; (Test-Mutex 'cs2bench-clean') -and $i -lt 120; $i++) { Start-Sleep -Milliseconds 500 }

    $root = Join-Path $env:ProgramFiles 'cs2bench'
    $app = Join-Path $root 'app'
    # another unfinished test needs its own files, which this copy would replace
    $state = Join-Path $root 'calisma\durum.xml'
    if ((Test-Path -LiteralPath $state) -and ($Test -ne 'PAKET' -or -not (Select-String -LiteralPath $state -Pattern '<S>PAKET</S>' -SimpleMatch -Quiet))) { throw 'Bitmemis baska bir CS2 testi var. Once onu bitir' }
    [void](New-Item -ItemType Directory -Force $root)
    & $icacls $root /setowner '*S-1-5-32-544' /T /C /Q | Out-Null
    & $icacls $root /inheritance:r /grant:r '*S-1-5-18:(OI)(CI)F' '*S-1-5-32-544:(OI)(CI)F' | Out-Null
    if ($LASTEXITCODE) { throw "Klasor izinleri yazilamadi: $root" }

    $stage = Join-Path $root ('stage-' + [guid]::NewGuid().ToString('N'))
    if ($PSScriptRoot) { Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'app') -Destination $stage -Recurse }
    else {
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        Write-Host 'Indiriliyor'
        # every file from the same commit
        $commit = (Invoke-RestMethod "https://api.github.com/repos/$repo/commits/main" -UseBasicParsing -TimeoutSec 60).sha
        $tree = Invoke-RestMethod "https://api.github.com/repos/$repo/git/trees/${commit}:app?recursive=1" -UseBasicParsing -TimeoutSec 60
        foreach ($f in @($tree.tree | Where-Object { $_.type -eq 'blob' })) {
            if ($f.path -cnotmatch '^([A-Za-z0-9_-]+/)?[A-Za-z0-9_-]+(\.[A-Za-z0-9_-]+)+$') { throw "Beklenmeyen dosya adi: $($f.path)" }
            $file = Join-Path $stage $f.path.Replace('/', '\')
            [void](New-Item -ItemType Directory -Force (Split-Path $file))
            Invoke-WebRequest "https://raw.githubusercontent.com/$repo/$commit/app/$($f.path)" -OutFile $file -UseBasicParsing -TimeoutSec 120
            if ((Get-Item -LiteralPath $file).Length -ne $f.size) { throw "Dosya eksik indi: $($f.path)" }
        }
    }
    foreach ($name in 'Test.ps1', 'Window.ps1') { if (-not (Test-Path -LiteralPath (Join-Path $stage $name))) { throw 'Dosyalar indirilemedi' } }
    # the old files go only now; calisma\ (an unfinished test) stays
    if (Test-Path -LiteralPath $app) { Remove-Item -LiteralPath $app -Recurse -Force }
    Move-Item -LiteralPath $stage -Destination $app; $stage = ''
    # .NET does not load a DLL that is marked as coming from the internet
    Get-ChildItem -LiteralPath $app -Recurse -File | Unblock-File

    & $ps -NoLogo -NoProfile -ExecutionPolicy Bypass -File (Join-Path $app 'Test.ps1') -Test $Test
}
catch { Write-Host "DURDU: $($_.Exception.Message)" -ForegroundColor Red }
finally {
    [Net.ServicePointManager]::SecurityProtocol = $protocol
    if ($stage -and (Test-Path -LiteralPath $stage)) { Remove-Item -LiteralPath $stage -Recurse -Force -ErrorAction SilentlyContinue }
}
}
