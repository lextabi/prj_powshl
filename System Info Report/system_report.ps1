<#
.SYNOPSIS
    System Info Report - collects hardware and OS details into an HTML report.

.DESCRIPTION
    Uses CIM (the modern way to query WMI) to gather computer, OS, CPU,
    memory, disk and network information, prints a short summary in the
    console, and builds a styled HTML report you can open in any browser.

    Concepts shown:
      - Get-CimInstance with WMI classes (Win32_OperatingSystem, Win32_LogicalDisk, ...)
      - -Filter to let Windows do the filtering (faster than Where-Object)
      - calculated properties for unit conversion (bytes -> GB)
      - [TimeSpan] maths for uptime
      - ConvertTo-Html -Fragment, -PreContent and -Head with CSS
      - a here-string @" "@ with variables inside
      - Invoke-Item to open the finished file

.PARAMETER OutFile
    Where to save the HTML report. Defaults to system_report.html next to the script.

.PARAMETER Open
    Open the report in your default browser when it is done.

.EXAMPLE
    .\system_report.ps1 -Open
#>

param(
    [string]$OutFile = (Join-Path $PSScriptRoot 'system_report.html'),
    [switch]$Open
)

Write-Host '=== System Info Report ===' -ForegroundColor Cyan
Write-Host 'Collecting information...'

# --- Collect the raw data ---
# Get-CimInstance queries Windows Management Instrumentation (WMI).
# Each Win32_ class describes one part of the system.
$os = Get-CimInstance -ClassName Win32_OperatingSystem
$computer = Get-CimInstance -ClassName Win32_ComputerSystem
# A PC can have more than one CPU, so Select-Object -First 1 keeps it simple.
$cpu = Get-CimInstance -ClassName Win32_Processor | Select-Object -First 1
# -Filter runs on the Windows side. DriveType 3 means local hard drives (not USB or DVD).
$disks = Get-CimInstance -ClassName Win32_LogicalDisk -Filter 'DriveType = 3'
# Only network adapters that have an IP address are interesting.
$adapters = Get-CimInstance -ClassName Win32_NetworkAdapterConfiguration -Filter 'IPEnabled = True'

# Subtracting two dates gives a [TimeSpan] with .Days, .Hours and .Minutes.
$uptime = (Get-Date) - $os.LastBootUpTime

# Memory from Win32_OperatingSystem is in KILObytes, so multiply by 1KB before dividing by 1GB.
$totalRamGB = [math]::Round($os.TotalVisibleMemorySize * 1KB / 1GB, 1)
$freeRamGB = [math]::Round($os.FreePhysicalMemory * 1KB / 1GB, 1)
$usedRamPct = [math]::Round((1 - $os.FreePhysicalMemory / $os.TotalVisibleMemorySize) * 100)

# --- Shape the data into tidy objects for the report ---
# [ordered] keeps the rows in the order we write them.
$overview = [PSCustomObject][ordered]@{
    'Computer name' = $env:COMPUTERNAME
    'User'          = "$env:USERDOMAIN\$env:USERNAME"
    'Manufacturer'  = $computer.Manufacturer
    'Model'         = $computer.Model
    'OS'            = $os.Caption
    'Version'       = "$($os.Version) (build $($os.BuildNumber))"
    'Installed'     = $os.InstallDate.ToString('yyyy-MM-dd')
    'Last boot'     = $os.LastBootUpTime.ToString('yyyy-MM-dd HH:mm')
    # -f with {0}d {1}h formats the TimeSpan into readable text.
    'Uptime'        = '{0}d {1}h {2}m' -f $uptime.Days, $uptime.Hours, $uptime.Minutes
    'PowerShell'    = $PSVersionTable.PSVersion.ToString()
}

$hardware = [PSCustomObject][ordered]@{
    # .Trim() removes the extra spaces some CPUs have in their name.
    'CPU'             = $cpu.Name.Trim()
    'Cores / Threads' = "$($cpu.NumberOfCores) / $($cpu.NumberOfLogicalProcessors)"
    'Max speed'       = '{0:N2} GHz' -f ($cpu.MaxClockSpeed / 1000)
    'RAM total'       = "$totalRamGB GB"
    'RAM free'        = "$freeRamGB GB ($(100 - $usedRamPct)% free)"
}

# Calculated properties convert bytes to GB and work out the percentage free.
$diskRows = $disks | Select-Object -Property @{ Name = 'Drive'; Expression = { $_.DeviceID } },
    @{ Name = 'Label'; Expression = { $_.VolumeName } },
    @{ Name = 'Size (GB)'; Expression = { [math]::Round($_.Size / 1GB, 1) } },
    @{ Name = 'Free (GB)'; Expression = { [math]::Round($_.FreeSpace / 1GB, 1) } },
    @{ Name = 'Free %'; Expression = { [math]::Round($_.FreeSpace / $_.Size * 100) } },
    # A simple health rule: under 10% free is critical, under 20% is a warning.
    @{ Name = 'Status'; Expression = {
            $pct = $_.FreeSpace / $_.Size * 100
            if ($pct -lt 10) { 'LOW' } elseif ($pct -lt 20) { 'WARN' } else { 'OK' }
        }
    }

