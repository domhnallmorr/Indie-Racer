param(
    [ValidateSet('checks', 'instrument', 'render')][string]$Mode = 'checks',
    [string]$Godot = 'C:/Users/domhn/Documents/Godot_v4.7.2-stable_win64/Godot_v4.7.2-stable_win64_console.exe'
)
# Run sequentially; override.cfg is read when Godot starts, before physics setup.
$ErrorActionPreference = 'Stop'
$taskRoot = Split-Path -Parent $PSScriptRoot
Set-Location -LiteralPath $taskRoot
$taskOverride = Join-Path $taskRoot 'override.cfg'
if (Test-Path -LiteralPath $taskOverride) { throw 'Existing override.cfg must be preserved; remove it yourself before comparing engines.' }
$taskOut = Join-Path $taskRoot 'builds/jolt_review'
$taskFixtures = Join-Path $taskRoot 'tmp/jolt_review'
New-Item -ItemType Directory -Path $taskOut, $taskFixtures -Force | Out-Null
@'
extends SceneTree
func _initialize() -> void:
    print("ENGINE PROBE setting=", ProjectSettings.get_setting("physics/3d/physics_engine"))
    print("enhanced_motion_edges=", ProjectSettings.get_setting("physics/jolt_physics_3d/motion_queries/use_enhanced_internal_edge_removal", "unavailable"))
    quit()
'@ | Set-Content -LiteralPath (Join-Path $taskFixtures 'probe.gd')
foreach ($taskFixture in @(
    @('seam', 'tools/validate_texas_surface_contacts.gd'),
    @('ground', 'tools/validate_visual_grounding.gd'),
    @('merge', 'tools/validate_pit_merge_contacts.gd')
)) {
    "extends `"res://$($taskFixture[1])`"`nfunc _initialize() -> void:`n    Engine.physics_ticks_per_second = 60`n    Engine.time_scale = 1`n    super._initialize()`n" | Set-Content -LiteralPath (Join-Path $taskFixtures "$($taskFixture[0]).gd")
}
$taskRuns = if ($Mode -eq 'checks') { @('godot', 'jolt') } else { @('godot_a', 'jolt_a', 'jolt_b', 'godot_b') }
$taskStatus = @()
$taskOldAppData = $env:APPDATA
$taskCornerOutput = Join-Path $taskRoot 'builds/indy_physics_rates.json'
$taskOldCorner = if (Test-Path -LiteralPath $taskCornerOutput) { [IO.File]::ReadAllBytes($taskCornerOutput) } else { $null }
try {
    foreach ($taskRun in $taskRuns) {
        $taskEngine = if ($taskRun.StartsWith('jolt')) { 'Jolt Physics' } else { 'GodotPhysics3D' }
        "[physics]`n3d/physics_engine=`"$taskEngine`"`n" | Set-Content -LiteralPath $taskOverride
        $env:APPDATA = Join-Path $taskFixtures "userdata_$taskRun"
        & $Godot --headless --path . --script tmp/jolt_review/probe.gd *> (Join-Path $taskOut "probe_$taskRun.log")
        if ($LASTEXITCODE -ne 0) { throw "Engine probe failed for $taskEngine" }
        if ($Mode -eq 'checks') {
            $taskCases = @(
                @('car_indy', 'tools/compare_car_contact_rates.gd', '--track=indianapolis', '--hz=120'),
                @('car_texas', 'tools/compare_car_contact_rates.gd', '--track=texas', '--hz=120'),
                @('car_mile', 'tools/compare_car_contact_rates.gd', '--track=mile_oval', '--hz=120'),
                @('car_surfers', 'tools/compare_car_contact_rates.gd', '--track=surfers_paradise', '--hz=120'),
                @('wall_mile', 'tools/compare_wall_contact_rates.gd', '--track=mile_oval', '--hz=120'),
                @('bank_texas', 'tools/validate_texas_banking.gd'),
                @('corner_indy', 'tools/compare_indy_physics_rates.gd'),
                @('seam_texas', 'tmp/jolt_review/seam.gd'),
                @('ground_mile', 'tmp/jolt_review/ground.gd'),
                @('merge_michigan', 'tmp/jolt_review/merge.gd')
            )
            foreach ($taskCase in $taskCases) {
                $taskArgs = @('--headless', '--path', '.', '--fixed-fps', '240', '--quit-after', '6000', '--script', $taskCase[1], '--')
                if ($taskCase.Count -gt 2) { $taskArgs += $taskCase[2..($taskCase.Count-1)] }
                & $Godot @taskArgs *> (Join-Path $taskOut "$($taskCase[0])_$taskRun.log")
                $taskStatus += [pscustomobject]@{ engine=$taskEngine; case=$taskCase[0]; exit=$LASTEXITCODE }
                Write-Output "$taskRun $($taskCase[0]) exit=$LASTEXITCODE"
                if ($taskCase[0] -eq 'corner_indy' -and $LASTEXITCODE -eq 0) {
                    Copy-Item -LiteralPath $taskCornerOutput -Destination (Join-Path $taskOut "corner_$taskRun.json")
                }
            }
        } else {
            $taskArgs = @('--path', '.', '--fullscreen', '--resolution', '1920x1080', 'res://tools/profile_indy_practice.tscn', '--', '--hz=120', '--seconds=20', '--warmup=10', '--moving-player', "--output=$taskOut/${Mode}_$taskRun.json")
            if ($Mode -eq 'instrument') { $taskArgs = @('--headless', '--fixed-fps', '240') + $taskArgs + @('--instrument') }
            & $Godot @taskArgs *> (Join-Path $taskOut "${Mode}_$taskRun.log")
            $taskStatus += [pscustomobject]@{ engine=$taskEngine; case=$taskRun; exit=$LASTEXITCODE }
            Write-Output "$Mode $taskRun exit=$LASTEXITCODE"
            if ($LASTEXITCODE -ne 0) { throw "Profile failed: $taskRun" }
        }
    }
} finally {
    if (Test-Path -LiteralPath $taskOverride) { Remove-Item -LiteralPath $taskOverride }
    $env:APPDATA = $taskOldAppData
    if ($Mode -eq 'checks' -and $null -ne $taskOldCorner) { [IO.File]::WriteAllBytes($taskCornerOutput, $taskOldCorner) }
    $taskStatus | ConvertTo-Json | Set-Content -LiteralPath (Join-Path $taskOut "${Mode}_status.json")
}
# The Texas seam fixture has two documented stale assertions on both engines.
# Read the retained logs as well as exit codes before judging compatibility.
