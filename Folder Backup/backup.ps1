<#
.SYNOPSIS
    Folder Backup - zips a folder into a timestamped archive and deletes old backups.

.DESCRIPTION
    1. Compresses the source folder into  <FolderName>_yyyyMMdd_HHmmss.zip
    2. Opens the zip to check that every file made it in.
    3. Deletes backups of that folder older than -KeepDays, but always keeps
       the newest -MinimumKeep backups so you are never left with nothing.
    4. Writes every step to a log file.

    Run it without -Source to try it on a demo folder. The demo also creates
    some fake "old" backups so you can see the clean-up working.

    Concepts shown:
      - Compress-Archive
      - [System.IO.Compression.ZipFile] from .NET to inspect a zip
      - date maths: (Get-Date).AddDays(), [datetime]::ParseExact()
      - reading a date back out of a file name with a regex
      - SupportsShouldProcess (-WhatIf) on a script that deletes files
      - a small reusable logging function
      - Sort-Object + Select-Object -Skip to keep the newest N items

.PARAMETER Source
    The folder to back up. If left out, a demo folder is created and used.

.PARAMETER Destination
    Where to save the zip files. Defaults to a 'backups' folder next to the script.

.PARAMETER KeepDays
    Backups older than this many days are deleted.

.PARAMETER MinimumKeep
    Always keep at least this many of the newest backups, whatever their age.

.EXAMPLE
    .\backup.ps1
.EXAMPLE
    .\backup.ps1 -Source "$HOME\Documents\Projects" -Destination D:\Backups -KeepDays 30
.EXAMPLE
    .\backup.ps1 -WhatIf
    Shows which old backups would be deleted, without deleting them or creating a new one.
#>

[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [string]$Source,
    # Windows PowerShell 5.1 quirk: in a [CmdletBinding()] script, $PSScriptRoot is still EMPTY
    # while param() defaults are worked out. So the default is filled in below the param block.
    [string]$Destination,
    [ValidateRange(1, 3650)]
    [int]$KeepDays = 7,
    [ValidateRange(1, 100)]
    [int]$MinimumKeep = 2
)

# By now $PSScriptRoot is set, so we can use it for the default destination.
if (-not $Destination) { $Destination = Join-Path $PSScriptRoot 'backups' }

# Stop on any error inside a try block, so failures are never silently ignored.
$ErrorActionPreference = 'Stop'
$LogFile = Join-Path $PSScriptRoot 'backup.log'

# Write-Log prints a message and also saves it to the log file with a timestamp.
function Write-Log {
    param(
        [string]$Message,
        [ValidateSet('INFO', 'OK', 'WARN', 'ERROR')]
        [string]$Level = 'INFO'
    )
    $line = '{0:yyyy-MM-dd HH:mm:ss} [{1}] {2}' -f (Get-Date), $Level, $Message
    # A hashtable used as a lookup to pick the colour for each level.
    $colors = @{ INFO = 'Gray'; OK = 'Green'; WARN = 'Yellow'; ERROR = 'Red' }
    Write-Host $line -ForegroundColor $colors[$Level]
    # Add-Content appends a line to the end of the file. -WhatIf:$false: always log, even in preview.
    Add-Content -Path $LogFile -Value $line -WhatIf:$false
}

# New-DemoSource creates a small folder to back up, plus fake old backups to clean up.
function New-DemoSource {
    $demo = Join-Path $PSScriptRoot 'demo_project'
    New-Item -Path "$demo\src" -ItemType Directory -Force -WhatIf:$false | Out-Null
    Set-Content -Path "$demo\README.md" -Value '# Demo project' -WhatIf:$false
    Set-Content -Path "$demo\src\app.ps1" -Value 'Write-Host "Hello"' -WhatIf:$false
    Set-Content -Path "$demo\src\config.json" -Value '{ "debug": false }' -WhatIf:$false

    New-Item -Path $Destination -ItemType Directory -Force -WhatIf:$false | Out-Null
    # Fake backups from 3, 10 and 30 days ago. Only their NAME matters for the age check.
    foreach ($daysAgo in 3, 10, 30) {
        # A fixed time (09:00:00) keeps the name the same every run, so fakes are not re-created.
        $stamp = (Get-Date).AddDays(-$daysAgo).ToString('yyyyMMdd') + '_090000'
        $fake = Join-Path $Destination "demo_project_$stamp.zip"
        if (-not (Test-Path $fake)) {
            Compress-Archive -Path "$demo\README.md" -DestinationPath $fake -WhatIf:$false
        }
    }
    return $demo
}

