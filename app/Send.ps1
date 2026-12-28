# Sends the test's log or result to the user's own log store (the Cloudflare Worker cullewie-logs). Returns the id of the upload.
# ASCII only and without a byte order mark: gonder.ps1 runs this file through "iex".
function Send-TestFiles([string]$Session, [string[]]$Files) {
    Add-Type -AssemblyName System.IO.Compression
    $memory = New-Object IO.MemoryStream
    $zip = New-Object IO.Compression.ZipArchive $memory, ([IO.Compression.ZipArchiveMode]::Create), $true
    try {
        foreach ($f in $Files) {
            # the test must be able to write its log while it is read here
            $in = New-Object IO.FileStream $f, ([IO.FileMode]::Open), ([IO.FileAccess]::Read), ([IO.FileShare]'ReadWrite, Delete')
            try { $out = $zip.CreateEntry([IO.Path]::GetFileName($f)).Open(); try { $in.CopyTo($out) } finally { $out.Dispose() } } finally { $in.Dispose() }
        }
    } finally { $zip.Dispose() }
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
    $headers = @{ 'X-Cullewie-Kind' = 'apps'; 'X-Cullewie-Version' = 'cs2test'; 'X-Cullewie-Session' = "cs2test-$Session" }
    # three tries: right after a restart the network may not be ready
    foreach ($try in 1..3) {
        try { return (Invoke-RestMethod 'https://cullewie-logs.cullewie.workers.dev/upload' -Method Post -Headers $headers -Body $memory.ToArray() -ContentType 'application/zip' -TimeoutSec 30).id }
        catch { if ($try -eq 3) { throw }; Start-Sleep -Seconds 5 }
    }
}
