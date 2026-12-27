param(
    [string]$OutPath = (Join-Path (Resolve-Path (Join-Path $PSScriptRoot '..')).Path 'perf-out\perf-windows.json')
)

$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$distDir = Join-Path $root 'dist'
$exePath = Join-Path $root 'bloodsnap.exe'
$cliPath = Join-Path $root 'bsnap.exe'

if (-not (Test-Path -LiteralPath $exePath)) { throw "Missing $exePath (run tools/release.ps1 first)" }
if (-not (Test-Path -LiteralPath $cliPath)) { throw "Missing $cliPath (run tools/release.ps1 first)" }

$setupFile = Get-ChildItem -LiteralPath $distDir -Filter 'Bloodsnap-Setup-v*.exe' | Select-Object -First 1
$zipFile = Get-ChildItem -LiteralPath $distDir -Filter 'Bloodsnap-v*-win64.zip' | Select-Object -First 1
if (-not $setupFile) { throw "Missing Bloodsnap-Setup-v*.exe in $distDir" }
if (-not $zipFile) { throw "Missing Bloodsnap-v*-win64.zip in $distDir" }

function Get-Median([long[]]$Values) {
    $sorted = @($Values | Sort-Object)
    return [long]$sorted[[int][Math]::Floor($sorted.Count / 2)]
}

function Measure-BsnapMs([string]$Arguments, [string]$WorkDir, [int]$Runs) {
    $samples = New-Object System.Collections.Generic.List[long]
    for ($i = 0; $i -le $Runs; $i++) {
        $psi = [System.Diagnostics.ProcessStartInfo]::new($cliPath, $Arguments)
        $psi.RedirectStandardOutput = $true
        $psi.RedirectStandardError = $true
        $psi.UseShellExecute = $false
        $psi.WorkingDirectory = $WorkDir
        $sw = [System.Diagnostics.Stopwatch]::StartNew()
        $p = [System.Diagnostics.Process]::Start($psi)
        $errTask = $p.StandardError.ReadToEndAsync()
        $null = $p.StandardOutput.ReadToEnd()
        if (-not $p.WaitForExit(30000)) {
            $p.Kill()
            throw "bsnap $Arguments timed out"
        }
        $sw.Stop()
        if ($p.ExitCode -ne 0) {
            throw "bsnap $Arguments failed ($($p.ExitCode)): $($errTask.Result)"
        }
        if ($i -gt 0) {
            $samples.Add([long][Math]::Round($sw.Elapsed.TotalMilliseconds))
        }
    }
    return Get-Median $samples.ToArray()
}

