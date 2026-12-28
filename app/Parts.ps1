# The first option is everything together. The parts are measured only when it is still better after a second measurement; otherwise they are dropped.
function Update-Parts {
    $all = $Options[0]
    if (@($all.Changes[0].V).Count -lt 2 -or -not $State.Queue.Count -or $State.Queue[0].Key -eq $all.Key) { return }
    $row = @(Get-Rows | Where-Object { $_.Key -eq $all.Key })
    $skipped = @($State.Skipped | ForEach-Object { $_.Key })
    if (-not $row.Count -and $skipped -notcontains $all.Key) { return }
    $better = $row.Count -and $row[0].Verdict -eq 'daha iyi' -and $skipped -notcontains $all.Key
    $parts = @($Options | Select-Object -Skip 1 | ForEach-Object { $_.Key })
    $queued = @($State.Queue | ForEach-Object { $_.Key })
    if ($better -and $row[0].Sessions -eq 1) { Write-Log 'Hepsi birden kazandırdı, bir kez daha ölçülüyor' Green; $State.Queue.Insert(0, (New-Step $all.Key 2)) }
    elseif ($better) {
        $done = @($State.Results | ForEach-Object { $_.Key }) + $skipped + $queued
        $add = @(foreach ($p in $parts) { if ($done -notcontains $p) { New-Step $p } })
        if (-not $add.Count) { return }
        Write-Log 'Hepsi birden iki ölçümün ortalamasında kazandırdı, parçalar tek tek ölçülüyor' Green
        $State.Queue.InsertRange(0, $add)
    } else {
        $keep = @($State.Queue | Where-Object { $parts -notcontains $_.Key })
        if ($keep.Count -eq $queued.Count) { return }
        Write-Log 'Hepsi birden kazandırmadı, parçalar ölçülmeyecek' Yellow
        $State.Queue = New-List $keep
    }
    Save-State
}
