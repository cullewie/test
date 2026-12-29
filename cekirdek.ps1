# Measures CS2 with and without core 0 in one CS2 session, one command as administrator:
#   iwr https://raw.githubusercontent.com/cullewie/test/main/cekirdek.ps1 -useb | iex
# Changes no setting of the PC: the mask belongs to the running cs2.exe and is gone when CS2 closes.
# ASCII only: "iwr | iex" does not keep other letters.
& {
$Test = 'MASKE'
Invoke-Expression (Invoke-WebRequest 'https://raw.githubusercontent.com/cullewie/test/main/test.ps1' -UseBasicParsing).Content
}
