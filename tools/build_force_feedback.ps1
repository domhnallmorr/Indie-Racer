# Optional Windows wheel output, separate from the required AI extension.
param([string]$Profile = 'release')
$ErrorActionPreference = 'Stop'
if ($Profile -notin @('release','debug')) { throw 'Profile must be release or debug' }
$repoRoot = Split-Path $PSScriptRoot -Parent
$vswherePath = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio/Installer/vswhere.exe'
$vsRoot = & $vswherePath -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
if (-not $vsRoot) { throw 'Install Visual Studio C++ build tools and Windows SDK' }
$msvcRoot = Get-ChildItem (Join-Path $vsRoot 'VC/Tools/MSVC') -Directory | Sort-Object Name -Descending | Select-Object -First 1 -ExpandProperty FullName
$sdkRoot = Join-Path ${env:ProgramFiles(x86)} 'Windows Kits/10'
$sdkVersion = Get-ChildItem (Join-Path $sdkRoot 'Include') -Directory | Sort-Object Name -Descending | Select-Object -First 1 -ExpandProperty Name
$buildRoot = Join-Path $repoRoot 'tmp/force_feedback'
New-Item -ItemType Directory -Force $buildRoot | Out-Null
$compiler = Join-Path $msvcRoot 'bin/Hostx64/x64/cl.exe'
$librarian = Join-Path $msvcRoot 'bin/Hostx64/x64/lib.exe'
$includes = @((Join-Path $msvcRoot 'include'))
foreach ($folder in @('ucrt','shared','um')) { $includes += Join-Path $sdkRoot "Include/$sdkVersion/$folder" }
$compileArgs = @('/nologo','/c','/std:c++17','/O2','/MD','/EHsc','/W4')
foreach ($include in $includes) { $compileArgs += "/I$include" }
$objectPath = Join-Path $buildRoot 'directinput.obj'
& $compiler @compileArgs "/Fo$objectPath" (Join-Path $repoRoot 'native/ffb/directinput.cpp')
if ($LASTEXITCODE -ne 0) { throw 'DirectInput bridge compilation failed' }
& $librarian /nologo "/OUT:$(Join-Path $buildRoot 'indy_directinput.lib')" $objectPath
if ($LASTEXITCODE -ne 0) { throw 'DirectInput library build failed' }
# Reuse the existing pinned godot-rust cache and target artifacts.
$env:CARGO_HOME = Join-Path $repoRoot 'tmp/rust_ai/cargo_home'
$env:CARGO_TARGET_DIR = Join-Path $repoRoot 'tmp/rust_ai/target'
$env:INDY_FFB_LIB_DIR = $buildRoot
$env:LIB = "$msvcRoot/lib/x64;$sdkRoot/Lib/$sdkVersion/um/x64;$sdkRoot/Lib/$sdkVersion/ucrt/x64;$env:LIB"
$cargoArgs = @('build','--locked','--manifest-path',(Join-Path $repoRoot 'native/ffb/Cargo.toml'))
if ($Profile -eq 'release') { $cargoArgs += '--release' }
& cargo @cargoArgs
if ($LASTEXITCODE -ne 0) { throw 'Force-feedback extension build failed' }
$binaryDirectory = Join-Path $repoRoot 'game/input/native/bin'
New-Item -ItemType Directory -Force $binaryDirectory | Out-Null
Copy-Item -LiteralPath (Join-Path $env:CARGO_TARGET_DIR "$Profile/indy_force_feedback.dll") -Destination $binaryDirectory
Write-Output "Built force feedback in $binaryDirectory"
