param(
    [ValidatePattern('^\d+\.\d+\.\d+$')]
    [string]$Version = '0.0.0'
)

$ErrorActionPreference = 'Stop'
$oldLink = $env:_LINK_
$oldCompiler = $env:BLOOD_CC
Push-Location -LiteralPath (Join-Path $PSScriptRoot '..')
try {
    if (-not $env:BLOOD_CC) { $env:BLOOD_CC = [Environment]::GetEnvironmentVariable('BLOOD_CC', 'User') }
    $rc = if ($env:BLOOD_CC) { Join-Path (Split-Path $env:BLOOD_CC) 'llvm-rc.exe' } else { 'llvm-rc.exe' }
    New-Item -ItemType Directory -Path .build -Force | Out-Null
    $resources = (Get-Content -Raw assets\bloodsnap.rc).Replace('0.0.0.0', "$Version.0").Replace('0,0,0,0', $Version.Replace('.', ',') + ',0')
    Set-Content -LiteralPath .build\bloodsnap.rc -Value $resources -Encoding ascii
    & $rc /no-preprocess /fo .build\bloodsnap.res .build\bloodsnap.rc
    if ($LASTEXITCODE -ne 0) { throw 'Icon compilation failed' }
    $env:_LINK_ = '/SUBSYSTEM:WINDOWS /ENTRY:mainCRTStartup /FORCE:MULTIPLERES .build\bloodsnap.res delayimp.lib /DELAYLOAD:MFPlat.DLL /DELAYLOAD:MFReadWrite.dll'
    blood build bloodsnap.main --release --opt s --lto full -o bloodsnap.exe
    if ($LASTEXITCODE -ne 0) { throw 'Bloodsnap build failed' }
} finally {
    $env:BLOOD_CC = $oldCompiler
    $env:_LINK_ = $oldLink
    Pop-Location
}
