#requires -Version 5.1
<#
.SYNOPSIS
    Post temporary, silent Windows PowerShell notifications and sample WPN writes.
.EXAMPLE
    .\New-WpnProbe.ps1 -Count 1 -Samples 5 -IntervalSeconds 2
.EXAMPLE
    .\New-WpnProbe.ps1 -Count 11
.NOTES
    Windows PowerShell 5.1 only. This optional test changes notification history.
    Probes are visible in Notification Center and may reach notification listeners.
    The sampling budget excludes setup, the settling delay and CIM overhead.
    Only this run's tag/group pairs are removed. Expiration is a fallback.
#>
[CmdletBinding()]
param(
    [ValidateSet('1', '11')] [string] $Count = '1',
    [ValidateRange(1, 100)] [int] $Samples = 5,
    [ValidateRange(1, 100)] [int] $IntervalSeconds = 2
)

$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
$number = [int]$Count
$budget = if ($number -eq 1) { 40 } else { 100 }
$minutes = if ($number -eq 1) { 1 } else { 3 }
if ($Samples * $IntervalSeconds -gt $budget) {
    Write-Warning "Samples times IntervalSeconds must not exceed $budget seconds."
    return
}
if ($PSVersionTable.PSEdition -ne 'Desktop') {
    Write-Warning 'Use Windows PowerShell 5.1 in the signed-in user session.'
    return
}
$measure = Join-Path $PSScriptRoot 'Measure-WpnWrites.ps1'
if (-not (Test-Path -LiteralPath $measure -PathType Leaf)) {
    Write-Warning 'Place Measure-WpnWrites.ps1 next to this script.'
    return
}

# Keep each identifier within the 16-character limit, including the index.
$group = [guid]::NewGuid().ToString('N').Substring(0, 16)
$prefix = [guid]::NewGuid().ToString('N').Substring(0, 14)
$tags = @(for ($i = 1; $i -le $number; $i++) { '{0}{1:D2}' -f $prefix, $i })
$attempted = @()
$stage = 'initialization'
try {
    $app = (Get-StartApps | Where-Object { $_.Name -eq 'Windows PowerShell' } | Select-Object -First 1).AppID
    if (-not $app -or $app -notmatch 'PowerShell') {
        Write-Warning 'Windows PowerShell app identifier unavailable.'
        return
    }
    $manager = [Windows.UI.Notifications.ToastNotificationManager, Windows.UI.Notifications, ContentType=WindowsRuntime]
    $history = $manager::History
    $notifier = $manager::CreateToastNotifier($app)
    if ($null -eq $notifier.Setting -or [int]$notifier.Setting -ne 0) {
        Write-Warning 'Notifications are unavailable for Windows PowerShell. No settings were changed.'
        return
    }
    $stage = 'posting'
    foreach ($tag in $tags) {
        if ($attempted.Count -gt 0) { Start-Sleep -Milliseconds 120 }
        $xml = [Windows.Data.Xml.Dom.XmlDocument, Windows.Data.Xml.Dom.XmlDocument, ContentType=WindowsRuntime]::new()
        $xml.LoadXml('<toast><visual><binding template="ToastGeneric"><text>WPN write test</text><text>Temporary local probe.</text></binding></visual><audio silent="true"/></toast>')
        $toast = [Windows.UI.Notifications.ToastNotification, Windows.UI.Notifications, ContentType=WindowsRuntime]::new($xml)
        $toast.Tag = $tag
        $toast.Group = $group
        $toast.SuppressPopup = $true
        $toast.ExpirationTime = [DateTimeOffset]::Now.AddMinutes($minutes)
        $attempted += $tag
        $notifier.Show($toast)
    }
    Start-Sleep -Seconds 2
    $stage = 'tag verification'
    $seen = @($history.GetHistory($app) | Where-Object {
        $_.Group -ceq $group -and $_.Tag -cin $tags
    } | Select-Object -ExpandProperty Tag -Unique)
    Write-Host "Detected probes: $($seen.Count) of $number"
    if ($seen.Count -ne $number) {
        Write-Warning 'Probe count mismatch. Skipping measurement.'
        return
    }
    $stage = 'sampling'
    & $measure -Samples $Samples -IntervalSeconds $IntervalSeconds
} catch {
    Write-Warning "Probe stopped during $stage."
} finally {
    $failed = 0
    foreach ($tag in $attempted) {
        try { $history.Remove($tag, $group, $app) }
        catch { $failed++ }
    }
    if ($failed) { Write-Warning "Removal failed for $failed probe(s). Expiration remains set." }
}
