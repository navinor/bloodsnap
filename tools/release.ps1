param(
    [Parameter(Mandatory)]
    [ValidatePattern('^\d+\.\d+\.\d+$')]
    [string]$Version
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$buildDir = Join-Path $root '.build'
$distDir = Join-Path $root 'dist'
$exePath = Join-Path $root 'bloodsnap.exe'
$readmePath = Join-Path $root 'README.md'
$licensePath = Join-Path $root 'LICENSE'
$zipName = "Bloodsnap-v$Version-win64.zip"
$zipPath = Join-Path $distDir $zipName
$setupName = "Bloodsnap-Setup-v$Version.exe"
$setupPath = Join-Path $distDir $setupName
$iscc = "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe"
$sumsPath = Join-Path $distDir 'SHA256SUMS.txt'

Push-Location -LiteralPath $root
try {
    if (-not (Test-Path -LiteralPath $iscc)) { throw 'Inno Setup 6 is required: winget install JRSoftware.InnoSetup' }

    Write-Host 'Building bloodsnap.exe...'
    & (Join-Path $PSScriptRoot 'build.ps1') -Version $Version
    if ($LASTEXITCODE -ne 0) { throw "tools\build.ps1 failed with exit code $LASTEXITCODE" }

    if (-not (Test-Path -LiteralPath $exePath)) {
        throw "Expected binary not found at $exePath"
    }

    Write-Host 'Verifying idle startup...'
    $existingMutex = $null
    $alreadyRunning = [System.Threading.Mutex]::TryOpenExisting('BloodsnapInstance', [ref]$existingMutex)
    if ($existingMutex) { $existingMutex.Dispose() }

    $proc = Start-Process -FilePath $exePath -WorkingDirectory $root -PassThru
    try {
        if ($alreadyRunning) {
            if (-not $proc.WaitForExit(3000)) {
                throw 'bloodsnap.exe did not exit cleanly when another Bloodsnap instance was already running'
            }
            if ($proc.ExitCode -ne 0) {
                throw "bloodsnap.exe failed startup check (exit code $($proc.ExitCode))"
            }
            Write-Warning 'Another Bloodsnap instance is running; verified clean launch (exit 0) instead of 2-second idle stay-alive.'
        } else {
            Start-Sleep -Seconds 2
            $proc.Refresh()
            if ($proc.HasExited) {
                throw "bloodsnap.exe exited early during idle startup check (exit code $($proc.ExitCode))"
            }
        }
    } finally {
        if ($proc -and -not $proc.HasExited) {
            Stop-Process -Id $proc.Id -Force
            $null = $proc.WaitForExit(3000)
        }
    }

    New-Item -ItemType Directory -Path $distDir -Force | Out-Null
    if (Test-Path -LiteralPath $zipPath) {
        Remove-Item -LiteralPath $zipPath -Force
    }

    Write-Host "Staging $zipName..."
    Compress-Archive -LiteralPath @($exePath, $readmePath, $licensePath) -DestinationPath $zipPath -Force

    Write-Host "Building $setupName..."
    & $iscc /Qp "/DVersion=$Version" (Join-Path $PSScriptRoot 'installer.iss')
    if ($LASTEXITCODE -ne 0) { throw "Inno Setup failed with exit code $LASTEXITCODE" }

    $setupHash = (Get-FileHash -LiteralPath $setupPath -Algorithm SHA256).Hash.ToLowerInvariant()
    $zipHash = (Get-FileHash -LiteralPath $zipPath -Algorithm SHA256).Hash.ToLowerInvariant()
    $sumsContent = "$setupHash  $setupName`n$zipHash  $zipName`n"
    [System.IO.File]::WriteAllText($sumsPath, $sumsContent, (New-Object System.Text.UTF8Encoding($false)))

    Write-Host "Release staged in $distDir"
    Write-Host "  $zipName ($zipHash)"
    Write-Host "  $setupName ($setupHash)"
} finally {
    if (Test-Path -LiteralPath $buildDir) {
        Remove-Item -LiteralPath $buildDir -Recurse -Force
    }
    Pop-Location
}
