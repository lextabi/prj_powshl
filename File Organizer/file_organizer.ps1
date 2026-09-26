<#
.SYNOPSIS
    File Organizer - sorts a messy folder into subfolders by file type.

.DESCRIPTION
    Moves every file in a folder into a category subfolder such as Images,
    Documents, Archives or Code, based on its extension. Supports -WhatIf
    so you can preview the moves first, and never overwrites a file with
    the same name.

    Run it without -Path to try it on a demo folder full of sample files.

    Concepts shown:
      - [CmdletBinding(SupportsShouldProcess)] so the script gets -WhatIf and -Confirm
      - $PSCmdlet.ShouldProcess() to guard every change
      - Get-ChildItem -File, Move-Item, New-Item, Test-Path, Join-Path
      - switch -Regex to map extensions to categories
      - [System.IO.Path] helpers to split file names
      - Group-Object for a summary of what was moved

.PARAMETER Path
    The folder to organize. If left out, a demo folder is created and used.

.EXAMPLE
    .\file_organizer.ps1 -WhatIf
    Preview what would happen to the demo folder.
.EXAMPLE
    .\file_organizer.ps1 -Path "$HOME\Downloads" -WhatIf
.EXAMPLE
    .\file_organizer.ps1 -Path "$HOME\Downloads" -Confirm
    Ask before every single move.
#>

# SupportsShouldProcess adds the -WhatIf and -Confirm switches to this script automatically.
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [string]$Path
)

# Get-FileCategory decides which folder a file belongs in, based on its extension.
function Get-FileCategory {
    param([string]$Extension)

    # switch -Regex treats each case as a regular expression.
    # ^\.(jpe?g|png)$ means: starts with a dot, then jpg OR jpeg OR png, then the end.
    switch -Regex ($Extension.ToLower()) {
        '^\.(jpe?g|png|gif|bmp|svg|webp|heic)$'        { return 'Images' }
        '^\.(pdf|docx?|txt|rtf|odt|md)$'              { return 'Documents' }
        '^\.(xlsx?|csv|pptx?)$'                        { return 'Spreadsheets and Slides' }
        '^\.(zip|rar|7z|tar|gz)$'                      { return 'Archives' }
        '^\.(mp3|wav|flac|m4a)$'                       { return 'Music' }
        '^\.(mp4|mov|avi|mkv)$'                        { return 'Videos' }
        '^\.(ps1|psm1|py|js|html|css|json|xml|sql)$'   { return 'Code' }
        '^\.(exe|msi)$'                                { return 'Installers' }
        default                                        { return 'Other' }
    }
}

# New-DemoFolder creates a messy folder with empty sample files to practise on.
function New-DemoFolder {
    $demo = Join-Path $PSScriptRoot 'demo_messy_folder'
    $names = 'holiday.jpg', 'Screenshot 2026-06-01.png', 'resume.docx', 'notes.txt', 'budget.xlsx',
             'photos.zip', 'song.mp3', 'clip.mp4', 'backup.ps1', 'setup.exe', 'data.csv',
             'mystery_file', 'report.pdf', 'README.md', 'logo.svg'

    # -Force creates the folder even if parent folders are missing, and does not fail if it exists.
    # Out-Null hides the folder object that New-Item returns.
    # -WhatIf is passed down to every cmdlet inside the script. -WhatIf:$false switches it off
    # here, because the demo files must really exist before we can preview moving them.
    New-Item -Path $demo -ItemType Directory -Force -WhatIf:$false | Out-Null
    foreach ($name in $names) {
        $file = Join-Path $demo $name
        # Only create files that are not there yet.
        if (-not (Test-Path -LiteralPath $file)) {
            New-Item -Path $file -ItemType File -WhatIf:$false | Out-Null
        }
    }
    Write-Host "Demo folder ready: $demo" -ForegroundColor Yellow
    return $demo
}

# Get-UniquePath returns a path that does not exist yet, adding (1), (2) ... if needed.
function Get-UniquePath {
    param([string]$Folder, [string]$FileName)

    $candidate = Join-Path $Folder $FileName
    # [System.IO.Path] is a .NET class with handy file-name helpers.
    $base = [System.IO.Path]::GetFileNameWithoutExtension($FileName)
    $ext = [System.IO.Path]::GetExtension($FileName)
    $n = 1
    # Keep trying new names until one is free.
    while (Test-Path -LiteralPath $candidate) {
        $candidate = Join-Path $Folder ('{0} ({1}){2}' -f $base, $n, $ext)
        $n++
    }
    return $candidate
}

# ---- Main program ----
Write-Host '=== File Organizer ===' -ForegroundColor Cyan

# No -Path given? Use the demo folder.
if (-not $Path) { $Path = New-DemoFolder }

# Make sure the folder exists before doing anything.
if (-not (Test-Path -LiteralPath $Path -PathType Container)) {
    Write-Host "Folder not found: $Path" -ForegroundColor Red
    return
}

# $WhatIfPreference is $true when the script was run with -WhatIf.
if ($WhatIfPreference) { Write-Host 'Preview mode (-WhatIf): nothing will actually be moved.' -ForegroundColor Yellow }

# -File returns only files (not folders), and only from the top level (no -Recurse).
$files = @(Get-ChildItem -LiteralPath $Path -File)
Write-Host "Found $($files.Count) file(s) in $Path`n"

# $moved collects a record of every move for the summary at the end.
$moved = [System.Collections.Generic.List[object]]::new()

foreach ($file in $files) {
    $category = Get-FileCategory -Extension $file.Extension
    $targetFolder = Join-Path $Path $category

    # ShouldProcess(target, action) returns $false under -WhatIf (and prints a "What if:" line),
    # and asks the user under -Confirm. Only when it returns $true do we make the change.
    if ($PSCmdlet.ShouldProcess($file.Name, "Move to '$category'")) {
        # Create the category folder the first time we need it.
        if (-not (Test-Path -LiteralPath $targetFolder)) {
            New-Item -Path $targetFolder -ItemType Directory | Out-Null
        }
        # Never overwrite: pick a free name if one already exists.
        $destination = Get-UniquePath -Folder $targetFolder -FileName $file.Name
        try {
            # -LiteralPath treats [ ] in file names as normal characters, not wildcards.
            Move-Item -LiteralPath $file.FullName -Destination $destination -ErrorAction Stop
            Write-Host ('  {0,-28} -> {1}' -f $file.Name, $category) -ForegroundColor Green
            $moved.Add([PSCustomObject]@{ File = $file.Name; Category = $category; Bytes = $file.Length })
        }
        catch {
            # A file that is open in another program cannot be moved. Report it and carry on.
            Write-Host "  Could not move $($file.Name): $($_.Exception.Message)" -ForegroundColor Red
        }
    }
}

# Summary: how many files ended up in each category.
if ($moved.Count -gt 0) {
    Write-Host "`n--- Summary ---"
    $moved | Group-Object Category | Sort-Object Count -Descending |
        Select-Object @{ Name = 'Category'; Expression = { $_.Name } }, Count |
        Format-Table -AutoSize | Out-Host
    Write-Host "Moved $($moved.Count) file(s)." -ForegroundColor Green
}
