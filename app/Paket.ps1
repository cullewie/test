# A set of Windows and driver values that this PC does not have, tested in parts and all together ($Test = 'PAKET'). Every part needs a restart.
# Left out: what the test cannot show (privacy, TCP, USB idle, sound, crosshair) and SmartScreen off.

$PaketOff = 'useplatformtick', 'disabledynamictick'
$PaketFile = 'AYAR_GERI_AL.reg'

function New-PaketItem($Part, $Path, $Name, $New, $Type = 'DWord') { [pscustomobject]@{ Part = $Part; Path = $Path; Name = $Name; New = $New; Type = $Type; Value = $null; OldType = ''; Missing = @() } }
function Get-PaketItems {
    $control = 'HKLM:\SYSTEM\CurrentControlSet\Control'; $driver = 'HKLM:\SYSTEM\CurrentControlSet\Services\nvlddmkm'
    $kernel = "$control\Session Manager\kernel"; $games = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Multimedia\SystemProfile\Tasks\Games'
    # 0x32, 0, 0xf, 0x14
    New-PaketItem 'CEKIRDEK' $kernel 'PriorityControl' 50
    New-PaketItem 'CEKIRDEK' $kernel 'DisableOverlappedExecution' 0
    New-PaketItem 'CEKIRDEK' $kernel 'TimeIncrement' 15
    New-PaketItem 'CEKIRDEK' $kernel 'QuantumLength' 20
    New-PaketItem 'CEKIRDEK' $kernel 'ThreadDpcEnable' 0
    # hexadecimal on purpose
    New-PaketItem 'CEKIRDEK' $control 'SvcHostSplitThresholdInKB' 0x33554432
    New-PaketItem 'CEKIRDEK' $games 'Background Only' 'False' 'String'
    New-PaketItem 'CEKIRDEK' $games 'Clock Rate' 10000
    New-PaketItem 'CEKIRDEK' $games 'SFIO Priority' 'High' 'String'
    New-PaketItem 'CEKIRDEK' 'HKCU:\System\GameConfigStore' 'GameDVR_EFSEFeatureFlags' 0
    # Spectre variant 2 and Meltdown mitigations off, for the time of the measurement only
    foreach ($n in 'FeatureSettingsOverride', 'FeatureSettingsOverrideMask') { New-PaketItem 'YAMA' "$control\Session Manager\Memory Management" $n 3 }
    # the same two not set: the mitigations as Windows has them by default
    foreach ($n in 'FeatureSettingsOverride', 'FeatureSettingsOverrideMask') { New-PaketItem 'YAMA-ACIK' "$control\Session Manager\Memory Management" $n $null }
    foreach ($n in 'ExitLatency', 'ExitLatencyCheckEnabled', 'Latency', 'LatencyToleranceDefault', 'LatencyToleranceFSVP', 'LatencyTolerancePerfOverride', 'LatencyToleranceScreenOffIR', 'RtlCapabilityCheckLatency') { New-PaketItem 'DPC' "$control\Power" $n 1 }
    foreach ($n in 'DefaultD3TransitionLatencyActivelyUsed', 'DefaultD3TransitionLatencyIdleLongTime', 'DefaultD3TransitionLatencyIdleMonitorOff', 'DefaultD3TransitionLatencyIdleNoContext', 'DefaultD3TransitionLatencyIdleShortTime', 'DefaultD3TransitionLatencyIdleVeryLongTime',
        'DefaultLatencyToleranceIdle0', 'DefaultLatencyToleranceIdle0MonitorOff', 'DefaultLatencyToleranceIdle1', 'DefaultLatencyToleranceIdle1MonitorOff', 'DefaultLatencyToleranceMemory', 'DefaultLatencyToleranceNoContext', 'DefaultLatencyToleranceNoContextMonitorOff',
        'DefaultLatencyToleranceOther', 'DefaultLatencyToleranceTimerPeriod', 'DefaultMemoryRefreshLatencyToleranceActivelyUsed', 'DefaultMemoryRefreshLatencyToleranceMonitorOff', 'DefaultMemoryRefreshLatencyToleranceNoContext', 'Latency',
        'MaxIAverageGraphicsLatencyInOneBucket', 'MiracastPerfTrackGraphicsLatency', 'MonitorLatencyTolerance', 'MonitorRefreshLatencyTolerance', 'TransitionLatency') { New-PaketItem 'DPC' "$control\GraphicsDrivers\Power" $n 1 }
    foreach ($n in 'DisablePreemption', 'DisableCudaContextPreemption', 'DisablePreemptionOnS3S4', 'UvmDisable') { New-PaketItem 'NVIDIA' $driver $n 1 }
    foreach ($n in 'EnableCEPreemption', 'EnableTiledDisplay', 'LogWarningEntries', 'LogPagingEntries', 'LogEventEntries', 'LogErrorEntries', 'ComputePreemption') { New-PaketItem 'NVIDIA' $driver $n 0 }
    New-PaketItem 'NVIDIA' "$driver\Global\NVTweak" 'DisplayPowerSaving' 0
    New-PaketItem 'NVIDIA' "$control\GraphicsDrivers\Scheduler" 'EnablePreemption' 0
    New-PaketItem 'NVIDIA' 'HKLM:\SOFTWARE\Microsoft\Windows\Dwm' 'OverlayTestMode' 5
}
# "" = not set, otherwise "yes" or "no". The names in the list of bcdedit are not translated, the values may be.
function Get-PaketBoot($Name) {
    $lines = @(bcdedit.exe /enum '{current}')
    if ($LASTEXITCODE) { throw 'önyükleme ayarları okunamadı' }
    foreach ($l in $lines) { if ($l -match "^$Name\s+(\S+)") { if ($Matches[1] -match '^(No|Off|Hay)') { return 'no' } else { return 'yes' } } }
    ''
}
function Set-PaketBoot($Name, $Value) {
    if ((Get-PaketBoot $Name) -eq $Value) { return }
    if ($Value) { bcdedit.exe /set '{current}' $Name $Value | Out-Null } else { bcdedit.exe /deletevalue '{current}' $Name | Out-Null }
    if ((Get-PaketBoot $Name) -ne $Value) { throw "$Name yazılamadı" }
}
# With BitLocker on, a changed boot setting can ask for the recovery key: the timer part is then left out.
function Test-PaketBitLocker {
    $v = Get-CimInstance -Namespace 'root\cimv2\Security\MicrosoftVolumeEncryption' -ClassName Win32_EncryptableVolume -ErrorAction SilentlyContinue | Where-Object { $_.DriveLetter -eq $env:SystemDrive }
    if ($v) { $v.ProtectionStatus -ne 0 } else { $false }
}

