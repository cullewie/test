# The PC as it is, for example after a BIOS change ($Test = 'DUZ'): one restart, one CS2 session of Switch.ps1, about 10 minutes.
# Changes no setting and asks nothing. onceki-yama.json holds the ten sessions that YAMA measured with the BIOS of 29.12.

function Test-PlainRun { $State -and @($State.Groups) -contains 'DUZ' }
# Compared with the earlier sessions that had the CPU mitigations in the same state as Windows has them now
function Use-PlainOptions {
    $side = if ((Get-Mitigation).StartsWith('kapalı')) { 'kapalı' } else { 'açık' }
    $script:Control = $script:Before = New-Option 'DUZ' "Önceki BIOS, yamalar $side"
    $script:After = New-Option 'DUZ' 'Şimdiki BIOS'
    $script:Options = @($After)
}

function Show-Plain($Rows) {
    Show-Comparison $Rows
    $errors = @(Get-WinEvent -FilterHashtable @{ LogName = 'System'; ProviderName = 'Microsoft-Windows-WHEA-Logger'; StartTime = (Get-BootTime) } -ErrorAction SilentlyContinue).Count
    Write-Log "Test sırasında donanım hatası (WHEA): $errors" $(if ($errors) { 'Yellow' } else { 'Gray' })
}

function New-PlainRun($Original) {
    Use-PlainOptions
    Write-Host ''
    Write-Host 'Bilgisayar olduğu gibi ölçülür, hiçbir ayar değişmez. Süre yaklaşık 10 dakika, bilgisayar birazdan bir kez yeniden başlar.'
    Start-SwitchRun $Original 'DUZ' $After.Key ((Get-Date).AddMinutes(60))
}
