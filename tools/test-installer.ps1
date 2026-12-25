param([Parameter(Mandatory)][string]$Version)

$ErrorActionPreference = 'Stop'
$app = Join-Path $env:LOCALAPPDATA 'Programs\Bloodsnap'
$run = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
$quiet = '/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART'

if (Test-Path -LiteralPath $app) { throw "Bloodsnap is already installed in $app" }

$setup = Start-Process "$PSScriptRoot\..\dist\Bloodsnap-Setup-v$Version.exe" -ArgumentList $quiet -Wait -PassThru
if ($setup.ExitCode -ne 0) { throw "Setup exited with $($setup.ExitCode)" }
$installed = (Get-Item "$app\bloodsnap.exe").VersionInfo.FileVersion
if ($installed -ne "$Version.0") { throw "Installed version is $installed" }
if (-not (Get-ItemProperty $run).Bloodsnap) { throw 'Bloodsnap does not start at sign-in' }

$uninstall = Start-Process "$app\unins000.exe" -ArgumentList $quiet -Wait -PassThru
if ($uninstall.ExitCode -ne 0) { throw "Uninstall exited with $($uninstall.ExitCode)" }
if (Test-Path "$app\bloodsnap.exe") { throw 'Uninstall left bloodsnap.exe behind' }
if ((Get-ItemProperty $run).Bloodsnap) { throw 'Uninstall left the sign-in entry behind' }
