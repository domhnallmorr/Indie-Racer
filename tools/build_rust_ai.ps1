# Build the required runtime library; the extension descriptor is source-controlled.
param([string]$Profile = 'release')
$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path $PSScriptRoot -Parent
$env:CARGO_HOME = Join-Path $repoRoot 'tmp/rust_ai/cargo_home'
$env:CARGO_TARGET_DIR = Join-Path $repoRoot 'tmp/rust_ai/target'
$env:TEMP = Join-Path $repoRoot 'tmp/rust_ai/temp'
$env:TMP = $env:TEMP
New-Item -ItemType Directory -Force $env:CARGO_HOME,$env:TEMP | Out-Null
$cargoArgs = @('build','--locked','--manifest-path',(Join-Path $repoRoot 'native/ai_kernels/Cargo.toml'))
if ($Profile -eq 'release') { $cargoArgs += '--release' }
elseif ($Profile -ne 'debug') { throw 'Profile must be release or debug' }
& cargo @cargoArgs
if ($LASTEXITCODE -ne 0) { throw "cargo build failed ($LASTEXITCODE)" }
$binaryDirectory = Join-Path $repoRoot 'game/ai/native/bin'
New-Item -ItemType Directory -Force $binaryDirectory | Out-Null
Copy-Item -LiteralPath (Join-Path $env:CARGO_TARGET_DIR "$Profile/indy_ai_kernels.dll") -Destination $binaryDirectory
Write-Output "Built $Profile AI kernels in $binaryDirectory"
