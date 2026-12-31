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

$only = @("$env:PERF_ONLY" -split ' ' | Where-Object { $_ })

function Test-Wanted([string[]]$Ids) {
    return -not $only -or [bool]($Ids | Where-Object { $only -contains $_ })
}

function Get-Median([long[]]$Values) {
    $sorted = @($Values | Sort-Object)
    return [long]$sorted[[int][Math]::Floor($sorted.Count / 2)]
}

Add-Type -Namespace Bloodsnap -Name Usage -MemberDefinition @'
[StructLayout(LayoutKind.Sequential)]
public struct Memory { public uint Size; public uint Faults; public UIntPtr Peak; public UIntPtr Now; public UIntPtr A; public UIntPtr B; public UIntPtr C; public UIntPtr D; public UIntPtr E; public UIntPtr F; }
[DllImport("kernel32.dll", SetLastError = true)]
static extern bool K32GetProcessMemoryInfo(IntPtr process, out Memory memory, uint size);
public static long PeakKb(IntPtr process) {
    Memory m;
    if (!K32GetProcessMemoryInfo(process, out m, (uint)Marshal.SizeOf(typeof(Memory)))) throw new System.ComponentModel.Win32Exception();
    return (long)m.Peak.ToUInt64() / 1024;
}
'@

function Measure-Idle([System.Diagnostics.Process]$Process) {
    $cpu = $Process.TotalProcessorTime
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    Start-Sleep -Seconds 5
    $Process.Refresh()
    if ($Process.HasExited) { throw "bloodsnap.exe exited during the idle check" }
    $used = ($Process.TotalProcessorTime - $cpu).TotalMilliseconds
    return @{
        CpuPct10 = [long][Math]::Round(1000 * $used / $sw.Elapsed.TotalMilliseconds)
        RamKb = [long][Math]::Round($Process.WorkingSet64 / 1024.0)
    }
}

function Measure-Bsnap([string]$Arguments, [string]$WorkDir, [int]$Runs) {
    $samples = New-Object System.Collections.Generic.List[long]
    $peaks = New-Object System.Collections.Generic.List[long]
    for ($i = 0; $i -le $Runs; $i++) {
        $psi = [System.Diagnostics.ProcessStartInfo]::new($cliPath, $Arguments)
        $psi.RedirectStandardOutput = $true
        $psi.RedirectStandardError = $true
        $psi.UseShellExecute = $false
        $psi.WorkingDirectory = $WorkDir
        $sw = [System.Diagnostics.Stopwatch]::StartNew()
        $p = [System.Diagnostics.Process]::Start($psi)
        $handle = $p.Handle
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
            $peaks.Add([Bloodsnap.Usage]::PeakKb($handle))
        }
    }
    return @{ Ms = Get-Median $samples.ToArray(); PeakKb = Get-Median $peaks.ToArray() }
}

