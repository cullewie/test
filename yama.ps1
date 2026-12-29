# Measures CS2 with the CPU security mitigations on and off in turns, one command as administrator:
#   iwr https://raw.githubusercontent.com/cullewie/test/main/yama.ps1 -useb | iex
# Asks nothing. Restarts the PC before every measurement, ends before 20:00 and puts every value back.
# ASCII only: "iwr | iex" does not keep other letters.
& {
$Test = 'YAMA'
$env:CS2TEST_UNTIL = '20:00'
Invoke-Expression (Invoke-WebRequest 'https://raw.githubusercontent.com/cullewie/test/main/test.ps1' -UseBasicParsing).Content
}
