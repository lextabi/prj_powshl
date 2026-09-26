# Duplicate File Finder

Finds files with identical content, even when their names and folders differ, and shows how much space the extra copies waste.

It works in two passes to stay fast: first it groups files by size (a file with a unique size cannot have a duplicate), then it hashes only the files that share a size.

Run it without `-Path` to try it on a demo folder with planted duplicates.

## Concepts shown

- `Get-ChildItem -Recurse -File`
- `Get-FileHash -Algorithm SHA256`
- `Group-Object` + `Where-Object { $_.Count -gt 1 }`
- `Resolve-Path` to turn relative paths into full ones
- `Write-Progress` progress bar
- `Export-Csv` for the results

## Run

From this folder:

```powershell
.\duplicate_finder.ps1
.\duplicate_finder.ps1 -Path "$HOME\Pictures" -ExportCsv .\dupes.csv
```

## Sample output

```
Scanned 7 file(s) in ...\Duplicate File Finder\demo_duplicates
Pass 1: 6 file(s) share a size with another file and need hashing.

Found 2 group(s) of duplicates:

Group 1  (3 files, 7.6 KB each, hash 9B451118332A...)
    report.txt
    backup\report_copy.txt
    backup\report (1).txt
Group 2  (2 files, 7.3 KB each, hash F2E36DD17603...)
    photos\beach.jpg
    photos\2025\IMG_0042.jpg

Space used by extra copies: 22.6 KB
```

The script only reports duplicates. It never deletes anything.
