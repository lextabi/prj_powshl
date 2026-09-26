<#
.SYNOPSIS
    Duplicate File Finder - finds files with identical content, even if their names differ.

.DESCRIPTION
    Scans a folder (and its subfolders) and reports groups of files whose
    content is exactly the same, plus how much space the extra copies waste.

    It works in two passes to stay fast:
      1. Group files by size. Files with a unique size cannot have a duplicate.
      2. Hash only the files that share a size, and group those by hash.

    Run it without -Path to try it on a demo folder with planted duplicates.

    Concepts shown:
      - Get-ChildItem -Recurse -File
      - Get-FileHash (SHA256) to fingerprint file content
      - Group-Object and Where-Object to find groups with more than one item
      - Measure-Object -Sum for wasted space
      - Write-Progress to show a progress bar
      - Export-Csv to save the results

.PARAMETER Path
    The folder to scan. If left out, a demo folder is created and used.

.PARAMETER ExportCsv
    Optional path of a CSV file to save the duplicate list to.

.EXAMPLE
    .\duplicate_finder.ps1
.EXAMPLE
    .\duplicate_finder.ps1 -Path "$HOME\Pictures" -ExportCsv .\dupes.csv
#>

param(
    [string]$Path,
    [string]$ExportCsv
)

# Format-Size turns a byte count into KB / MB / GB text.
function Format-Size {
    param([double]$Bytes)
    # PowerShell understands KB, MB and GB as numbers: 1KB is 1024.
    if ($Bytes -ge 1GB) { return '{0:N2} GB' -f ($Bytes / 1GB) }
    if ($Bytes -ge 1MB) { return '{0:N2} MB' -f ($Bytes / 1MB) }
    if ($Bytes -ge 1KB) { return '{0:N1} KB' -f ($Bytes / 1KB) }
    return "$Bytes bytes"
}

# New-DemoFolder writes some files, including copies with different names and folders.
function New-DemoFolder {
    $demo = Join-Path $PSScriptRoot 'demo_duplicates'
    # Start fresh each time so the demo is predictable.
    if (Test-Path $demo) { Remove-Item -Path $demo -Recurse -Force }
    New-Item -Path "$demo\photos\2025" -ItemType Directory -Force | Out-Null
    New-Item -Path "$demo\backup" -ItemType Directory -Force | Out-Null

    # The same text written to several files = duplicates.
    $report = 'Quarterly report: sales up 12 percent. ' * 200
    $photo = 'FAKE-JPEG-DATA ' * 500
    Set-Content -Path "$demo\report.txt" -Value $report
    Set-Content -Path "$demo\backup\report_copy.txt" -Value $report
    Set-Content -Path "$demo\backup\report (1).txt" -Value $report
    Set-Content -Path "$demo\photos\beach.jpg" -Value $photo
    Set-Content -Path "$demo\photos\2025\IMG_0042.jpg" -Value $photo

    # Same SIZE as report.txt but different content: pass 2 proves they are NOT duplicates.
    Set-Content -Path "$demo\report_draft.txt" -Value ('Quarterly report: sales up 13 percent. ' * 200)
    # A unique file that should never show up in the results.
    Set-Content -Path "$demo\todo.txt" -Value 'buy milk'

    Write-Host "Demo folder ready: $demo" -ForegroundColor Yellow
    return $demo
}

# ---- Main program ----
Write-Host '=== Duplicate File Finder ===' -ForegroundColor Cyan
if (-not $Path) { $Path = New-DemoFolder }

if (-not (Test-Path -LiteralPath $Path -PathType Container)) {
    Write-Host "Folder not found: $Path" -ForegroundColor Red
    return
}
# Resolve-Path turns a relative path like .\photos into a full path like C:\Users\...\photos.
# .ProviderPath gives the plain file-system path.
$Path = (Resolve-Path -LiteralPath $Path).ProviderPath

# -Recurse looks inside every subfolder. SilentlyContinue skips folders we are not allowed to read.
$allFiles = @(Get-ChildItem -LiteralPath $Path -File -Recurse -ErrorAction SilentlyContinue)
Write-Host "Scanned $($allFiles.Count) file(s) in $Path"

# Pass 1: group by size and keep only sizes that appear more than once.
# Empty files are skipped: they are all "identical" but not interesting.
$sameSize = @($allFiles |
    Where-Object { $_.Length -gt 0 } |
    Group-Object -Property Length |
    Where-Object { $_.Count -gt 1 } |
    # ForEach-Object { $_.Group } unpacks each group back into its individual files.
    ForEach-Object { $_.Group })
Write-Host "Pass 1: $($sameSize.Count) file(s) share a size with another file and need hashing."

# Pass 2: hash those files.
$hashed = [System.Collections.Generic.List[object]]::new()
$done = 0
foreach ($file in $sameSize) {
    $done++
    # Write-Progress shows a progress bar at the top of the console.
    Write-Progress -Activity 'Hashing files' -Status $file.Name -PercentComplete ($done / $sameSize.Count * 100)
    try {
        # Get-FileHash reads the whole file and returns a fingerprint of its content.
        # Two files with the same SHA256 hash have the same content.
        $hash = (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256 -ErrorAction Stop).Hash
        $hashed.Add([PSCustomObject]@{ Hash = $hash; File = $file })
    }
    catch {
        Write-Host "  Skipped (cannot read): $($file.FullName)" -ForegroundColor Yellow
    }
}
# -Completed removes the progress bar.
Write-Progress -Activity 'Hashing files' -Completed

# Group by hash and keep the groups with 2 or more files: those are the duplicates.
$duplicateGroups = @($hashed | Group-Object -Property Hash | Where-Object { $_.Count -gt 1 })

if ($duplicateGroups.Count -eq 0) {
    Write-Host "`nNo duplicates found." -ForegroundColor Green
    return
}

Write-Host "`nFound $($duplicateGroups.Count) group(s) of duplicates:`n"
$rows = [System.Collections.Generic.List[object]]::new()
$wasted = 0
$groupNumber = 1

foreach ($group in $duplicateGroups) {
    # Sort each group by date so the OLDEST file is listed first (likely the original).
    $files = @($group.Group | ForEach-Object { $_.File } | Sort-Object LastWriteTime)
    $size = $files[0].Length
    # Every copy after the first one is wasted space.
    $wasted += $size * ($files.Count - 1)

    Write-Host ("Group {0}  ({1} files, {2} each, hash {3}...)" -f $groupNumber, $files.Count, (Format-Size $size), $group.Name.Substring(0, 12)) -ForegroundColor Cyan
    foreach ($f in $files) {
        # Show paths relative to the scanned folder so they are shorter to read.
        $relative = $f.FullName.Substring($Path.TrimEnd('\').Length + 1)
        Write-Host "    $relative"
        $rows.Add([PSCustomObject]@{ Group = $groupNumber; Hash = $group.Name; Size = $f.Length; Path = $f.FullName; Modified = $f.LastWriteTime })
    }
    $groupNumber++
}

Write-Host "`nSpace used by extra copies: $(Format-Size $wasted)" -ForegroundColor Yellow

# Save to CSV only if the user asked for it.
if ($ExportCsv) {
    $rows | Export-Csv -Path $ExportCsv -NoTypeInformation -Encoding UTF8
    Write-Host "Results saved to $ExportCsv" -ForegroundColor Green
}
