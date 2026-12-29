# CS2 as Windows starts it against CS2 without core 0 and with one thread per core ($Test = 'MASKE'), in turns in one CS2 session.
# The mask belongs to the running cs2.exe: it is gone when CS2 closes. Nothing has to be put back and nothing survives a restart.

# 0 = the mask CS2 starts with, 1 = without core 0. This order cancels a drift during the session, also one that slows down.
$CoreOrder = 0, 1, 1, 0, 1, 0, 0, 1

function Get-CoreMask { $c = Get-Cs2; if (-not $c) { throw 'CS2 kapandı' }; $c.ProcessorAffinity.ToInt64() }
function Set-CoreMask([long]$Mask) {
    $c = Get-Cs2
    if (-not $c) { throw 'CS2 kapandı' }
    $c.ProcessorAffinity = [IntPtr]$Mask
    if ((Get-CoreMask) -ne $Mask) { throw 'çekirdek maskesi yazılamadı' }
}

# Every core but the first, one thread per core
function Get-FreeMask {
    $cpu = Get-CimInstance Win32_Processor | Select-Object -First 1
    if ($cpu.NumberOfLogicalProcessors -ne 2 * $cpu.NumberOfCores) { throw 'SMT kapalı, bu test SMT açıkken ölçer' }
    $mask = [long]0; for ($i = 2; $i -lt $cpu.NumberOfLogicalProcessors; $i += 2) { $mask += [long]1 -shl $i }
    $mask
}
# One recording with a mask that is written before the map loads. A recording that failed is made once more.
function New-MaskRecording($Name, $File, [long]$Mask) {
    foreach ($try in 1, 2) {
        try {
            Set-CoreMask $Mask
            $r = New-Recording $File (Join-Path $Work "kayit\$File.txt")
            if ((Get-CoreMask) -ne $Mask) { throw 'çekirdek maskesi ölçüm sırasında değişti' }
            # the frame rate curve shows whether the benchmark map played
            if ($State.Reference) { $k = [Cs2Test.Frames]::Similarity($State.Reference, $r.Series); if ($k -lt 0.6) { throw ('benchmark haritası oynamadı (benzerlik ' + (Format-Number $k) + ')') } }
            else { $State.Reference = $r.Series }
            return $r
        } catch { if ($try -eq 2 -or -not (Get-Cs2)) { throw }; Write-Log ("  $Name yenileniyor: " + (Get-Message $_)) Yellow; Wait-Until 165 }
    }
}
function Get-RecordingText($r) { 'gecikme ' + (Format-Number $r.Latency) + ' ms, kareden kareye ' + (Format-Number $r.Step '0.000') + ' ms, 4 ms üstü kare ' + $r.Over4 + ', ' + (Format-Number $r.Fps '0') + ' FPS' }

function Measure-Cores($Option, [long]$Mask) {
    Start-Steam
    Start-CapFrameX
    Start-Cs2 @()
    $masks = (Get-CoreMask), $Mask
    Write-Log ('Maskeler: mevcut 0x{0:X}, çekirdek 0 boş 0x{1:X}' -f $masks)
    # the warm-up run
    $null = Start-Map
    for ($i = 0; $i -lt $CoreOrder.Count; $i++) {
        $side = $CoreOrder[$i]; $o = @($Control, $Option)[$side]
        $file = '{0:00}-{1}' -f ($i + 1), @('kontrol', 'cekirdek0-bos')[$side]
        Wait-Until 165
        $r = New-MaskRecording ('kayıt ' + ($i + 1)) $file $masks[$side]
        $null = $State.Results.Add([pscustomobject]@{ Key = $o.Key; Group = $o.Group; Round = $i + 1; File = $file; Time = (Get-Date -Format 'dd.MM HH:mm'); Recordings = @($r); Trace = $null })
        Write-Log ('  ' + ($i + 1) + '/' + $CoreOrder.Count + ' ' + $o.Key + ': ' + (Get-RecordingText $r))
        $null = Send-Progress
    }
}

function New-CoreRun($Original) {
    $mask = Get-FreeMask
    $option = New-Option 'MASKE' 'Çekirdek 0 boş'
    $script:Before = $Control; $script:After = $option
    # spread of single recordings in one session, in percent. Measured on 13 sessions on 29.12
    $script:Spread = @{ Latency = 1.5; Step = 0.5 }
    Write-Host ''
    Write-Host 'CS2 tek oturumda sırayla mevcut ayarla ve çekirdek 0 boşken ölçülür. Süre yaklaşık 30 dakika, bilgisayar yeniden başlamaz.'
    Write-Host 'CS2 kendiliğinden açılıp kapanır. Test bitene kadar fareye ve klavyeye dokunma.' -ForegroundColor Yellow
    Assert-NoFaceit; Assert-Console
    Install-CapFrameX
    foreach ($d in $Work, (Join-Path $Work 'kayit')) { $null = New-Item -ItemType Directory -Force $d }
    Close-Program cs2
    Write-Log 'Bilgisayarın durumu okunuyor'
    $script:State = [pscustomobject]@{
        Id = (Get-Date -Format 'MMdd-HHmm'); Date = (Get-Date -Format 'dd.MM.yyyy HH:mm'); Groups = @('MASKE'); Original = $Original; Pc = (Get-PcState $Original)
        Queue = (New-List @()); Results = (New-List @()); Skipped = (New-List @()); Reference = ''; BootSet = ''
    }
    Backup-Settings
    [Cs2Test.Keys]::StayAwake(); [Cs2Test.Keys]::NoQuickEdit()
    try { Wait-Boot; Set-CapFrameXConfig; Measure-Cores $option $mask }
    catch { Write-Log ('DURDU: ' + (Get-Message $_)) Red; $null = Send-Progress }
    finally { Close-Program cs2 }
    Complete-Run
}
