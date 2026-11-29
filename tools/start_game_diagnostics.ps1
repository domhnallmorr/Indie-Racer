param(
    [string]$GamePath = (Join-Path $PSScriptRoot '../../indie_racer_export/indie_racer.exe'),
    [string[]]$GameArguments = @(),
    [switch]$SourceProject,
    [switch]$Vulkan,
    [string]$OutputDirectory = (Join-Path $PSScriptRoot '../tmp/machine_diagnostics'),
    [ValidateRange(1,60)][int]$IntervalSeconds = 5,
    [ValidateRange(0,300)][int]$AfterExitSeconds = 30,
    [switch]$SampleOnly,
    [ValidateRange(0,2147483647)][int]$AttachProcessId = 0,
    [ValidateRange(0,100000)][int]$SampleCount = 0
)
# Read-only machine sampling, separate from Godot's main/render thread.
# Closing this monitor does not terminate the game or change system settings.
$ErrorActionPreference = 'Stop'
if (-not $SampleOnly -and $AttachProcessId -eq 0) {
    $GamePath = (Resolve-Path -LiteralPath $GamePath).Path
    if ([IO.Path]::GetExtension($GamePath) -ne '.exe') { throw 'GamePath must be an executable.' }
    if ($SourceProject) {
        $projectDirectory = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
        $GameArguments = @('--path', ('"{0}"' -f $projectDirectory)) + $GameArguments
    }
    if ($Vulkan) {
        $GameArguments = @('--rendering-method', 'mobile', '--rendering-driver', 'vulkan') + $GameArguments
    }
}
if (-not ('RacerDiagnostics.Native' -as [type])) {
    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
namespace RacerDiagnostics {
    [StructLayout(LayoutKind.Sequential)]
    public class MemoryStatus {
        public uint Length = (uint)Marshal.SizeOf(typeof(MemoryStatus));
        public uint Load;
        public ulong TotalPhysical, AvailablePhysical, TotalPageFile, AvailablePageFile;
        public ulong TotalVirtual, AvailableVirtual, AvailableExtendedVirtual;
    }
    public static class Native {
        [DllImport("kernel32.dll", SetLastError=true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        public static extern bool GlobalMemoryStatusEx([In, Out] MemoryStatus status);
        [DllImport("kernel32.dll", SetLastError=true)]
        [return: MarshalAs(UnmanagedType.Bool)]
        public static extern bool GetSystemTimes(out ulong idle, out ulong kernel, out ulong user);
    }
}
'@
}

$gpuCommand = Get-Command nvidia-smi.exe -ErrorAction SilentlyContinue
$gpuFields = 'timestamp,index,memory.used,memory.total,utilization.gpu,utilization.memory,temperature.gpu,clocks.gr,clocks.mem,pstate,power.draw,clocks_throttle_reasons.active'
function Read-Gpu {
    if ($null -eq $gpuCommand) { return @{ error = 'nvidia-smi unavailable' } }
    $query = New-Object Diagnostics.Process
    $query.StartInfo.FileName = $gpuCommand.Source
    $query.StartInfo.Arguments = "--query-gpu=$gpuFields --format=csv,noheader,nounits"
    $query.StartInfo.UseShellExecute = $false
    $query.StartInfo.CreateNoWindow = $true
    $query.StartInfo.RedirectStandardOutput = $true
    $query.StartInfo.RedirectStandardError = $true
    try {
        [void]$query.Start()
        # A driver problem must not leave the independent recorder waiting forever.
        if (-not $query.WaitForExit(1500)) {
            $query.Kill()
            return @{ error = 'nvidia-smi timed out after 1500 ms' }
        }
        if ($query.ExitCode -ne 0) { return @{ error = $query.StandardError.ReadToEnd().Trim() } }
        return @{ rows = @($query.StandardOutput.ReadToEnd().Trim() -split '\r?\n') }
    } catch {
        return @{ error = $_.Exception.Message }
    } finally {
        $query.Dispose()
    }
}

[void][IO.Directory]::CreateDirectory($OutputDirectory)
$OutputDirectory = (Resolve-Path -LiteralPath $OutputDirectory).Path
$logPath = Join-Path $OutputDirectory ('machine_' + (Get-Date -Format 'yyyy-MM-ddTHH-mm-ss') + '_' + $PID + '.jsonl')
$writer = $null
function Write-Record($record) { $writer.WriteLine(($record | ConvertTo-Json -Depth 6 -Compress)) }
$game = $null
$clock = [Diagnostics.Stopwatch]::StartNew()
$lastTotal = $null
$lastIdle = $null
$lastCpu = $null
$lastSampleSeconds = 0.0
$exitAt = $null
$count = 0
$monitorMutex = $null
$ownsMutex = $false
try {
    if ($AttachProcessId -gt 0) {
        $game = Get-Process -Id $AttachProcessId -ErrorAction SilentlyContinue
        if ($null -eq $game) { return }
        # Retain a handle to this process, rather than following a reused PID.
        $null = $game.Handle
        $GamePath = $game.Path
    } elseif (-not $SampleOnly) {
        $launch = @{ FilePath = $GamePath; WorkingDirectory = [IO.Path]::GetDirectoryName($GamePath); PassThru = $true; WindowStyle = 'Hidden' }
        if ($GameArguments.Count -gt 0) { $launch.ArgumentList = $GameArguments }
        $game = Start-Process @launch
    }
    if ($null -ne $game) {
        $monitorMutex = New-Object Threading.Mutex($false, ('Local\OvalRacerDiagnostics_' + $game.Id))
        try { $ownsMutex = $monitorMutex.WaitOne(0) }
        catch [Threading.AbandonedMutexException] { $ownsMutex = $true }
        if (-not $ownsMutex) { return }
    }
    $writer = New-Object IO.StreamWriter($logPath, $false, (New-Object Text.UTF8Encoding($false)))
    $writer.AutoFlush = $true
    Write-Record @{ event='start'; utc=[DateTime]::UtcNow.ToString('o'); game_path=$GamePath; game_pid=$(if ($game) { $game.Id } else { $null }); interval_seconds=$IntervalSeconds; after_exit_seconds=$AfterExitSeconds; logical_processors=[Environment]::ProcessorCount; gpu_csv_fields=$gpuFields; gpu_units='memory MiB; utilization percent; temperature C; clocks MHz; power W; throttle reasons bitmask' }
    Write-Host "Diagnostics: $logPath"
    Write-Host 'Play normally. Keep this recorder open; it stops 30 seconds after game exit by default.'
    while ($true) {
        $now = $clock.Elapsed.TotalSeconds
        $record = @{ event='sample'; utc=[DateTime]::UtcNow.ToString('o'); elapsed_s=[math]::Round($now,3); game_running=$false }
        [uint64]$idleTicks=0; [uint64]$kernelTicks=0; [uint64]$userTicks=0
        if ([RacerDiagnostics.Native]::GetSystemTimes([ref]$idleTicks,[ref]$kernelTicks,[ref]$userTicks)) {
            $total = $kernelTicks + $userTicks
            if ($null -ne $lastTotal -and $total -gt $lastTotal) {
                $record.system_cpu_percent = [math]::Round(100*(1-($idleTicks-$lastIdle)/($total-$lastTotal)),2)
            }
            $lastTotal=$total; $lastIdle=$idleTicks
        }
        $memory = New-Object RacerDiagnostics.MemoryStatus
        if ([RacerDiagnostics.Native]::GlobalMemoryStatusEx($memory)) {
            $record.physical_total_bytes=$memory.TotalPhysical
            $record.physical_available_bytes=$memory.AvailablePhysical
            $record.commit_limit_bytes=$memory.TotalPageFile
            $record.commit_available_bytes=$memory.AvailablePageFile
        }
        if ($null -ne $game) {
            $game.Refresh()
            if (-not $game.HasExited) {
                try {
                    $record.game_running=$true
                    $record.game_working_set_bytes=$game.WorkingSet64
                    $record.game_private_bytes=$game.PrivateMemorySize64
                    $cpu = $game.TotalProcessorTime.TotalSeconds
                    if ($null -ne $lastCpu -and $now -gt $lastSampleSeconds) {
                        # 100% means one logical CPU fully occupied, not the entire PC.
                        $record.game_cpu_one_core_percent=[math]::Round(100*($cpu-$lastCpu)/($now-$lastSampleSeconds),2)
                    }
                    $lastCpu=$cpu
                } catch { $record.game_sample_error=$_.Exception.Message }
            } elseif ($null -eq $exitAt) {
                $exitAt=$now
                Write-Record @{ event='game_exit'; utc=[DateTime]::UtcNow.ToString('o'); exit_code=$game.ExitCode }
            }
        }
        $record.gpu = Read-Gpu
        Write-Record $record
        $lastSampleSeconds=$now
        $count++
        if (($SampleCount -gt 0 -and $count -ge $SampleCount) -or ($null -ne $exitAt -and $now-$exitAt -ge $AfterExitSeconds)) { break }
        $delay = [math]::Max(0, ($now+$IntervalSeconds-$clock.Elapsed.TotalSeconds)*1000)
        if ($delay -gt 0) { Start-Sleep -Milliseconds ([int]$delay) }
    }
    Write-Record @{ event='monitor_exit'; utc=[DateTime]::UtcNow.ToString('o'); samples=$count }
} finally {
    if ($null -ne $writer) { $writer.Dispose() }
    if ($ownsMutex) { $monitorMutex.ReleaseMutex() }
    if ($null -ne $monitorMutex) { $monitorMutex.Dispose() }
    if ($null -ne $game) { $game.Dispose() }
}