# Test-Backup opens the zip and compares its file count with the source folder.
function Test-Backup {
    param([string]$ZipPath, [int]$ExpectedFiles)
    # Load the .NET compression library (it is not loaded by default in 5.1).
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $zip = [System.IO.Compression.ZipFile]::OpenRead($ZipPath)
    try {
        # Folder entries end with a slash, so only count real files.
        $count = @($zip.Entries | Where-Object { -not $_.FullName.EndsWith('/') }).Count
        return $count -eq $ExpectedFiles
    }
    finally {
        # Always close the zip so the file is not left locked.
        $zip.Dispose()
    }
}

# ---- Main program ----
Write-Host '=== Folder Backup ===' -ForegroundColor Cyan
if (-not $Source) { $Source = New-DemoSource }

try {
    # Resolve-Path fails (and jumps to catch) if the folder does not exist.
    $Source = (Resolve-Path -LiteralPath $Source).ProviderPath
    $name = Split-Path -Path $Source -Leaf
    Write-Log "Backing up '$Source' to '$Destination' (keep $KeepDays days, at least $MinimumKeep backups)."

    if (-not (Test-Path $Destination)) {
        New-Item -Path $Destination -ItemType Directory | Out-Null
    }

    # --- Step 1: create the zip ---
    $stamp = Get-Date -Format 'yyyyMMdd_HHmmss'
    $zipPath = Join-Path $Destination "${name}_$stamp.zip"
    $files = @(Get-ChildItem -LiteralPath $Source -File -Recurse)
    $sizeMB = ($files | Measure-Object -Property Length -Sum).Sum / 1MB

    if ($PSCmdlet.ShouldProcess($zipPath, "Create backup of $($files.Count) files")) {
        # Source\* puts the folder's CONTENTS in the zip (not an extra top-level folder).
        # -Force only matters if the script runs twice in the same second (same file name).
        Compress-Archive -Path (Join-Path $Source '*') -DestinationPath $zipPath -CompressionLevel Optimal -Force
        $zipMB = (Get-Item $zipPath).Length / 1MB
        Write-Log ('Created {0} ({1} files, {2:N2} MB -> {3:N2} MB)' -f (Split-Path $zipPath -Leaf), $files.Count, $sizeMB, $zipMB) 'OK'

        # --- Step 2: verify ---
        if (Test-Backup -ZipPath $zipPath -ExpectedFiles $files.Count) {
            Write-Log 'Verified: every file is in the archive.' 'OK'
        }
        else {
            Write-Log 'Verification failed: file count does not match!' 'ERROR'
        }
    }

    # --- Step 3: clean up old backups ---
    $cutoff = (Get-Date).AddDays(-$KeepDays)
    # Only look at backups of THIS folder. -Filter is handled by the file system, so it is fast.
    # Under -WhatIf the destination folder may not exist yet, so check first.
    if (-not (Test-Path -LiteralPath $Destination)) { return }
    $backups = Get-ChildItem -LiteralPath $Destination -Filter "${name}_*.zip" | ForEach-Object {
        # Read the timestamp from the file name with a regex. \d{8}_\d{6} = 8 digits, _, 6 digits.
        if ($_.Name -match '_(?<stamp>\d{8}_\d{6})\.zip$') {
            [PSCustomObject]@{
                File    = $_
                Created = [datetime]::ParseExact($Matches.stamp, 'yyyyMMdd_HHmmss', $null)
            }
        }
    } | Sort-Object Created -Descending

    # -Skip $MinimumKeep leaves the newest backups alone; only older ones are candidates.
    $expired = @($backups | Select-Object -Skip $MinimumKeep | Where-Object { $_.Created -lt $cutoff })

    if ($expired.Count -eq 0) {
        Write-Log 'No old backups to delete.'
    }
    foreach ($old in $expired) {
        # New-TimeSpan gives the age so the log is easy to read.
        $age = (New-TimeSpan -Start $old.Created -End (Get-Date)).Days
        if ($PSCmdlet.ShouldProcess($old.File.Name, "Delete backup ($age days old)")) {
            Remove-Item -LiteralPath $old.File.FullName
            Write-Log "Deleted $($old.File.Name) ($age days old)." 'WARN'
        }
    }

    # List what is left.
    Write-Host "`nBackups in ${Destination}:"
    Get-ChildItem -LiteralPath $Destination -Filter "${name}_*.zip" | Sort-Object Name -Descending |
        ForEach-Object { Write-Host ('  {0}  {1,8:N1} KB' -f $_.Name, ($_.Length / 1KB)) }
}
catch {
    # Any failure lands here, gets logged, and the script exits with code 1
    # so a scheduled task or another script can tell that it failed.
    Write-Log "Backup failed: $($_.Exception.Message)" 'ERROR'
    exit 1
}
