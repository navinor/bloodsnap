param([Parameter(Mandatory)][string]$Version)

$ErrorActionPreference = 'Stop'
$app = Join-Path $env:LOCALAPPDATA 'Programs\Bloodsnap'
$run = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
$quiet = '/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART'

if (Test-Path -LiteralPath $app) { throw "Bloodsnap is already installed in $app" }

function Read-UserPath {
    $key = Get-Item 'HKCU:\Environment'
    if ('Path' -notin $key.GetValueNames()) { return 'none' }
    "$($key.GetValueKind('Path')) $($key.GetValue('Path', '', 'DoNotExpandEnvironmentNames'))"
}

function Install-App {
    $setup = Start-Process "$PSScriptRoot\..\dist\Bloodsnap-Setup-v$Version.exe" -ArgumentList $quiet -Wait -PassThru
    if ($setup.ExitCode -ne 0) { throw "Setup exited with $($setup.ExitCode)" }
}

function Uninstall-App {
    $uninstall = Start-Process "$app\unins000.exe" -ArgumentList $quiet -Wait -PassThru
    if ($uninstall.ExitCode -ne 0) { throw "Uninstall exited with $($uninstall.ExitCode)" }
}

function Assert-UserPath($wanted, $when) {
    $got = Read-UserPath
    if ($got -ne $wanted) { throw "PATH $when is '$got', not '$wanted'" }
    "ok: PATH $when is $got"
}

$key = Get-Item 'HKCU:\Environment'
$hadPath = 'Path' -in $key.GetValueNames()
if ($hadPath) {
    $oldPath = $key.GetValue('Path', '', 'DoNotExpandEnvironmentNames')
    $oldKind = $key.GetValueKind('Path')
}
try {
    Set-ItemProperty 'HKCU:\Environment' Path '%USERPROFILE%\bin;C:\Tools;' -Type ExpandString
    Install-App
    foreach ($program in 'bloodsnap.exe', 'bsnap.exe') {
        $installed = (Get-Item "$app\$program").VersionInfo.FileVersion
        if ($installed -ne "$Version.0") { throw "Installed version of $program is $installed" }
    }
    if (-not (Get-ItemProperty $run).Bloodsnap) { throw 'Bloodsnap does not start at sign-in' }
    Assert-UserPath "ExpandString %USERPROFILE%\bin;C:\Tools;;$app" 'after setup'
    Install-App
    Assert-UserPath "ExpandString %USERPROFILE%\bin;C:\Tools;;$app" 'after a second setup'

    Set-ItemProperty 'HKCU:\Environment' Path "%USERPROFILE%\bin;$app;C:\Later" -Type ExpandString
    Uninstall-App
    Assert-UserPath 'ExpandString %USERPROFILE%\bin;C:\Later' 'after uninstall'
    foreach ($program in 'bloodsnap.exe', 'bsnap.exe') {
        if (Test-Path "$app\$program") { throw "Uninstall left $program behind" }
    }
    if ((Get-ItemProperty $run).Bloodsnap) { throw 'Uninstall left the sign-in entry behind' }

    Set-ItemProperty 'HKCU:\Environment' Path 'C:\Tools;' -Type String
    Install-App
    Assert-UserPath "String C:\Tools;;$app" 'of the plain type after setup'
    Uninstall-App
    Assert-UserPath 'String C:\Tools;' 'of the plain type after uninstall'
} finally {
    if ($hadPath) { Set-ItemProperty 'HKCU:\Environment' Path $oldPath -Type $oldKind } else { Remove-ItemProperty 'HKCU:\Environment' Path }
}