Push-Location -LiteralPath $root
try {
    $env:BLOOD_NO_VERDICT_CACHE = '1'
    $perfOut = & blood test --release --tag perf --skip-tag linux --skip-tag macos --show-output 2>&1
    if ($LASTEXITCODE -ne 0) {
        $perfOut | Write-Host
        throw "blood test --tag perf failed ($LASTEXITCODE)"
    }
    $counters = @{}
    foreach ($line in $perfOut) {
        if ("$line" -match '^PERF_METRIC\s+([a-z0-9-]+)\s+(\d+)\s*$') {
            $counters[$Matches[1]] = [long]$Matches[2]
        }
    }
    foreach ($req in @('edit-pointer-move-paints', 'x11-paused-snapshots', 'win-warm-capture-us')) {
        if (-not $counters.ContainsKey($req)) {
            throw "Missing PERF_METRIC $req from blood test output"
        }
    }

    $settingsDir = Join-Path $env:LOCALAPPDATA 'Bloodsnap'
    New-Item -ItemType Directory -Path $settingsDir -Force | Out-Null
    $settingsFile = Join-Path $settingsDir 'settings.ini'
    $hadSettings = Test-Path -LiteralPath $settingsFile
    $oldSettings = if ($hadSettings) { Get-Content -LiteralPath $settingsFile -Raw } else { $null }

    $workDir = Join-Path ([System.IO.Path]::GetTempPath()) ("bloodsnap-perf-" + [guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $workDir -Force | Out-Null

    try {
        Set-Content -LiteralPath $settingsFile -Value "agent_capture=on" -Encoding ASCII

        $idleRamKb = $null
        $existingMutex = $null
        $alreadyRunning = [System.Threading.Mutex]::TryOpenExisting('BloodsnapInstance', [ref]$existingMutex)
        if ($existingMutex) { $existingMutex.Dispose() }

        if ($alreadyRunning) {
            $running = Get-Process -Name 'bloodsnap' -ErrorAction SilentlyContinue | Select-Object -First 1
            if (-not $running) { throw 'BloodsnapInstance mutex exists but process was not found' }
            $idleRamKb = [long][Math]::Round($running.WorkingSet64 / 1024.0)
        } else {
            $proc = Start-Process -FilePath $exePath -WorkingDirectory $root -PassThru
            try {
                Start-Sleep -Seconds 7
                $proc.Refresh()
                if ($proc.HasExited) {
                    throw "bloodsnap.exe exited during idle RAM check ($($proc.ExitCode))"
                }
                $idleRamKb = [long][Math]::Round($proc.WorkingSet64 / 1024.0)
            } finally {
                if ($proc -and -not $proc.HasExited) {
                    Stop-Process -Id $proc.Id -Force
                    $null = $proc.WaitForExit(3000)
                }
            }
        }

        $shotFullMs = Measure-BsnapMs "shot -o `"$workDir\full.png`"" $workDir 5
        $shotRegionMs = Measure-BsnapMs "shot --region 100,100,400,300 -o `"$workDir\region.png`"" $workDir 5
    } finally {
        if ($hadSettings) {
            Set-Content -LiteralPath $settingsFile -Value $oldSettings -NoNewline
        } else {
            Remove-Item -LiteralPath $settingsFile -ErrorAction SilentlyContinue
        }
        Remove-Item -LiteralPath $workDir -Recurse -Force -ErrorAction SilentlyContinue
    }

    $metrics = @(
        @{ id = 'win-bloodsnap-bytes'; group = 'sizes'; label = 'bloodsnap.exe size'; unit = 'bytes'; observed = [long](Get-Item -LiteralPath $exePath).Length; ceiling = [long]800000; kind = 'deterministic' },
        @{ id = 'win-bsnap-bytes'; group = 'sizes'; label = 'bsnap.exe size'; unit = 'bytes'; observed = [long](Get-Item -LiteralPath $cliPath).Length; ceiling = [long]600000; kind = 'deterministic' },
        @{ id = 'win-setup-bytes'; group = 'sizes'; label = 'Windows installer size'; unit = 'bytes'; observed = [long]$setupFile.Length; ceiling = [long]3500000; kind = 'deterministic' },
        @{ id = 'win-zip-bytes'; group = 'sizes'; label = 'Windows zip size'; unit = 'bytes'; observed = [long]$zipFile.Length; ceiling = [long]800000; kind = 'deterministic' },
        @{ id = 'edit-pointer-move-paints'; group = 'counters'; label = 'Edit pointer-move repaints (24 moves)'; unit = 'count'; observed = [long]$counters['edit-pointer-move-paints']; ceiling = [long]0; kind = 'deterministic' },
        @{ id = 'x11-paused-snapshots'; group = 'counters'; label = 'Paused X11 snapshots (20 ticks)'; unit = 'count'; observed = [long]$counters['x11-paused-snapshots']; ceiling = [long]0; kind = 'deterministic' },
        @{ id = 'win-idle-ram-kb'; group = 'runtime'; label = 'Windows idle RAM (7s working set)'; unit = 'kb'; observed = [long]$idleRamKb; ceiling = [long]2048; kind = 'timed' },
        @{ id = 'win-warm-capture-us'; group = 'runtime'; label = 'Windows warm capture (D3D frame grab)'; unit = 'us'; observed = [long]$counters['win-warm-capture-us']; ceiling = [long]50000; kind = 'timed' },
        @{ id = 'win-bsnap-shot-full-ms'; group = 'runtime'; label = 'bsnap shot full screen (Windows)'; unit = 'ms'; observed = [long]$shotFullMs; ceiling = [long]500; kind = 'timed' },
        @{ id = 'win-bsnap-shot-region-ms'; group = 'runtime'; label = 'bsnap shot 400x300 region (Windows)'; unit = 'ms'; observed = [long]$shotRegionMs; ceiling = [long]500; kind = 'timed' }
    )

    $payload = [ordered]@{
        schemaVersion = 1
        platform = 'windows'
        metrics = $metrics
    }

    $outDir = Split-Path -Parent $OutPath
    if ($outDir) { New-Item -ItemType Directory -Path $outDir -Force | Out-Null }
    $json = $payload | ConvertTo-Json -Depth 5
    [System.IO.File]::WriteAllText($OutPath, $json + "`n", [System.Text.UTF8Encoding]::new($false))
    Write-Host "Wrote Windows perf report to $OutPath"
    Write-Host $json
} finally {
    Pop-Location
}
