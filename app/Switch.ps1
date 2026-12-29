# CPU security mitigations on against off ($Test = 'YAMA'), in turns. Every session starts with a restart of its own.
# Asks nothing, because the user is away, and ends before the time in CS2TEST_UNTIL (HH:mm).

# 0 = the values of this PC, 1 = the other state. The first four cancel a drift, after them it goes on in pairs. Every stop leaves Windows running with the PC's own values.
$SwitchOrder = 0, 1, 1, 0, 1, 0, 1, 0, 1, 0, 1, 0
# kalici.ps1 keeps CS2 off core 0 with this task. It rests during the test: here CS2 runs on all cores.
$CoreTaskName = 'cullewie-cs2'

function Test-SwitchRun { (Test-PlainRun) -or ($State -and @($State.Groups) -contains 'YAMA') }
function Get-Until { $t = (Get-Date).Date + [TimeSpan]$env:CS2TEST_UNTIL; if ($t -lt (Get-Date)) { $t.AddDays(1) } else { $t } }
# Average of the sessions so far, with restarts and failures
function Get-SwitchMinutes { if ($State.Results.Count) { ((Get-Date) - $State.Started).TotalMinutes / $State.Results.Count } else { 9.5 } }
# Is there time until the next session with the PC's own values has ended?
function Test-SwitchTime {
    $n = 0; foreach ($i in $State.Queue) { $n++; if ($i.Key -eq $Control.Key) { break } }
    (Get-Date).AddMinutes($n * (Get-SwitchMinutes) + 3) -le $State.Until
}

function Stop-CoreTask {
    $t = Get-ScheduledTask -TaskName $CoreTaskName -ErrorAction SilentlyContinue
    if (-not $t -or '' + $t.State -eq 'Disabled') { return }
    $State.CoreTask = $true; Save-State
    Stop-ScheduledTask -TaskName $CoreTaskName -ErrorAction SilentlyContinue
    $null = Disable-ScheduledTask -TaskName $CoreTaskName
    Write-Log 'Çekirdek 0 görevi test boyunca kapalı'
}
function Start-CoreTask {
    if (-not $State.CoreTask) { return }
    $null = Enable-ScheduledTask -TaskName $CoreTaskName
    Start-ScheduledTask -TaskName $CoreTaskName
    $State.CoreTask = $false
}

# What Windows really runs with, asked as Microsoft's SpeculationControl module does: class 201, bit 0 = Spectre variant 2 mitigation in use
function Get-Mitigation {
    try {
        if (-not ('Cs2Test.Mitigation' -as [type])) { Add-Type -Namespace Cs2Test -Name Mitigation -MemberDefinition '[DllImport("ntdll.dll")] public static extern int NtQuerySystemInformation(int type, [Out] byte[] data, int length, out int used);' }
        $d = New-Object byte[] 8; $used = 0
        $status = [Cs2Test.Mitigation]::NtQuerySystemInformation(201, $d, 8, [ref]$used)
        if ($status -ne 0) { throw ('durum 0x{0:X}' -f $status) }
        $(if ($d[0] -band 1) { 'açık' } else { 'kapalı' }) + (' (0x{0:X})' -f [BitConverter]::ToUInt32($d, 0))
    } catch { 'okunamadı, ' + (Get-Message $_) }
}

# One session: CS2 opens, a warm-up run and two recordings, CS2 closes. The mask of cs2.exe is only read.
function Measure-Switch($Option, $File) {
    Assert-NoFaceit
    Write-Log ('  Windows yamaları: ' + (Get-Mitigation))
    Start-Steam
    # right after the restart Steam may still be logging in, and the registry may still hold the user from before the restart
    foreach ($i in 1..60) {
        $a = Get-ItemProperty 'HKCU:\Software\Valve\Steam\ActiveProcess' -ErrorAction SilentlyContinue
        if ($a.ActiveUser -and @(Get-Process steam -ErrorAction SilentlyContinue | ForEach-Object { $_.Id }) -contains $a.pid) { break }
        Start-Sleep -Seconds 1
    }
    Start-CapFrameX
    Start-Cs2 @()
    Write-Log ('  Çekirdek maskesi: 0x{0:X}' -f (Get-CoreMask))
    $recordings = @()
    foreach ($n in 0, 1, 2) {
        $name = if ($n) { "kayıt $n" } else { 'ısınma' }
        foreach ($try in 1, 2) {
            if ((Get-Date).AddMinutes(3) -gt $State.Until) { throw 'süre doldu' }
            try {
                $r = New-Recording "$File-$n" (Join-Path $Work "kayit\$File-$n.txt")
                # the frame rate curve shows whether the benchmark map played
                $k = [Cs2Test.Frames]::Similarity($State.Reference, $r.Series)
                if ($k -lt 0.6) { throw ('benchmark haritası oynamadı (benzerlik ' + (Format-Number $k) + ')') }
                break
            } catch { if ($try -eq 2 -or -not (Get-Cs2)) { throw }; Write-Log ("  $name yenileniyor: " + (Get-Message $_)) Yellow; Wait-Until 165 }
        }
        if ($n) { $recordings += $r }
        Write-Log ("  ${name}: " + (Get-RecordingText $r))
    }
    Close-Program cs2
    [pscustomobject]@{ Recordings = $recordings; Trace = $null }
}

function Show-Switch($Rows) { $script:Before = $Control; $script:After = $Options[0]; Show-Comparison $Rows }

# Measures the options with these keys in turns, each after a restart of its own, until $Until at the latest
function Start-SwitchRun($Original, $Group, $Keys, $Until) {
    Write-Host 'Gerisi kendiliğinden olur. Test bitene kadar fareye ve klavyeye dokunma.' -ForegroundColor Yellow
    Assert-NoFaceit; Assert-Console
    Install-CapFrameX
    foreach ($d in $Work, (Join-Path $Work 'kayit')) { $null = New-Item -ItemType Directory -Force $d }
    Close-Program cs2
    Write-Log 'Bilgisayarın durumu okunuyor'
    $script:State = [pscustomobject]@{
        Id = (Get-Date -Format 'MMdd-HHmm'); Date = (Get-Date -Format 'dd.MM.yyyy HH:mm'); Groups = @($Group); Original = $Original; Pc = (Get-PcState $Original)
        Queue = (New-List @($Keys | ForEach-Object { New-Step $_ })); Results = (New-List @()); Skipped = (New-List @())
        Reference = @(Get-Earlier)[0].Recordings[0].Series; Failures = 0; Boot = (Get-BootTime); BootSet = ''; Next = ''; Restarting = $false
        Until = $Until; Started = (Get-Date); Used = $true; CoreTask = $false
    }
    Write-Log ('Karşılaştırılan: ' + $Options[0].Key + '. Windows yamaları şu an: ' + (Get-Mitigation))
    Backup-Settings
    Save-State
    Start-Run
}

function New-SwitchRun($Original) {
    $script:Options = @(Get-Options $Original | Where-Object { $_.Group -eq 'YAMA' })
    $until = Get-Until
    if ((Get-Date).AddMinutes(45) -gt $until) { throw ('saat ' + $until.ToString('HH:mm') + ' sınırına kadar süre yetmiyor, en az 45 dakika gerekli') }
    Write-Host ''
    Write-Host ('CPU güvenlik yamaları açıkken ve kapalıyken sırayla ölçülür. Her ölçümden önce bilgisayar yeniden başlar. En geç ' + $until.ToString('HH:mm') + ' biter.')
    Start-SwitchRun $Original 'YAMA' @(foreach ($i in $SwitchOrder) { @($Control, $Options[0])[$i].Key }) $until
}
