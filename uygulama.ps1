# Tries on this PC what the setup of cullewie's apps will do: it turns the CPU mitigations off by itself, the row in the window is gone.
# One command as administrator:
#   iwr https://raw.githubusercontent.com/cullewie/test/main/uygulama.ps1 -useb | iex
# The lines that run come out of the setup's own Tweaks.ps1 (off) and Vanilla.ps1 (Windows' default). Nothing else of the setup runs.
# At the end the mitigations are off, and the result goes to the log store.
# Back to the released app: $AppsOnly = 1; iwr https://raw.githubusercontent.com/cullewie/cullewie-s-apps/main/IWR.ps1 -useb | iex
# ASCII only: "iwr | iex" does not keep other letters.
& {
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
# the setup's changed scripts come from this repo, the window without the row is the release before it
$new = 'https://raw.githubusercontent.com/cullewie/test/d3ede2908509a4284a032b03186b16cc2497699f/'
$release = 'https://raw.githubusercontent.com/cullewie/cullewie-s-apps/6407f7bbcb76c73fe94a148577997b9a8ffd3f78/src/'
$scripts = @{
    'kurulum/Tweaks.ps1'  = '90AE698482099E41185B76AB1FF85D80C746B7352316AA7D35137B1FE2277DB1'
    'kurulum/Vanilla.ps1' = '9C858CABD46367150A23867D7AAAB23861580EFAABC9472CEE36E001DC2CBD7E'
    'app/Send.ps1'        = 'A685F530BCA64DEFD71BE9C6634F6AD15491D3E48BA218CFF58BEA041652274E'
}
$manifestHash = '3D0E277B96DF72D0429055FB9E9C7B8622D4507179F686914F703E7BCC7315AE'
$dir = Join-Path $env:ProgramData 'Cullewie\Apps'
$stage = Join-Path $dir 'deneme'
$key = 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management'
$log = New-Object System.Collections.Generic.List[string]

function Say($Text, $Color = 'Gray') { $log.Add($Text); Write-Host $Text -ForegroundColor $Color }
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
# "3/3" = off, "/" = not set, Windows' default
function Get-Values { $k = Get-ItemProperty -LiteralPath $key; "$($k.FeatureSettingsOverride)/$($k.FeatureSettingsOverrideMask)" }
# a script's own statements from $From up to $To, with the function that they call. The whole file must be readable for this PowerShell
function Get-Part($File, $From, $To, $Function) {
    $e = $null
    $ast = [Management.Automation.Language.Parser]::ParseFile($File, [ref]$null, [ref]$e)
    if ($e) { throw "$(Split-Path $File -Leaf), satir $($e[0].Extent.StartLineNumber): $($e[0].Message)" }
    $text = @($ast.EndBlock.Statements | ForEach-Object { $_.Extent.Text })
    $a = [array]::IndexOf($text, $From); $b = [array]::IndexOf($text, $To)
    if ($a -lt 0 -or $b -le $a) { throw "$(Split-Path $File -Leaf): satirlar bulunamadi" }
    [scriptblock]::Create((@('$ErrorActionPreference = ''Continue''') + @($text | Where-Object { $Function -and $_ -like "function $Function *" }) + $text[$a..($b - 1)]) -join "`n")
}
function Write-Log([string]$Text, [string]$Color = 'Gray') { Write-Host $Text -ForegroundColor $Color }

try {
    if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { throw "PowerShell'i yonetici olarak ac, komutu yeniden calistir" }
    if (-not [Environment]::Is64BitProcess) { throw "64 bit PowerShell'de calistir" }
    if (-not (Test-Path -LiteralPath (Join-Path $dir 'Apps.ps1'))) { throw "cullewie's apps bu bilgisayarda kurulu degil" }
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

    # only what differs on this PC is downloaded, and all of it is checked before the first file is replaced
    foreach ($s in $scripts.Keys) { Save-File ($new + $s) (Get-Local $stage $s) $scripts[$s] }
    $list = Join-Path $stage 'manifest.json'
    Save-File ($release + 'manifest.json') $list $manifestHash
    $files = @((Get-Content -LiteralPath $list -Raw | ConvertFrom-Json).files | Where-Object { -not (Test-File (Get-Local $dir $_.path) $_.sha256) })
    foreach ($f in $files) { Save-File ($release + $f.path) (Get-Local $stage $f.path) $f.sha256 }
    $off = Get-Part (Get-Local $stage 'kurulum/Tweaks.ps1') 'Write-Host "CPU mitigations off"' 'Write-Host "Taskbar, Explorer and dark theme"' 'Set-Reg'
    $on = Get-Part (Get-Local $stage 'kurulum/Vanilla.ps1') 'Write-Log ''CPU mitigations on''' 'Write-Log ''Scheduled disk optimization (TRIM on SSDs) on'''

    # an open window still shows the old page. While it installs something nothing is touched
    $open = @(Get-CimInstance Win32_Process -Filter "Name = 'powershell.exe'" | Where-Object { $_.ProcessId -ne $PID -and $_.CommandLine -and $_.CommandLine.IndexOf($dir, [StringComparison]::OrdinalIgnoreCase) -ge 0 })
    if ($open | Where-Object { $_.CommandLine -match 'Install\.ps1|Nvidia\.ps1|Theme\.ps1' }) { throw 'Uygulama su anda is yapiyor. Bitince komutu yeniden calistir' }
    foreach ($p in $open) { Stop-Process -Id $p.ProcessId -Force -ErrorAction SilentlyContinue; Wait-Process -Id $p.ProcessId -Timeout 15 -ErrorAction SilentlyContinue }
    foreach ($f in $files) { Move-Item -LiteralPath (Get-Local $stage $f.path) -Destination (Get-Local $dir $f.path) -Force }
    # the setup opens the apps window only when these two fit the files
    Move-Item -LiteralPath $list -Destination (Join-Path $dir 'manifest.json') -Force
    Set-Content -LiteralPath (Join-Path $dir 'manifest.sha256') -Value $manifestHash -Encoding ASCII
    Say 'CPU yamalari satiri pencereden kalkti' 'Green'

    # the setup turns them off, the reset puts Windows' default back, the setup turns them off again
    $log.Add("once: $(Get-Values)")
    foreach ($step in @('kapatma', $off, '3/3'), @('varsayilana donus', $on, '/'), @('kapatma', $off, '3/3')) {
        foreach ($line in @(& $step[1] 6>&1)) { $log.Add("$line") }
        $values = Get-Values
        $log.Add("$($step[0]): $values")
        if ($values -ne $step[2]) { throw "$($step[0]) calismadi (degerler: $values)" }
    }
    Say 'Kurulumun satirlari calisti: kapatma ve varsayilana donus tamam' 'Green'
    $now = Get-Now
    Say "CPU yamalari su an: $now$(if ($now -ne 'kapali') { ', bilgisayar yeniden baslayinca kapali olacak' })"
    Start-Process (Join-Path $env:SystemRoot 'System32\WindowsPowerShell\v1.0\powershell.exe') -ArgumentList '-NoLogo', '-NoProfile', '-STA', '-ExecutionPolicy', 'Bypass', '-WindowStyle', 'Hidden', '-File', "`"$(Join-Path $dir 'Apps.ps1')`"" -WindowStyle Hidden
    Say 'Pencere birkac saniyede acilir'
}
catch { Say "DURDU: $($_.Exception.Message)" 'Red' }
finally {
    $send = Get-Local $stage 'app/Send.ps1'
    if (Test-File $send $scripts['app/Send.ps1']) {
        try {
            $log.Add("Windows $([Environment]::OSVersion.Version), PowerShell $($PSVersionTable.PSVersion)")
            foreach ($s in @(Get-Service 'FACEIT*' -ErrorAction SilentlyContinue)) { $log.Add("hizmet $($s.Name): $($s.Status)") }
            foreach ($d in @(Get-CimInstance Win32_SystemDriver -Filter "Name LIKE 'FACEIT%'" -ErrorAction SilentlyContinue)) { $log.Add("surucu $($d.Name): $($d.State)") }
            $file = Join-Path $stage 'kurulum-deneme.txt'
            Set-Content -LiteralPath $file -Value $log -Encoding UTF8
            . ([scriptblock]::Create([IO.File]::ReadAllText($send)))
            Write-Host "Gonderildi ($(Send-TestFiles 'kurulum' @($file)))" -ForegroundColor Green
        }
        catch { Write-Host "Kayit gonderilemedi: $($_.Exception.Message)" -ForegroundColor Yellow }
    }
    Remove-Item -LiteralPath $stage -Recurse -Force -ErrorAction SilentlyContinue
}
}
