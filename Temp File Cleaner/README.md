# Temp File Cleaner

A Windows maintenance script that frees disk space by cleaning temporary and cache files that are safe to remove. It previews what it finds, asks before deleting anything, and offers to relaunch as Administrator when needed.

### What it does

- Scans user temp, Windows temp, Prefetch, thumbnail cache, crash dumps, Windows Error Reporting folders and the Delivery Optimization cache.
- Estimates reclaimable space before removing anything.
- Deletes only **files** older than `-MinimumFileAgeDays`, then removes folders left empty. Newer files inside old folders are kept.
- Asks for confirmation before cleaning files or emptying the Recycle Bin.
- Lists conservative registry cleanup candidates (Run dialog history, Recent Docs, Explorer typed paths) and cleans them only with `-IncludeRegistryCleanup`, after exporting a `.reg` backup.
- Flushes the DNS cache and analyses the Windows component store with DISM (as Administrator).
- Optionally cleans the Windows Update download cache and the component store.

Registry cleanup is intentionally conservative. The script never does aggressive registry cleaning, because removing unknown entries can break applications or Windows settings.

## Concepts shown

- `[CmdletBinding(SupportsShouldProcess)]` on the script and on the functions that delete
- checking for Administrator rights with `WindowsPrincipal`
- relaunching elevated with `Start-Process -Verb RunAs`, passing the same parameters
- an array of hashtables as a configuration table
- filtering by `LastWriteTime` and totalling with `Measure-Object`
- stopping and starting services safely with `try/finally`
- the registry via `Registry::` paths and `reg.exe export` backups
- native tools (`dism.exe`, `reg.exe`) and `$LASTEXITCODE`

## Run

From this folder:

```powershell
# Safe preview first: nothing is deleted
.\temp_cleaner.ps1 -WhatIfOnly

# Normal run
.\temp_cleaner.ps1

# Only files older than a week, plus registry history (backed up first)
.\temp_cleaner.ps1 -MinimumFileAgeDays 7 -IncludeRegistryCleanup
```

## Sample output

```
[OK] Running with Administrator privileges.
[INFO] Scanning files older than 7 day(s).

Name                        Path                                ItemCount Size
----                        ----                                --------- ----
Current user temp           C:\Users\me\AppData\Local\Temp           291 74.72 MB
Windows temp                C:\WINDOWS\Temp                             2 127.09 MB
Prefetch cache              C:\WINDOWS\Prefetch                       102 14.18 MB
Thumbnail cache             C:\Users\me\AppData\Local\...\Explorer    11 3.00 MB
Crash dumps                 C:\Users\me\AppData\Local\CrashDumps       0 0 bytes

[INFO] Estimated reclaimable temporary file space: 218.99 MB
[WARN] Preview mode is enabled. No temporary files will be deleted.
```

### Options

| Option | What it does |
|---|---|
| `-WhatIfOnly` | preview only, nothing is deleted (`-WhatIf` also works) |
| `-MinimumFileAgeDays 7` | only target files older than 7 days (default 1) |
| `-IncludeRegistryCleanup` | clean conservative registry history entries after backup and confirmation |
| `-IncludeWindowsUpdateCache` | include the Windows Update download cache |
| `-IncludeComponentCleanup` | run DISM component store cleanup |
| `-SkipRecycleBin` | leave the Recycle Bin alone |
| `-SkipAdminPrompt` | do not offer to relaunch as Administrator |
| `-LogPath` | where to write the log (default: `%TEMP%\temp_cleaner_<timestamp>.log`) |
