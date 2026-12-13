<#
Windows System Monitoring & Automation
Collects CPU, memory, disk, process, and service information.
Creates timestamped CSV and HTML reports in the Reports folder.
Read-only: this script does not change system settings or stop services.
Compatible with Windows PowerShell 5.1 and PowerShell 7.
#>

$ErrorActionPreference = "Stop"

$reportDir = Join-Path $PSScriptRoot "Reports"
New-Item -ItemType Directory -Path $reportDir -Force | Out-Null

$timestamp = Get-Date -Format "yyyyMMdd_HHmmss"
$csvPath = Join-Path $reportDir "SystemHealth_$timestamp.csv"
$htmlPath = Join-Path $reportDir "SystemHealth_$timestamp.html"

Write-Host "Collecting system information..." -ForegroundColor Cyan

# CPU load (percentage)
$cpu = Get-CimInstance Win32_Processor |
    Measure-Object -Property LoadPercentage -Average |
    Select-Object -ExpandProperty Average

# Memory usage
$os = Get-CimInstance Win32_OperatingSystem
$totalMemoryGB = [math]::Round($os.TotalVisibleMemorySize / 1MB, 2)
$freeMemoryGB = [math]::Round($os.FreePhysicalMemory / 1MB, 2)
$usedMemoryGB = [math]::Round($totalMemoryGB - $freeMemoryGB, 2)
$memoryUsedPercent = if ($totalMemoryGB -gt 0) {
    [math]::Round(($usedMemoryGB / $totalMemoryGB) * 100, 1)
} else { 0 }

# Fixed disks
$disks = Get-CimInstance Win32_LogicalDisk -Filter "DriveType=3" |
    ForEach-Object {
        $sizeGB = [math]::Round($_.Size / 1GB, 2)
        $freeGB = [math]::Round($_.FreeSpace / 1GB, 2)
        [pscustomobject]@{
            Drive = $_.DeviceID
            SizeGB = $sizeGB
            FreeGB = $freeGB
            UsedPercent = if ($_.Size -gt 0) {
                [math]::Round((($_.Size - $_.FreeSpace) / $_.Size) * 100, 1)
            } else { 0 }
        }
    }

# Top 10 processes by working-set memory
$topProcesses = Get-Process |
    Sort-Object -Property WorkingSet64 -Descending |
    Select-Object -First 10 |
    Select-Object ProcessName, Id,
        @{Name="MemoryMB"; Expression={[math]::Round($_.WorkingSet64 / 1MB, 1)}}

# Services that are configured to start automatically but are not running
$stoppedAutoServices = Get-CimInstance Win32_Service |
    Where-Object { $_.StartMode -eq "Auto" -and $_.State -ne "Running" } |
    Select-Object Name, DisplayName, State, StartMode

$summary = [pscustomobject]@{
    ComputerName = $env:COMPUTERNAME
    GeneratedAt = Get-Date
    CPUUsagePercent = $cpu
    TotalMemoryGB = $totalMemoryGB
    UsedMemoryGB = $usedMemoryGB
    FreeMemoryGB = $freeMemoryGB
    MemoryUsedPercent = $memoryUsedPercent
}

$summary | Export-Csv -Path $csvPath -NoTypeInformation -Encoding UTF8

$summaryHtml = $summary | ConvertTo-Html -Fragment -PreContent "<h2>System Summary</h2>"
$diskHtml = $disks | ConvertTo-Html -Fragment -PreContent "<h2>Disk Usage</h2>"
$processHtml = $topProcesses | ConvertTo-Html -Fragment -PreContent "<h2>Top 10 Processes by Memory</h2>"
$serviceHtml = $stoppedAutoServices | ConvertTo-Html -Fragment -PreContent "<h2>Automatic Services Not Running</h2>"

$html = @"
<html>
<head>
<meta charset="utf-8">
<title>System Health Report - $env:COMPUTERNAME</title>
<style>
body { font-family: Segoe UI, Arial; margin: 24px; color: #222; }
h1 { color: #174a7e; }
table { border-collapse: collapse; margin-bottom: 24px; width: 100%; }
th, td { border: 1px solid #ccc; padding: 8px; text-align: left; }
th { background: #eaf1f8; }
</style>
</head>
<body>
<h1>System Health Report</h1>
<p>Computer: $env:COMPUTERNAME | Generated: $(Get-Date)</p>
$summaryHtml
$diskHtml
$processHtml
$serviceHtml
</body>
</html>
"@

$html | Out-File -FilePath $htmlPath -Encoding UTF8

Write-Host "`nReport generated successfully:" -ForegroundColor Green
Write-Host "CSV:  $csvPath"
Write-Host "HTML: $htmlPath"
Write-Host "`nOpen the HTML report in your browser to review the results."
