#requires -Version 5.1
<#
.SYNOPSIS
    Sample the current session's WpnUserService host, C: and notification WAL metadata.
.EXAMPLE
    .\Measure-WpnWrites.ps1 -Samples 5 -IntervalSeconds 2 | Format-Table -AutoSize
.NOTES
    Run in the signed-in Windows user's session. No database contents are read.
    HostMiBps includes all host I/O. CMiBps includes all writers to C:.
    Neither counter measures SSD wear. An open WAL can hide metadata changes.
    Change flags are 0 or 1. Missing metadata and stale disk rates are blank.
#>
[CmdletBinding()]
param(
    [ValidateRange(1, 3600)] [int] $Samples = 5,
    [ValidateRange(1, 3600)] [int] $IntervalSeconds = 2
)

$ErrorActionPreference = 'Stop'
$session = [Diagnostics.Process]::GetCurrentProcess().SessionId
$walPath = [IO.Path]::Combine([Environment]::GetFolderPath('LocalApplicationData'),
    'Microsoft\Windows\Notifications\wpndatabase.db-wal')
$clock = [Diagnostics.Stopwatch]::StartNew()

function Read-WpnSample {
    $requested = $clock.Elapsed.TotalSeconds
    $process = Get-CimInstance -ClassName Win32_Process -Filter $processFilter -Property CreationDate, WriteTransferCount
    $seconds = $clock.Elapsed.TotalSeconds
    if ($null -eq $process.CreationDate -or $null -eq $process.WriteTransferCount) {
        throw 'Host counter unavailable.'
    }
    $disk = Get-CimInstance -ClassName Win32_PerfRawData_PerfDisk_LogicalDisk -Filter "Name = 'C:'" `
        -Property DiskWriteBytesPersec, Timestamp_PerfTime, Frequency_PerfTime
    if ($null -eq $disk.DiskWriteBytesPersec -or $null -eq $disk.Timestamp_PerfTime -or $disk.Frequency_PerfTime -le 0) {
        throw 'C: counter unavailable.'
    }
    $wal = [IO.FileInfo]::new($walPath)
    [pscustomobject]@{
        Requested = $requested
        Seconds = $seconds
        Started = $process.CreationDate
        HostBytes = $process.WriteTransferCount
        DiskBytes = $disk.DiskWriteBytesPersec
        DiskTicks = $disk.Timestamp_PerfTime
        Frequency = $disk.Frequency_PerfTime
        Length = $(if ($wal.Exists) { $wal.Length })
        LastWrite = $(if ($wal.Exists) { $wal.LastWriteTimeUtc })
    }
}

try {
    $services = Get-CimInstance -ClassName Win32_Service -Property ProcessId `
        -Filter "Name LIKE 'WpnUserService[_]%' AND State = 'Running'"
    $hosts = @(foreach ($service in $services) {
        Get-CimInstance -ClassName Win32_Process -Property ProcessId `
            -Filter "ProcessId = $($service.ProcessId) AND SessionId = $session"
    })
    if ($hosts.Count -ne 1) { throw 'Ambiguous or unavailable host.' }
    $processFilter = "ProcessId = $($hosts[0].ProcessId) AND SessionId = $session"
    $previous = Read-WpnSample
} catch {
    Write-Warning 'Need one running WpnUserService host in this session and readable Windows CIM counters.'
    return
}

for ($i = 0; $i -lt $Samples; $i++) {
    $delay = $IntervalSeconds - ($clock.Elapsed.TotalSeconds - $previous.Requested)
    if ($delay -gt 0) { Start-Sleep -Milliseconds ([int]($delay * 1000)) }
    try { $current = Read-WpnSample }
    catch {
        Write-Warning 'Sample unavailable. Check the service and Windows counters, then retry.'
        return
    }
    if ($current.Started -ne $previous.Started -or $current.HostBytes -lt $previous.HostBytes) {
        Write-Warning 'Host changed or counter reset. Start a new sample series.'
        return
    }
    $elapsed = $current.Seconds - $previous.Seconds
    $diskSeconds = ($current.DiskTicks - $previous.DiskTicks) / $current.Frequency
    $both = $null -ne $previous.Length -and $null -ne $current.Length
    [pscustomobject]@{
        IntervalS = [Math]::Round($elapsed, 3)
        HostMiBps = [Math]::Round(($current.HostBytes - $previous.HostBytes) / $elapsed / 1MB, 3)
        CMiBps = $(if ($diskSeconds -gt 0 -and $current.DiskBytes -ge $previous.DiskBytes) {
            [Math]::Round(($current.DiskBytes - $previous.DiskBytes) / $diskSeconds / 1MB, 3)
        })
        WalBytes = $current.Length
        SizeChanged = $(if ($both) { [int]($current.Length -ne $previous.Length) })
        TimeChanged = $(if ($both) { [int]($current.LastWrite -ne $previous.LastWrite) })
    }
    $previous = $current
}
