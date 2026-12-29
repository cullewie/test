# Keeps the two settings that lowered the PC latency of CS2 in the tests, one command as administrator:
#   iwr https://raw.githubusercontent.com/cullewie/test/main/kalici.ps1 -useb | iex
#   1. CS2 without core 0 and with one thread per core: a task writes the mask to every cs2.exe, not while FACEIT is open
#   2. CPU security mitigations off: FeatureSettingsOverride and FeatureSettingsOverrideMask = 3 (Microsoft KB4073119), after a restart
# The same command later shows the state and takes back both or only the mitigations.
# ASCII only: "iwr | iex" does not keep other letters.
& {
$ErrorActionPreference = 'Stop'
$name = 'cullewie-cs2'
$folder = Join-Path $env:ProgramFiles $name
$watcher = Join-Path $folder 'Cekirdek.ps1'
$before = Join-Path $folder 'onceki.json'
$key = 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Memory Management'
$values = 'FeatureSettingsOverride', 'FeatureSettingsOverrideMask'
$code = @'
# Keeps CS2 off core 0. The task "cullewie-cs2" starts this at logon, see https://github.com/cullewie/test/blob/main/kalici.ps1
param([long]$Mask)
$ErrorActionPreference = 'SilentlyContinue'
while ($true) {
    Start-Sleep -Seconds 5
    $cs2 = [Diagnostics.Process]::GetProcessesByName('cs2') | Select-Object -First 1
    if (-not $cs2) { continue }
    # CS2 writes its own mask while it starts. As in the tests it starts with all cores, then the mask is written and checked for two minutes.
    Start-Sleep -Seconds 25
    foreach ($i in 1..24) {
        if ((Get-Process *faceit*) -or $cs2.HasExited) { break }
        $cs2.Refresh()
        if ($cs2.ProcessorAffinity.ToInt64() -ne $Mask) { $cs2.ProcessorAffinity = [IntPtr]$Mask }
        Start-Sleep -Seconds 5
    }
    # nothing runs during the game. While FACEIT is open cs2.exe is not even opened.
    if (Get-Process *faceit*) { while (Get-Process -Id $cs2.Id) { Start-Sleep -Seconds 30 } } else { $cs2.WaitForExit() }
}
'@

function Get-Value($Name) { (Get-Item -LiteralPath $key).GetValue($Name) }
function Get-Mask { $c = Get-Process cs2 -ErrorAction SilentlyContinue | Select-Object -First 1; if ($c) { $a = $c.ProcessorAffinity; if ($null -ne $a) { $a.ToInt64() } } }
function Test-Task { $t = Get-ScheduledTask -TaskName $name -ErrorAction SilentlyContinue; [bool]($t -and $t.State -eq 'Running') }
function Show-State {
    $m = if (Get-Process *faceit*) { -1 } else { Get-Mask }
    # the folder changes when the values are written or put back: Windows uses them after the next restart
    $restart = [IO.Directory]::GetLastWriteTime($folder) -gt (Get-CimInstance Win32_OperatingSystem).LastBootUpTime
    Write-Host ('  Cekirdek 0 gorevi: ' + $(if (Test-Task) { 'calisiyor' } else { 'CALISMIYOR' }))
    Write-Host ('  CS2: ' + $(if ($m -eq -1) { 'FACEIT acik, bakilmadi' } elseif ($null -eq $m) { 'acik degil' } elseif ($m -eq $mask) { 'cekirdek 0 bos (maske 0x{0:X})' -f $m } else { 'cekirdek 0 bos DEGIL (maske 0x{0:X})' -f $m }))
    Write-Host ('  CPU guvenlik yamalari: ' + $(if ((Get-Value $values[0]) -eq 3 -and (Get-Value $values[1]) -eq 3) { 'kapali' } else { 'acik' }) + $(if ($restart) { ' OLACAK, bilgisayar yeniden baslayinca' }))
}
function Restore-Values {
    if (-not (Test-Path -LiteralPath $before)) { return }
    $old = [IO.File]::ReadAllText($before) | ConvertFrom-Json
    foreach ($v in $values) {
        if ($null -ne $old.$v) { $null = New-ItemProperty -LiteralPath $key -Name $v -Value $old.$v -PropertyType DWord -Force }
        elseif ($null -ne (Get-Value $v)) { Remove-ItemProperty -LiteralPath $key -Name $v }
    }
    Remove-Item -LiteralPath $before
}
function Remove-All {
    if (Get-ScheduledTask -TaskName $name -ErrorAction SilentlyContinue) { Stop-ScheduledTask -TaskName $name; Unregister-ScheduledTask -TaskName $name -Confirm:$false }
    Restore-Values
    if (Test-Path -LiteralPath $folder) { Remove-Item -LiteralPath $folder -Recurse -Force }
}
function Restart-Pc { if ((Read-Host 'Yamalar icin yeniden baslatma gerekiyor. R: simdi yeniden baslat   Enter: sonra') -eq 'R') { shutdown.exe /r /t 5 | Out-Null } }

try {
    if (-not ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { throw "PowerShell'i yonetici olarak ac, komutu yeniden calistir" }
    if (-not [Environment]::Is64BitProcess) { throw "64 bit PowerShell'de calistir" }
    if (Test-Path -LiteralPath (Join-Path $env:ProgramFiles 'cs2bench\calisma\durum.xml')) { throw 'Bitmemis bir CS2 testi var. Once onu bitir' }
    $cpu = Get-CimInstance Win32_Processor | Select-Object -First 1
    $mask = [long]0; for ($i = 2; $i -lt $cpu.NumberOfLogicalProcessors; $i += 2) { $mask += [long]1 -shl $i }

    if (Test-Path -LiteralPath $folder) {
        Write-Host 'Kurulu:' -ForegroundColor Green
        Show-State
        $a = Read-Host 'Y: yalnizca guvenlik yamalarini geri ac   G: hepsini geri al   Enter: oldugu gibi birak'
        if ('Y', 'G' -notcontains $a) { return }
        $restart = Test-Path -LiteralPath $before
        if ($a -eq 'Y') { Restore-Values; Write-Host 'Yamalarin ilk degerleri geri yazildi, cekirdek 0 gorevi duruyor' -ForegroundColor Green }
        else { Remove-All; Write-Host 'Hepsi geri alindi' -ForegroundColor Green }
        if ($restart) { Restart-Pc }
        return
    }

    if ($cpu.NumberOfLogicalProcessors -ne 2 * $cpu.NumberOfCores) { throw 'SMT kapali, bu ayar SMT acikken olculdu' }
    try {
        $null = New-Item -ItemType Directory -Force $folder
        [IO.File]::WriteAllText($watcher, $code)
        $old = [ordered]@{}; foreach ($v in $values) { $old[$v] = Get-Value $v }
        [IO.File]::WriteAllText($before, ($old | ConvertTo-Json))
        foreach ($v in $values) { $null = New-ItemProperty -LiteralPath $key -Name $v -Value 3 -PropertyType DWord -Force }
        $action = New-ScheduledTaskAction -Execute "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" -Argument "-NoLogo -NoProfile -NonInteractive -ExecutionPolicy Bypass -File `"$watcher`" -Mask $mask"
        $principal = New-ScheduledTaskPrincipal -UserId 'S-1-5-18' -LogonType ServiceAccount -RunLevel Highest
        $settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit ([TimeSpan]::Zero)
        $null = Register-ScheduledTask -TaskName $name -Action $action -Trigger (New-ScheduledTaskTrigger -AtLogOn) -Principal $principal -Settings $settings -Force
        Start-ScheduledTask -TaskName $name
        foreach ($i in 1..10) { Start-Sleep -Seconds 1; if ($i -ge 3 -and (Test-Task)) { break } }
        if (-not (Test-Task)) { throw 'Cekirdek 0 gorevi baslamadi' }
    } catch { $e = $_; Remove-All; throw $e }

    $tried = $false
    if (-not (Get-Process *faceit*)) {
        Write-Host 'Gorev CS2 ile deneniyor, yaklasik 1 dakika. CS2 kendiliginden acilir'
        # through Explorer, so that Steam does not run as administrator
        if (-not (Get-Process cs2 -ErrorAction SilentlyContinue)) { Start-Process explorer.exe 'steam://rungameid/730' }
        for ($i = 0; $i -lt 180 -and -not $tried; $i++) { Start-Sleep -Seconds 1; $tried = (Get-Mask) -eq $mask }
    }
    Write-Host 'Kuruldu:' -ForegroundColor Green
    Show-State
    if (-not $tried) { Write-Host 'Gorev CS2 ile denenemedi. FACEIT kapali ve CS2 acikken ayni komutu calistir, durumu gosterir' -ForegroundColor Yellow }
    Write-Host 'Geri almak icin ayni komutu yeniden calistir'
    Restart-Pc
}
catch { Write-Host "DURDU: $($_.Exception.Message)" -ForegroundColor Red }
}