Push-Location -LiteralPath $root
try {
    $env:BLOOD_NO_VERDICT_CACHE = '1'
    $counters = @{}
    $required = @('edit-pointer-move-paints', 'x11-paused-snapshots', 'win-warm-capture-us', 'win-edit-paint-us', 'win-edit-paint-p95-us', 'win-edit-ram-peak-kb')
    if (Test-Wanted $required) {
        $perfOut = & blood test --release --tag perf --skip-tag linux --skip-tag macos --show-output 2>&1
        if ($LASTEXITCODE -ne 0) {
            $perfOut | Write-Host
            throw "blood test --tag perf failed ($LASTEXITCODE)"
        }
        foreach ($line in $perfOut) {
            if ("$line" -match '^PERF_METRIC\s+([a-z0-9-]+)\s+(\d+)\s*$') {
                $counters[$Matches[1]] = [long]$Matches[2]
            }
        }
        foreach ($req in $required) {
            if (-not $counters.ContainsKey($req)) {
                throw "Missing PERF_METRIC $req from blood test output"
            }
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

        $existingMutex = $null
        $alreadyRunning = [System.Threading.Mutex]::TryOpenExisting('BloodsnapInstance', [ref]$existingMutex)
        if ($existingMutex) { $existingMutex.Dispose() }

        if ($alreadyRunning) {
            $running = Get-Process -Name 'bloodsnap' -ErrorAction SilentlyContinue | Select-Object -First 1
            if (-not $running) { throw 'BloodsnapInstance mutex exists but process was not found' }
            $idle = Measure-Idle $running
        } else {
            $proc = Start-Process -FilePath $exePath -WorkingDirectory $root -PassThru
            try {
                Start-Sleep -Seconds 2
                $idle = Measure-Idle $proc
            } finally {
                if ($proc -and -not $proc.HasExited) {
                    Stop-Process -Id $proc.Id -Force
                    $null = $proc.WaitForExit(3000)
                }
            }
        }

        $shotFull = if (Test-Wanted 'win-bsnap-shot-full-ms', 'win-capture-peak-ram-kb') { Measure-Bsnap "shot -o `"$workDir\full.png`"" $workDir 5 }
        $shotRegion = if (Test-Wanted 'win-bsnap-shot-region-ms') { Measure-Bsnap "shot --region 100,100,400,300 -o `"$workDir\region.png`"" $workDir 5 }
    } finally {
        if ($hadSettings) {
            Set-Content -LiteralPath $settingsFile -Value $oldSettings -NoNewline
        } else {
            Remove-Item -LiteralPath $settingsFile -ErrorAction SilentlyContinue
        }
        Remove-Item -LiteralPath $workDir -Recurse -Force -ErrorAction SilentlyContinue
    }

    $metrics = @(
        @{ id = 'win-bloodsnap-bytes'; group = 'sizes'; label = 'bloodsnap.exe size'; unit = 'bytes'; observed = [long](Get-Item -LiteralPath $exePath).Length; ceiling = [long]1000000; kind = 'deterministic' },
        @{ id = 'win-bsnap-bytes'; group = 'sizes'; label = 'bsnap.exe size'; unit = 'bytes'; observed = [long](Get-Item -LiteralPath $cliPath).Length; ceiling = [long]600000; kind = 'deterministic' },
        @{ id = 'win-setup-bytes'; group = 'sizes'; label = 'Windows installer size'; unit = 'bytes'; observed = [long]$setupFile.Length; ceiling = [long]3500000; kind = 'deterministic' },
        @{ id = 'win-zip-bytes'; group = 'sizes'; label = 'Windows zip size'; unit = 'bytes'; observed = [long]$zipFile.Length; ceiling = [long]800000; kind = 'deterministic' },
        @{ id = 'edit-pointer-move-paints'; group = 'counters'; label = 'Edit pointer-move repaints (24 moves)'; unit = 'count'; observed = [long]$counters['edit-pointer-move-paints']; ceiling = [long]0; kind = 'deterministic' },
        @{ id = 'x11-paused-snapshots'; group = 'counters'; label = 'Paused X11 snapshots (20 ticks)'; unit = 'count'; observed = [long]$counters['x11-paused-snapshots']; ceiling = [long]0; kind = 'deterministic' },
        @{ id = 'win-idle-ram-kb'; group = 'runtime'; label = 'Windows idle RAM (7s working set)'; unit = 'kb'; observed = $idle.RamKb; ceiling = [long]2048; kind = 'timed' },
        @{ id = 'win-idle-cpu-pct10'; group = 'runtime'; label = 'Windows idle CPU (5s average)'; unit = 'pct10'; observed = $idle.CpuPct10; ceiling = [long]20; kind = 'timed' },
        @{ id = 'win-warm-capture-us'; group = 'runtime'; label = 'Windows warm capture (D3D frame grab)'; unit = 'us'; observed = [long]$counters['win-warm-capture-us']; ceiling = [long]50000; kind = 'timed' },
        @{ id = 'win-bsnap-shot-full-ms'; group = 'runtime'; label = 'bsnap shot full screen (Windows)'; unit = 'ms'; observed = $shotFull.Ms; ceiling = [long]500; kind = 'timed' },
        @{ id = 'win-bsnap-shot-region-ms'; group = 'runtime'; label = 'bsnap shot 400x300 region (Windows)'; unit = 'ms'; observed = $shotRegion.Ms; ceiling = [long]500; kind = 'timed' },
        @{ id = 'win-capture-peak-ram-kb'; group = 'runtime'; label = 'bsnap shot peak RAM (Windows)'; unit = 'kb'; observed = $shotFull.PeakKb; ceiling = [long]262144; kind = 'timed' },
        @{ id = 'win-edit-paint-us'; group = 'runtime'; label = 'Windows 1080p edit frame (median)'; unit = 'us'; observed = $counters['win-edit-paint-us']; ceiling = [long]100000; kind = 'timed' },
        @{ id = 'win-edit-paint-p95-us'; group = 'runtime'; label = 'Windows 1080p edit frame (p95)'; unit = 'us'; observed = $counters['win-edit-paint-p95-us']; ceiling = [long]200000; kind = 'timed' },
        @{ id = 'win-edit-ram-peak-kb'; group = 'runtime'; label = 'Windows edit peak RAM'; unit = 'kb'; observed = $counters['win-edit-ram-peak-kb']; ceiling = [long]262144; kind = 'timed' }
    )

    $payload = [ordered]@{
        schemaVersion = 1
        platform = 'windows'
        metrics = @($metrics | Where-Object { Test-Wanted $_.id })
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
