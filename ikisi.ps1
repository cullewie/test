# Measures CS2 with the CPU security mitigations off and core 0 free at the same time, one command as administrator:
#   iwr https://raw.githubusercontent.com/cullewie/test/main/ikisi.ps1 -useb | iex
# Restarts the PC once. The mitigations are written back after the measurement and are on again after the next restart.
# ASCII only: "iwr | iex" does not keep other letters.
& {
$Test = 'IKISI'
Invoke-Expression (Invoke-WebRequest 'https://raw.githubusercontent.com/cullewie/test/main/test.ps1' -UseBasicParsing).Content
}
