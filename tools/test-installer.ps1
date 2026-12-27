param([Parameter(Mandatory)][string]$Version)

$ErrorActionPreference = 'Stop'
$app = Join-Path $env:LOCALAPPDATA 'Programs\Bloodsnap'
$moved = Join-Path $env:LOCALAPPDATA 'Programs\Bloodsnap 2'
$run = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
$quiet = '/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART'

foreach ($folder in $app, $moved) { if (Test-Path -LiteralPath $folder) { throw "Bloodsnap is already installed in $folder" } }

function Read-UserPath {
    $key = Get-Item 'HKCU:\Environment'
    if ('Path' -notin $key.GetValueNames()) { return 'none' }
    "$($key.GetValueKind('Path')) $($key.GetValue('Path', '', 'DoNotExpandEnvironmentNames') -join ',')"
}

function Set-UserPath($kind, $value) {
    if ($kind -eq 'none') { Remove-ItemProperty 'HKCU:\Environment' Path -ErrorAction SilentlyContinue }
    else { Set-ItemProperty 'HKCU:\Environment' Path $value -Type $kind }
}

function Install-App($more) {
    $setup = Start-Process "$PSScriptRoot\..\dist\Bloodsnap-Setup-v$Version.exe" -ArgumentList ($quiet + $more) -Wait -PassThru
    if ($setup.ExitCode -ne 0) { throw "Setup exited with $($setup.ExitCode)" }
}

function Uninstall-App($folder = $app) {
    $uninstall = Start-Process "$folder\unins000.exe" -ArgumentList $quiet -Wait -PassThru
    if ($uninstall.ExitCode -ne 0) { throw "Uninstall exited with $($uninstall.ExitCode)" }
}

function Assert-UserPath($wanted, $when) {
    $got = Read-UserPath
    if ($got -cne $wanted) { throw "PATH $when is '$got', not '$wanted'" }
    "ok: PATH $when is $got"
}

$key = Get-Item 'HKCU:\Environment'
$oldKind = if ('Path' -in $key.GetValueNames()) { $key.GetValueKind('Path') } else { 'none' }
$oldPath = $key.GetValue('Path', '', 'DoNotExpandEnvironmentNames')
try {
    # What it was, and what setup makes of it. An update changes nothing more, and uninstall brings back the first.
    $cases = @(
        @('ExpandString', '%USERPROFILE%\bin;C:\Tools', "ExpandString %USERPROFILE%\bin;C:\Tools;$app"),
        @('ExpandString', '%USERPROFILE%\bin;', "ExpandString %USERPROFILE%\bin;$app"),
        @('String', 'C:\Tools', "String C:\Tools;$app"),
        @('none', '', "String $app"),
        @('ExpandString', "%USERPROFILE%\bin;$app;C:\Tools", "ExpandString %USERPROFILE%\bin;$app;C:\Tools"),
        @('Binary', [byte[]](1, 2, 3), 'Binary 1,2,3'),
        @('MultiString', @('C:\Tools', 'C:\More'), 'MultiString C:\Tools,C:\More')
    )
    foreach ($case in $cases) {
        Set-UserPath $case[0] $case[1]
        $before = Read-UserPath
        Install-App
        Assert-UserPath $case[2] 'after setup'
        foreach ($program in 'bloodsnap.exe', 'bsnap.exe') {
            $installed = (Get-Item "$app\$program").VersionInfo.FileVersion
            if ($installed -ne "$Version.0") { throw "Installed version of $program is $installed" }
        }
        if (-not (Get-ItemProperty $run).Bloodsnap) { throw 'Bloodsnap does not start at sign-in' }
        Install-App
        Assert-UserPath $case[2] 'after an update'
        Uninstall-App
        Assert-UserPath $before 'after uninstall'
    }
    foreach ($program in 'bloodsnap.exe', 'bsnap.exe') {
        if (Test-Path "$app\$program") { throw "Uninstall left $program behind" }
    }
    if ((Get-ItemProperty $run).Bloodsnap) { throw 'Uninstall left the sign-in entry behind' }

    foreach ($value in 'C:\Tools', "C:\Tools;$app") {
        Set-UserPath 'ExpandString' $value
        Install-App '/MERGETASKS="!path"'
        Assert-UserPath "ExpandString $value" 'with the box unticked'
        Uninstall-App
        Assert-UserPath "ExpandString $value" 'after uninstall'
    }

    Set-UserPath 'ExpandString' '%USERPROFILE%\bin;'
    Install-App
    Set-UserPath 'ExpandString' "%USERPROFILE%\bin;$app;C:\Later"
    Install-App "/DIR=`"$moved`""
    Assert-UserPath "ExpandString %USERPROFILE%\bin;C:\Later;$moved" 'after a move to another folder'
    Uninstall-App $moved
    Assert-UserPath 'ExpandString %USERPROFILE%\bin;C:\Later' 'after uninstall'
    Uninstall-App
    Assert-UserPath 'ExpandString %USERPROFILE%\bin;C:\Later' 'after the uninstall of the first folder'

    Install-App
    Install-App "/DIR=`"$moved`""
    Uninstall-App
    Assert-UserPath "ExpandString %USERPROFILE%\bin;C:\Later;$moved" 'after a move and the uninstall of the first folder'
    Uninstall-App $moved
    Assert-UserPath 'ExpandString %USERPROFILE%\bin;C:\Later' 'after the uninstall of the second folder'

    Install-App
    Install-App '/MERGETASKS="!path"'
    Assert-UserPath 'ExpandString %USERPROFILE%\bin;C:\Later' 'after an update with the box unticked'
    Install-App
    Assert-UserPath 'ExpandString %USERPROFILE%\bin;C:\Later' 'after an update that asks nothing'
    Uninstall-App
    Assert-UserPath 'ExpandString %USERPROFILE%\bin;C:\Later' 'after uninstall'
    if (Test-Path 'HKCU:\Software\Bloodsnap') { throw 'Uninstall left its registry key behind' }
} finally {
    Set-UserPath $oldKind $oldPath
}
