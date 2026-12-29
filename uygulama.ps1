# Puts the row "CPU yamalari" into cullewie's apps on this PC, to try it before it goes to cullewie-s-apps. One command as administrator:
#   iwr https://raw.githubusercontent.com/cullewie/test/main/uygulama.ps1 -useb | iex
# After the restart the same command tells whether Windows really runs without the mitigations.
# Back to the released app: $AppsOnly = 1; iwr https://raw.githubusercontent.com/cullewie/cullewie-s-apps/main/IWR.ps1 -useb | iex
# ASCII only: "iwr | iex" does not keep other letters.
& {
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
# the changed files come from this repo, every other one from the release they were made for
$new = 'https://raw.githubusercontent.com/cullewie/test/e42ac2d0933f7fbdc13a2dd4ad2ab0348a30f919/apps/'
$release = 'https://raw.githubusercontent.com/cullewie/cullewie-s-apps/6407f7bbcb76c73fe94a148577997b9a8ffd3f78/src/'
$changed = 'Install.ps1', 'web/bridge.js'
$manifestHash = '3CB60553FF0A803D869D34C7852338ED0E9D696B2FAE32C7DF8B12828E804363'
$dir = Join-Path $env:ProgramData 'Cullewie\Apps'
$stage = Join-Path $dir 'deneme'

function Test-File($Path, $Hash) { (Test-Path -LiteralPath $Path) -and (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash -eq $Hash }
function Get-Local($Root, $Path) { Join-Path $Root ($Path -replace '/', '\') }
function Save-File($Url, $Path, $Hash) {
    $null = New-Item -ItemType Directory -Force (Split-Path $Path)
    Invoke-WebRequest $Url -UseBasicParsing -OutFile $Path -TimeoutSec 120
    if (-not (Test-File $Path $Hash)) { throw "$(Split-Path $Path -Leaf) eksik indi. Komutu yeniden calistir" }
}
# what Windows runs with now, asked as Microsoft's SpeculationControl module does: class 201, bit 0 = Spectre variant 2 mitigation in use
function Get-Now {
    if (-not ('Cullewie.Nt' -as [type])) { Add-Type -Namespace Cullewie -Name Nt -MemberDefinition '[DllImport("ntdll.dll")] public static extern int NtQuerySystemInformation(int type, [Out] byte[] data, int length, out int used);' }
    $data = New-Object byte[] 8; $used = 0
    if ([Cullewie.Nt]::NtQuerySystemInformation(201, $data, 8, [ref]$used) -ne 0) { 'okunamadi' } elseif ($data[0] -band 1) { 'acik' } else { 'kapali' }
}

try {
    if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { throw "PowerShell'i yonetici olarak ac, komutu yeniden calistir" }
    if (-not [Environment]::Is64BitProcess) { throw "64 bit PowerShell'de calistir" }
    if (-not (Test-Path -LiteralPath (Join-Path $dir 'Apps.ps1'))) { throw "cullewie's apps bu bilgisayarda kurulu degil" }
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

    # only what differs on this PC is downloaded, and all of it is checked before the first file is replaced
    $list = Join-Path $stage 'manifest.json'
    Save-File ($new + 'manifest.json') $list $manifestHash
    $files = @((Get-Content -LiteralPath $list -Raw | ConvertFrom-Json).files | Where-Object { -not (Test-File (Get-Local $dir $_.path) $_.sha256) })
    foreach ($f in $files) { Save-File ($(if ($changed -contains $f.path) { $new } else { $release }) + $f.path) (Get-Local $stage $f.path) $f.sha256 }

    # an open window still shows the old page. While it installs something nothing is touched
    $open = @(Get-CimInstance Win32_Process -Filter "Name = 'powershell.exe'" | Where-Object { $_.ProcessId -ne $PID -and $_.CommandLine -and $_.CommandLine.IndexOf($dir, [StringComparison]::OrdinalIgnoreCase) -ge 0 })
    if ($open | Where-Object { $_.CommandLine -match 'Install\.ps1|Nvidia\.ps1|Theme\.ps1' }) { throw 'Uygulama su anda is yapiyor. Bitince komutu yeniden calistir' }
    foreach ($p in $open) { Stop-Process -Id $p.ProcessId -Force -ErrorAction SilentlyContinue; Wait-Process -Id $p.ProcessId -Timeout 15 -ErrorAction SilentlyContinue }
    foreach ($f in $files) { Move-Item -LiteralPath (Get-Local $stage $f.path) -Destination (Get-Local $dir $f.path) -Force }
    # the setup opens the apps window only when these two fit the files
    Move-Item -LiteralPath $list -Destination (Join-Path $dir 'manifest.json') -Force
    Set-Content -LiteralPath (Join-Path $dir 'manifest.sha256') -Value $manifestHash -Encoding ASCII
    Write-Host 'CPU yamalari satiri uygulamada' -ForegroundColor Green

    # core 0 was left out: its task from kalici.ps1 goes if the user says so. The mitigations stay as they are
    if ((Get-ScheduledTask -TaskName 'cullewie-cs2' -ErrorAction SilentlyContinue) -and (Read-Host 'Cekirdek 0 ayari bu bilgisayarda kurulu. E: kaldir   Enter: kalsin') -eq 'E') {
        Stop-ScheduledTask -TaskName 'cullewie-cs2'
        Unregister-ScheduledTask -TaskName 'cullewie-cs2' -Confirm:$false
        Remove-Item -LiteralPath (Join-Path $env:ProgramFiles 'cullewie-cs2') -Recurse -Force
        Write-Host 'Cekirdek 0 ayari kaldirildi' -ForegroundColor Green
    }

    $k = Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management'
    $next = if ($k.FeatureSettingsOverride -eq 3 -and $k.FeatureSettingsOverrideMask -eq 3) { 'kapali' } else { 'acik' }
    $now = Get-Now
    Write-Host "CPU yamalari su an: $now$(if ($now -ne $next) { ", bilgisayar yeniden baslayinca $next olacak" })"
    Start-Process (Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe') -ArgumentList '-NoLogo', '-NoProfile', '-STA', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden', '-File', "`"$(Join-Path $dir 'Apps.ps1')`"" -WindowStyle Hidden
    Write-Host 'Pencere birkac saniyede acilir'
}
catch { Write-Host "DURDU: $($_.Exception.Message)" -ForegroundColor Red }
finally { Remove-Item -LiteralPath $stage -Recurse -Force -ErrorAction SilentlyContinue }
}
