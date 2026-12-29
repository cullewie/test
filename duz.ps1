# Measures CS2 once with the PC as it is, for example after a BIOS change, one command as administrator:
#   iwr https://raw.githubusercontent.com/cullewie/test/main/duz.ps1 -useb | iex
# Changes no setting and asks nothing. Restarts the PC once and takes about 10 minutes.
# ASCII only: "iwr | iex" does not keep other letters.
& {
$Test = 'DUZ'
Invoke-Expression (Invoke-WebRequest 'https://raw.githubusercontent.com/cullewie/test/main/test.ps1' -UseBasicParsing).Content
}