$networkRows = $adapters | Select-Object -Property @{ Name = 'Adapter'; Expression = { $_.Description } },
    # IPAddress is an array (IPv4 and IPv6). -join shows them all on one line.
    @{ Name = 'IP addresses'; Expression = { $_.IPAddress -join ', ' } },
    @{ Name = 'Gateway'; Expression = { $_.DefaultIPGateway -join ', ' } },
    @{ Name = 'MAC'; Expression = { $_.MACAddress } }

# Get-Process lists running programs. WorkingSet64 is the memory each one uses.
$topProcesses = Get-Process | Sort-Object -Property WorkingSet64 -Descending | Select-Object -First 5 -Property Name, Id,
    @{ Name = 'Memory (MB)'; Expression = { [math]::Round($_.WorkingSet64 / 1MB) } }

# --- Console summary ---
Write-Host ''
Write-Host "Computer : $($overview.'Computer name') - $($overview.OS)"
Write-Host "CPU      : $($hardware.CPU)"
Write-Host "RAM      : $totalRamGB GB ($usedRamPct% used)"
Write-Host "Uptime   : $($overview.Uptime)"
foreach ($disk in $diskRows) {
    # Colour each drive by its status.
    $color = switch ($disk.Status) { 'LOW' { 'Red' } 'WARN' { 'Yellow' } default { 'Green' } }
    Write-Host ('Disk {0}  : {1} GB free of {2} GB ({3}%)' -f $disk.Drive, $disk.'Free (GB)', $disk.'Size (GB)', $disk.'Free %') -ForegroundColor $color
}

# --- Build the HTML ---
# CSS styles for the page. A here-string with @" "@ (double quotes) would expand variables;
# @' '@ (single quotes) keeps everything literal, which is what we want for CSS.
$css = @'
<style>
  body  { font-family: Segoe UI, Arial, sans-serif; margin: 2em; color: #222; background: #fafafa; }
  h1    { color: #0b5394; }
  h2    { color: #0b5394; border-bottom: 2px solid #0b5394; padding-bottom: 4px; margin-top: 1.6em; }
  table { border-collapse: collapse; min-width: 50%; background: #fff; }
  th, td { border: 1px solid #ccc; padding: 6px 12px; text-align: left; }
  th    { background: #0b5394; color: #fff; }
  tr:nth-child(even) { background: #f0f4f8; }
  .footer { margin-top: 2em; color: #777; font-size: 0.9em; }
</style>
'@

# ConvertTo-Html -Fragment makes just a <table>, not a whole page, so we can combine several.
# -As List shows one object as "name | value" rows instead of one wide row.
# -PreContent adds HTML (here a heading) right before the table.
$sections = @(
    $overview | ConvertTo-Html -As List -Fragment -PreContent '<h2>Overview</h2>'
    $hardware | ConvertTo-Html -As List -Fragment -PreContent '<h2>Hardware</h2>'
    $diskRows | ConvertTo-Html -Fragment -PreContent '<h2>Disks</h2>'
    $networkRows | ConvertTo-Html -Fragment -PreContent '<h2>Network</h2>'
    $topProcesses | ConvertTo-Html -Fragment -PreContent '<h2>Top 5 processes by memory</h2>'
)

# Highlight disk status cells with colours by replacing the plain text with styled HTML.
$html = ($sections -join "`n") -replace '<td>LOW</td>', '<td style="background:#f4cccc"><b>LOW</b></td>' `
                               -replace '<td>WARN</td>', '<td style="background:#fff2cc">WARN</td>' `
                               -replace '<td>OK</td>', '<td style="background:#d9ead3">OK</td>'

# A double-quoted here-string DOES expand variables like $env:COMPUTERNAME.
$body = @"
<h1>System report: $env:COMPUTERNAME</h1>
$html
<p class="footer">Generated $(Get-Date -Format 'yyyy-MM-dd HH:mm') by system_report.ps1</p>
"@

# Build the full page: -Head goes inside <head>, -Body inside <body>.
ConvertTo-Html -Title "System report - $env:COMPUTERNAME" -Head $css -Body $body |
    Set-Content -Path $OutFile -Encoding UTF8

Write-Host "`nReport saved to $OutFile" -ForegroundColor Green

# Invoke-Item opens a file with its default program (the browser, for .html).
if ($Open) { Invoke-Item -Path $OutFile }
