# Runs bsnap.exe on the real screen, so it only works on a machine from GitHub.
$ErrorActionPreference = 'Stop'
if ($env:GITHUB_ACTIONS -ne 'true') { throw 'This captures the screen. It only runs on a machine from GitHub' }
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
$bsnap = (Resolve-Path "$PSScriptRoot\..\bsnap.exe").Path
$out = Join-Path $env:RUNNER_TEMP 'bsnap made'
New-Item -ItemType Directory $out -Force | Out-Null
$script:failed = 0

function Invoke-Bsnap([string]$line) {
    $start = [System.Diagnostics.ProcessStartInfo]::new($bsnap, $line)
    $start.RedirectStandardOutput = $start.RedirectStandardError = $true
    $start.StandardOutputEncoding = $start.StandardErrorEncoding = [System.Text.Encoding]::UTF8
    $start.WorkingDirectory = $out
    $p = [System.Diagnostics.Process]::Start($start)
    $errors = $p.StandardError.ReadToEndAsync()
    $said = $p.StandardOutput.ReadToEnd()
    if (-not $p.WaitForExit(60000)) { $p.Kill(); throw "bsnap $line did not end" }
    [pscustomobject]@{ Code = $p.ExitCode; Said = $said; Errors = $errors.Result }
}

function Check($name, $ok, $detail) {
    "$(if ($ok) { 'ok  ' } else { 'FAIL' }) $name $detail"
    if (-not $ok) { $script:failed++ }
}

function New-Scene($title, $color, $x, $y, $w, $h) {
    $form = [System.Windows.Forms.Form]@{ Text = $title; BackColor = $color; FormBorderStyle = 'None'; StartPosition = 'Manual'; TopMost = $true; Left = $x; Top = $y; Width = $w; Height = $h }
    $form.Show()
    $form.Refresh()
    [System.Windows.Forms.Application]::DoEvents()
    Start-Sleep -Milliseconds 500
    $form
}

function Read-Pixels($file, $points) {
    $picture = [System.Drawing.Bitmap]::new($file)
    try { "$($picture.Width)x$($picture.Height) " + (($points | ForEach-Object { $picture.GetPixel($_[0], $_[1]).ToArgb().ToString('x8') }) -join ' ') } finally { $picture.Dispose() }
}

$title = "Sc$([char]0xe8)ne 1"
$scene = New-Scene $title 'Red' 200 150 400 300
$screen = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds

$r = Invoke-Bsnap 'screens'
Check 'screens lists the main screen first' ($r.Code -eq 0 -and $r.Said.StartsWith("1`t0,0,$($screen.Width),$($screen.Height)`n")) $r.Said.Trim()
$r = Invoke-Bsnap 'microphones --json'
Check 'microphones works without permission, also on a machine that has none' ($r.Code -eq 0 -and $r.Said.StartsWith('[') -and $r.Errors -eq '') "$($r.Said.Trim()) $($r.Errors)"
foreach ($line in 'windows', 'shot -o screen.png', 'record --seconds 1 -o film.mp4') {
    $r = Invoke-Bsnap $line
    Check "bsnap $line is refused until the user allows it" ($r.Code -eq 1 -and $r.Said -eq '' -and $r.Errors.StartsWith("bsnap: Captures from the command line are off.")) "$($r.Code) $($r.Errors.Trim())"
}
Check 'and nothing was written' (-not (Get-ChildItem $out))
$settings = New-Item -ItemType Directory "$env:LOCALAPPDATA\Bloodsnap" -Force
Set-Content "$settings\settings.ini" 'agent_capture=on'
$r = Invoke-Bsnap 'windows --json'
$mine = @(($r.Said | ConvertFrom-Json) | Where-Object title -EQ $title)
Check 'windows lists the test window and its place' ($mine.Count -eq 1 -and "$($mine[0].window) $($mine[0].x) $($mine[0].y) $($mine[0].width) $($mine[0].height)" -eq "$($scene.Handle) 200 150 400 300") $r.Said.Trim()
$window = $scene.Handle.ToInt64()

$r = Invoke-Bsnap 'shot -o screen.png'
Check 'shot prints only the full path' ($r.Code -eq 0 -and $r.Said -eq "$out\screen.png`n" -and $r.Errors -eq '') "$($r.Said.Trim()) $($r.Errors)"
$seen = Read-Pixels "$out\screen.png" @(@(200, 150), @(599, 449))
Check 'the picture shows the screen' ($seen -eq "$($screen.Width)x$($screen.Height) ffff0000 ffff0000") $seen
$r = Invoke-Bsnap 'shot --region 199,149,402,302 -o screen.png --json'
$seen = Read-Pixels "$out\screen.png" @(@(1, 1), @(400, 300), @(0, 0), @(401, 301))
Check 'a region replaces the file and has its exact place' ($seen -like '402x302 ffff0000 ffff0000 *' -and $seen -notlike '402x302 * * ffff0000*' -and $seen -notlike '* ffff0000') $seen
$json = $r.Said | ConvertFrom-Json
Check '--json gives its path and size' ("$($json.path) $($json.width) $($json.height)" -eq "$out\screen.png 402 302") $r.Said.Trim()

