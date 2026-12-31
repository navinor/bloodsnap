# Puts the reader, the engine and the models into the download, and prints the hash for src\paddle.blood.
param(
    [Parameter(Mandatory)] [string] $Models,
    [Parameter(Mandatory)] [string] $Engine,
    [Parameter(Mandatory)] [string] $EngineSource
)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$name = 'paddleocr-1'
$stage = Join-Path $root ".build\$name"
$zip = Join-Path $root "dist\$name-win64.zip"
New-Item -ItemType Directory -Force -Path $stage, (Join-Path $root 'dist') | Out-Null

Push-Location -LiteralPath $root
try {
    blood build ocr.main --release --opt 3 -o (Join-Path $stage 'reader.exe')
    if ($LASTEXITCODE -ne 0) { throw 'Building the reader failed' }
} finally { Pop-Location }
Copy-Item -LiteralPath (Join-Path $Models 'PP-OCRv6_det_small.ort') -Destination (Join-Path $stage 'finder.ort') -Force
Copy-Item -LiteralPath (Join-Path $Models 'PP-OCRv6_rec_small.ort') -Destination (Join-Path $stage 'reader.ort') -Force
Copy-Item -LiteralPath $Engine -Destination (Join-Path $stage 'onnxruntime.dll') -Force
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'LICENSES.txt') -Destination $stage -Force
Copy-Item -LiteralPath (Join-Path $EngineSource 'LICENSE') -Destination (Join-Path $stage 'onnxruntime-LICENSE.txt') -Force
Copy-Item -LiteralPath (Join-Path $EngineSource 'ThirdPartyNotices.txt') -Destination (Join-Path $stage 'onnxruntime-notices.txt') -Force

Compress-Archive -Path (Join-Path $stage '*') -DestinationPath $zip -CompressionLevel Optimal -Force
Get-Item -LiteralPath $zip | Select-Object Name, Length
(Get-FileHash -LiteralPath $zip -Algorithm SHA512).Hash.ToLowerInvariant()
