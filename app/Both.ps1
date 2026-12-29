# CPU security mitigations off and core 0 free at the same time ($Test = 'IKISI'): one restart, one CS2 session, about 10 minutes.
# Each of the two alone was measured before. onceki.json holds those recordings and the ones with the current settings.

function Test-BothRun { $State -and @($State.Groups) -contains 'IKISI' }
function Get-Earlier($File = 'onceki.json') { foreach ($x in (ConvertFrom-Json ([IO.File]::ReadAllText((Join-Path $PSScriptRoot $File))))) { $x } }

# The first run warms CS2 up as in the other tests. Here it is recorded too, with all cores: the mitigations alone.
function Measure-Both($Option, $File) {
    Assert-NoFaceit
    Start-Steam
    # right after the restart Steam may still be logging in, and the registry may still hold the user from before the restart
    foreach ($i in 1..60) {
        $a = Get-ItemProperty 'HKCU:\Software\Valve\Steam\ActiveProcess' -ErrorAction SilentlyContinue
        if ($a.ActiveUser -and @(Get-Process steam -ErrorAction SilentlyContinue | ForEach-Object { $_.Id }) -contains $a.pid) { break }
        Start-Sleep -Seconds 1
    }
    Start-CapFrameX
    Start-Cs2 @()
    $stock = Get-CoreMask; $free = Get-FreeMask
    Write-Log ('  Maskeler: mevcut 0x{0:X}, çekirdek 0 boş 0x{1:X}' -f $stock, $free)
    $recordings = @()
    foreach ($n in 0, 1, 2) {
        # it starts with Windows and was closed when core 0 alone was measured
        Stop-Process -Name Spotify -Force -ErrorAction SilentlyContinue
        $name = if ($n) { "kayıt $n" } else { 'ısınma, yalnızca yamalar kapalı' }
        $r = New-MaskRecording $name "$File-$n" $(if ($n) { $free } else { $stock })
        if ($n) { $recordings += $r }
        Write-Log ("  ${name}: " + (Get-RecordingText $r))
        $null = Send-Progress
    }
    Close-Program cs2
    [pscustomobject]@{ Recordings = $recordings; Trace = $null }
}

function Show-Both($Rows) {
    $keys = $Control.Key, 'CPU güvenlik yamaları kapalı', 'Çekirdek 0 boş', 'İkisi beraber'
    $r = @(foreach ($k in $keys) { $Rows | Where-Object { $_.Key -eq $k } })
    Write-Log (''.PadRight(26) + (@('Mevcut', 'Yamalar kapalı', 'Çekirdek 0 boş', 'İkisi beraber' | ForEach-Object { $_.PadLeft(16) }) -join '')) Cyan
    foreach ($l in @('PC gecikmesi (ms)', 'Latency', '0.00'), @('Kareden kareye fark (ms)', 'Step', '0.000'), @('4 ms üstü kare', 'Over4', '0'), @('Ortalama FPS', 'Fps', '0')) {
        Write-Log ($l[0].PadRight(26) + (@($r | ForEach-Object { (Format-Number $_.($l[1]) $l[2]).PadLeft(16) }) -join ''))
    }
    $diff = foreach ($f in 'Latency', 'Step') { (100 * ($r[3].$f / $r[2].$f - 1)).ToString('+\%0.0;-\%0.0;\%0.0', $Turkish) }
    Write-Log ('Yalnızca çekirdek 0 boşken olana göre: PC gecikmesi ' + $diff[0] + ', kareden kareye fark ' + $diff[1]) Green
}

function New-BothRun($Original) {
    $null = Get-FreeMask
    $script:Options = @(Get-Options $Original | Where-Object { $_.Group -eq 'IKISI' })
    Write-Host ''
    Write-Host 'CPU güvenlik yamaları kapalı ve çekirdek 0 boşken ölçülür. Süre yaklaşık 10 dakika, bilgisayar birazdan bir kez yeniden başlar.'
    Write-Host 'Gerisi kendiliğinden olur. Test bitene kadar fareye ve klavyeye dokunma.' -ForegroundColor Yellow
    Assert-NoFaceit; Assert-Console
    Install-CapFrameX
    foreach ($d in $Work, (Join-Path $Work 'kayit')) { $null = New-Item -ItemType Directory -Force $d }
    Close-Program cs2
    Write-Log 'Bilgisayarın durumu okunuyor'
    $script:State = [pscustomobject]@{
        Id = (Get-Date -Format 'MMdd-HHmm'); Date = (Get-Date -Format 'dd.MM.yyyy HH:mm'); Groups = @('IKISI'); Original = $Original; Pc = (Get-PcState $Original -Quick)
        Queue = (New-List @(New-Step $Options[0].Key)); Results = (New-List @()); Skipped = (New-List @())
        Reference = @(Get-Earlier)[0].Recordings[0].Series; Failures = 0; Boot = (Get-BootTime); BootSet = ''; Next = ''; Restarting = $false
    }
    Backup-Settings
    Save-State
    Start-Run
}
