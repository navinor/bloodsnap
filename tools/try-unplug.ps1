$ErrorActionPreference = 'Stop'
$work = "$env:RUNNER_TEMP\vdd"
New-Item -ItemType Directory -Force $work | Out-Null
function Get-Pinned($url, $sha, $to) {
    Invoke-WebRequest $url -OutFile "$work\$to.zip"
    if ((Get-FileHash "$work\$to.zip").Hash -ne $sha) { throw "Wrong checksum for $to" }
    Expand-Archive "$work\$to.zip" "$work\$to" -Force
}
Get-Pinned 'https://github.com/nefarius/nefcon/releases/download/v1.14.0/nefcon_v1.14.0.zip' 'a15557da24a9efca203158de3b43b0eaf982db231f0194031f1ed428bc13e669' 'nefcon'
Get-Pinned 'https://github.com/VirtualDrivers/Virtual-Display-Driver/releases/download/26.12.3/VirtualDisplayDriver-x64.Driver.Only.zip' '9238068c6288e05445381e7bfb111d71e1a554d44f5f9293d5156d181c83c066' 'driver'

$signer = (Get-AuthenticodeSignature "$work\driver\MttVDD.cat").SignerCertificate
"driver signed by $($signer.Subject)"
Export-Certificate -Cert $signer -FilePath "$work\signer.cer" | Out-Null
Import-Certificate "$work\signer.cer" -CertStoreLocation Cert:\LocalMachine\TrustedPublisher | Out-Null
New-Item -ItemType Directory -Force C:\VirtualDisplayDriver | Out-Null
Copy-Item "$work\driver\vdd_settings.xml" C:\VirtualDisplayDriver

Add-Type -AssemblyName System.Windows.Forms
Add-Type 'using System.Runtime.InteropServices; public class Topology { [DllImport("user32.dll")] public static extern int SetDisplayConfig(uint a, System.IntPtr b, uint c, System.IntPtr d, uint flags); }'
function Show-Screens($when) { "$when`: " + (([System.Windows.Forms.Screen]::AllScreens | ForEach-Object { "$($_.DeviceName) $($_.Bounds)" }) -join ' | ') }

& powershell -NoProfile -Command "Add-Type -AssemblyName System.Windows.Forms; [System.Windows.Forms.Screen]::AllScreens | ForEach-Object { 'before: ' + `$_.DeviceName + ' ' + `$_.Bounds }"
$tool = (Get-ChildItem "$work\nefcon" -Recurse -Filter nefconw.exe | Where-Object FullName -like '*x64*').FullName
$p = Start-Process $tool -ArgumentList 'install', "$work\driver\MttVDD.inf", 'Root\MttVDD' -Wait -PassThru
"driver install exit $($p.ExitCode)"
Start-Sleep 8
$extend = 0x84
"extend the desktop: $([Topology]::SetDisplayConfig(0, [IntPtr]::Zero, 0, [IntPtr]::Zero, $extend))"
Start-Sleep 3
Show-Screens 'with the second screen'
Get-PnpDevice -Class Display | Format-Table Status, FriendlyName, InstanceId -AutoSize | Out-String -Width 200
$device = Get-PnpDevice -Class Display | Where-Object { $_.HardwareID -contains 'Root\MttVDD' }

Remove-Item captures-run.txt -ErrorAction SilentlyContinue
$test = Start-Process blood -ArgumentList 'test', '--tag', 'unplug', '--show-output' -NoNewWindow -PassThru -RedirectStandardOutput "$work\out.txt" -RedirectStandardError "$work\err.txt"
$null = $test.Handle
$until = (Get-Date).AddSeconds(240)
while (-not (Test-Path captures-run.txt) -and -not $test.HasExited -and (Get-Date) -lt $until) { Start-Sleep -Milliseconds 200 }
if (Test-Path captures-run.txt) {
    Start-Sleep 3
    Disable-PnpDevice -InstanceId $device.InstanceId -Confirm:$false
    'unplugged'
    Start-Sleep 4
    Enable-PnpDevice -InstanceId $device.InstanceId -Confirm:$false
    'plugged in again'
}
if (-not $test.WaitForExit(90000)) { $test.Kill(); 'the test did not end' }
Get-Content "$work\out.txt", "$work\err.txt"
exit $test.ExitCode
