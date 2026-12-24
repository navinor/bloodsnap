$ErrorActionPreference = 'Stop'
$oldLink = $env:_LINK_
$oldCompiler = $env:BLOOD_CC
Push-Location -LiteralPath (Join-Path $PSScriptRoot '..')
try {
    if (-not $env:BLOOD_CC) { $env:BLOOD_CC = [Environment]::GetEnvironmentVariable('BLOOD_CC', 'User') }
    $rc = if ($env:BLOOD_CC) { Join-Path (Split-Path $env:BLOOD_CC) 'llvm-rc.exe' } else { 'llvm-rc.exe' }
    New-Item -ItemType Directory -Path .build -Force | Out-Null
    & $rc /no-preprocess /fo .build\bloodshot.res assets\bloodshot.rc
    if ($LASTEXITCODE -ne 0) { throw 'Icon compilation failed' }
    $env:_LINK_ = '/SUBSYSTEM:WINDOWS /ENTRY:mainCRTStartup .build\bloodshot.res'
    blood build bloodshot.main --release -o bloodshot.exe
    if ($LASTEXITCODE -ne 0) { throw 'Bloodshot build failed' }
    Copy-Item -LiteralPath bloodshot.exe -Destination bshot.exe
} finally {
    $env:BLOOD_CC = $oldCompiler
    $env:_LINK_ = $oldLink
    Pop-Location
}
