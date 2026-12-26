param([string]$Exe, [bool]$Kept)
$ErrorActionPreference = 'Stop'
$temp = "$env:LOCALAPPDATA\Bloodsnap\temp"
New-Item -ItemType Directory -Force $temp | Out-Null
$copied = "$temp\Recording 1.mp4"
$other = "$temp\Recording 2.mp4"
Set-Content $copied 'copied'
Set-Content $other 'other'
Set-Clipboard -Path $copied
$app = Start-Process $Exe -PassThru
Start-Sleep 5
if ($app.HasExited) { throw "The app ended with $($app.ExitCode)" }
Stop-Process -Id $app.Id -Force
$app.WaitForExit()
"copied recording still there: $(Test-Path $copied), the other one: $(Test-Path $other)"
if ((Test-Path $copied) -ne $Kept -or (Test-Path $other)) { throw 'Not as expected' }