$r = Invoke-Bsnap 'shot -o C:\bsnap-root.png'
Check 'a file at the root has a plain path' ($r.Said -eq "C:\bsnap-root.png`n") "$($r.Said.Trim()) $($r.Errors)"
Remove-Item C:\bsnap-root.png -ErrorAction SilentlyContinue

$cover = New-Scene 'Cover' 'Blue' 180 130 440 340
$r = Invoke-Bsnap "shot --window $window -o window.png"
$seen = if ($r.Code -eq 0) { Read-Pixels "$out\window.png" @(@(0, 0), @(200, 150), @(399, 299)) }
Check 'a covered window comes out whole' ($seen -eq '400x300 ffff0000 ffff0000 ffff0000') "$seen $($r.Errors)"
$cover.Close()

$many = 1..4 | ForEach-Object {
    $start = [System.Diagnostics.ProcessStartInfo]::new($bsnap, 'shot')
    $start.RedirectStandardOutput = $true
    [System.Diagnostics.Process]::Start($start)
}
$paths = @($many | ForEach-Object { $_.StandardOutput.ReadToEnd().Trim() } | Sort-Object -Unique)
$sizes = @($paths | Where-Object { $_ } | ForEach-Object { (Get-Item -LiteralPath $_).Length } | Where-Object { $_ -gt 0 })
$folder = Join-Path ([Environment]::GetFolderPath('MyPictures')) 'Screenshots'
Check 'four shots at once make four files in Pictures\Screenshots' ($paths.Count -eq 4 -and $sizes.Count -eq 4 -and -not ($paths | Where-Object { (Split-Path $_) -ne $folder })) ($paths -join ', ')

$before = (Invoke-Bsnap 'windows').Said
$files = (Get-ChildItem $out | ForEach-Object { "$($_.Name) $($_.Length)" }) -join ', '
$scene.WindowState = 'Minimized'
[System.Windows.Forms.Application]::DoEvents()
$refusals = @(
    @(1, "shot --window $window -o a.png", 'minimized'),
    @(1, 'shot --screen 99 -o a.png', 'no screen 99'),
    @(1, 'shot --window 4294967295 -o a.png', 'no window'),
    @(1, 'shot --region -9000,0,10,10 -o a.png', 'one screen'),
    @(1, 'shot -o none\a.png', 'no folder'),
    @(1, 'shot -o screen.png\a.png', 'not a folder'),
    @(1, 'record --seconds 1 --microphone Nobody -o a.mp4', 'no microphone'),
    @(1, 'record --seconds 1 --microphone 99 -o a.mp4', 'no microphone 99'),
    @(2, 'record --seconds 1 --sound -o a.gif', 'GIF'),
    @(2, 'shot -o ""', '-o'),
    @(2, 'shot -o a.jpg', '.png'),
    @(2, 'record', '--seconds')
)
foreach ($c in $refusals) {
    $r = Invoke-Bsnap $c[1]
    Check "bsnap $($c[1]) is refused" ($r.Code -eq $c[0] -and $r.Said -eq '' -and $r.Errors.StartsWith('bsnap: ') -and $r.Errors.Contains($c[2])) "$($r.Code) $($r.Errors.Trim())"
}
$scene.WindowState = 'Normal'
[System.Windows.Forms.Application]::DoEvents()

# The runner's graphics driver can't convert video, so here a recording has to fail cleanly.
foreach ($kind in 'mp4', 'gif') {
    $r = Invoke-Bsnap "record --seconds 2 --window $window -o film.$kind"
    Check "a $kind recording that can't work ends with a reason" ($r.Code -eq 1 -and $r.Said -eq '' -and $r.Errors.StartsWith('bsnap: ')) "$($r.Code) $($r.Said) $($r.Errors.Trim())"
}
$after = (Get-ChildItem $out | ForEach-Object { "$($_.Name) $($_.Length)" }) -join ', '
Check 'no failure left or changed a file' ($after -eq $files) $after
Check 'no failure opened a window' ((Invoke-Bsnap 'windows').Said -eq $before)
Check 'no process is left' (-not (Get-Process bsnap -ErrorAction SilentlyContinue))
$scene.Close()
if ($script:failed) { throw "$($script:failed) checks failed" }
