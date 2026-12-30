$ErrorActionPreference = 'Stop'
$oldLink = $env:_LINK_
$oldCompiler = $env:BLOOD_CC
Push-Location -LiteralPath (Join-Path $PSScriptRoot '..')
try {
    if (-not $env:BLOOD_CC) { $env:BLOOD_CC = [Environment]::GetEnvironmentVariable('BLOOD_CC', 'User') }
    $rc = if ($env:BLOOD_CC) { Join-Path (Split-Path $env:BLOOD_CC) 'llvm-rc.exe' } else { 'llvm-rc.exe' }
    New-Item -ItemType Directory -Path .build -Force | Out-Null
    $Version = & .\tools\version.ps1
    $resources = (Get-Content -Raw assets\bloodsnap.rc).Replace('0.0.0.0', "$Version.0").Replace('0,0,0,0', $Version.Replace('.', ',') + ',0')
    foreach ($program in 'bloodsnap', 'bsnap') {
        $own = if ($program -eq 'bsnap') { ($resources -replace '(?m)^101 ICON.*$', '').Replace('bloodsnap', 'bsnap') } else { $resources }
        Set-Content -LiteralPath ".build\$program.rc" -Value $own -Encoding ascii
        & $rc /no-preprocess /fo ".build\$program.res" ".build\$program.rc"
        if ($LASTEXITCODE -ne 0) { throw "Compiling the resources of $program failed" }
        $env:_LINK_ = "/FORCE:MULTIPLERES .build\$program.res delayimp.lib /DELAYLOAD:MFPlat.DLL /DELAYLOAD:MFReadWrite.dll /DELAYLOAD:MMDevAPI.dll"
        if ($program -eq 'bloodsnap') { $env:_LINK_ += ' /SUBSYSTEM:WINDOWS /ENTRY:mainCRTStartup' }
        blood build "$program.main" --release --opt z --lto full -o "$program.exe"
        if ($LASTEXITCODE -ne 0) { throw "Building $program failed" }
    }
} finally {
    $env:BLOOD_CC = $oldCompiler
    $env:_LINK_ = $oldLink
    Pop-Location
}