# Can this key, or the nearest one above it that exists, be written?
function Test-KeyWrite($Path) {
    $root = if ($Path.StartsWith('HKLM:')) { [Microsoft.Win32.Registry]::LocalMachine } else { [Microsoft.Win32.Registry]::CurrentUser }
    try { $k = $root.OpenSubKey($Path.Substring(6), $true); if ($k) { $k.Dispose(); $true } else { $false } } catch { $false }
}
# The values before the test. Writes nothing.
function Read-Paket {
    $items = @(Get-PaketItems)
    foreach ($i in $items) {
        $i.Value = Get-RegValue $i.Path $i.Name
        if ($null -ne $i.Value) { $i.OldType = '' + (Get-Item -LiteralPath $i.Path).GetValueKind($i.Name) }
        # the keys that the test creates, the deepest first
        $p = $i.Path; $i.Missing = @(while (-not (Test-Path -LiteralPath $p)) { $p; $p = $p.Substring(0, $p.LastIndexOf('\')) })
        if (-not (Test-KeyWrite $p)) { throw "kayıt defteri anahtarı yazılamıyor: $p" }
    }
    $boot = @(if (-not (Test-PaketBitLocker)) { foreach ($n in $PaketOff) { [pscustomobject]@{ Name = $n; Value = (Get-PaketBoot $n) } } })
    [pscustomobject]@{ Items = $items; Boot = $boot }
}
function Set-Paket($Parts) {
    $k = $State.Original.Paket
    foreach ($i in $k.Items) { if ($Parts -contains $i.Part) { Set-RegValue $i.Path $i.Name $i.New $i.Type } }
    if ($Parts -contains 'ZAMAN') { foreach ($b in $k.Boot) { Set-PaketBoot $b.Name 'yes' } }
}
function Test-Paket($Parts) {
    $k = $State.Original.Paket
    foreach ($i in $k.Items) { if ($Parts -contains $i.Part -and (Get-RegValue $i.Path $i.Name) -ne $i.New) { return $false } }
    if ($Parts -contains 'ZAMAN') { foreach ($b in $k.Boot) { if ((Get-PaketBoot $b.Name) -ne 'yes') { return $false } } }
    $true
}
function Restore-Paket {
    $k = $State.Original.Paket; $failed = @()
    foreach ($i in $k.Items) { try { if ((Get-RegValue $i.Path $i.Name) -ne $i.Value) { Set-RegValue $i.Path $i.Name $i.Value $i.OldType } } catch { $failed += $i.Name } }
    foreach ($p in @($k.Items | ForEach-Object { $_.Missing } | Select-Object -Unique | Sort-Object Length -Descending)) {
        if ((Test-Path -LiteralPath $p) -and -not @(Get-ChildItem -LiteralPath $p).Count -and -not (Get-Item -LiteralPath $p).ValueCount) { Remove-Item -LiteralPath $p }
    }
    foreach ($b in $k.Boot) { try { Set-PaketBoot $b.Name $b.Value } catch { $failed += $b.Name } }
    if ($failed.Count) { throw ($failed -join ', ') }
}

# A file on the desktop that puts the registry values back by hand, for a PC that only starts in safe mode. Removed after the test.
function Get-PaketFile { Join-Path ([Environment]::GetFolderPath('Desktop')) $PaketFile }
function Write-PaketFile {
    $lines = @('Windows Registry Editor Version 5.00')
    foreach ($g in $State.Original.Paket.Items | Group-Object Path) {
        $lines += '', ('[' + $g.Name.Replace('HKLM:', 'HKEY_LOCAL_MACHINE').Replace('HKCU:', 'HKEY_CURRENT_USER') + ']')
        foreach ($i in $g.Group) {
            $lines += '"' + $i.Name + '"=' + $(if ($null -eq $i.Value) { '-' } elseif ($i.OldType -eq 'DWord') { 'dword:' + $i.Value.ToString('x8') } elseif ($i.OldType -eq 'String') { '"' + $i.Value.Replace('\', '\\').Replace('"', '\"') + '"' } else { throw "$($i.Name): beklenmeyen tür $($i.OldType)" })
        }
    }
    [IO.File]::WriteAllText((Get-PaketFile), ($lines -join "`r`n") + "`r`n", [Text.Encoding]::Unicode)
}
function Remove-PaketFile { Remove-Item -LiteralPath (Get-PaketFile) -Force -ErrorAction SilentlyContinue }

function Get-PaketOptions($Paket) {
    $parts = [ordered]@{ CEKIRDEK = 'Çekirdek değerleri'; DPC = 'DPC-ISR değerleri'; NVIDIA = 'NVIDIA preemption + MPO kapalı'; YAMA = 'CPU güvenlik yamaları kapalı' }
    if (@($Paket.Boot).Count) { $parts['ZAMAN'] = 'Zamanlayıcı (bcdedit)' }
    New-Option 'PAKET' 'Hepsi birden' @{ T = 'paket'; V = @($parts.Keys) } -Restart
    foreach ($p in $parts.Keys) { New-Option 'PAKET' $parts[$p] @{ T = 'paket'; V = @($p) } -Restart }
    # Both.ps1
    New-Option 'IKISI' 'İkisi beraber' @{ T = 'paket'; V = @('YAMA') } -Restart
    # Switch.ps1: the state that this PC does not have
    if (@($Paket.Items | Where-Object { $_.Part -eq 'YAMA' -and $_.Value -eq 3 }).Count -eq 2) { New-Option 'YAMA' 'CPU yamaları açık' @{ T = 'paket'; V = @('YAMA-ACIK') } -Restart }
    else { New-Option 'YAMA' 'CPU yamaları kapalı' @{ T = 'paket'; V = @('YAMA') } -Restart }
}
