# prj_powshl
Powershell Scripts

## Temp File Cleaner

Location: `temp_file_cleaner/temp_cleaner.ps1`

`temp_cleaner.ps1` is a Windows maintenance script that helps free storage space
by scanning and cleaning temporary/cache files that are safe cleanup candidates.
It previews what it finds, asks for confirmation before deleting files, and
prompts to relaunch as Administrator when elevated access is needed.

### What it does

- Scans common cleanup locations such as user temp, Windows temp, Prefetch,
  thumbnail cache, crash dumps, Windows Error Reporting folders, and Delivery
  Optimization cache.
- Estimates reclaimable storage before removing anything.
- Asks for confirmation before cleaning files or emptying the Recycle Bin.
- Checks conservative registry cleanup candidates, limited to usage-history
  entries such as Run dialog history, Recent Docs, and Explorer typed paths.
- Backs up registry keys before optional registry cleanup.
- Can flush the DNS cache.
- Can analyze the Windows component store with DISM when run as Administrator.
- Optionally cleans the Windows Update download cache and Windows component
  store.

### Safe preview

Run this first to see what would be cleaned without deleting anything:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File ".\temp_file_cleaner\temp_cleaner.ps1" -WhatIfOnly
```

### Normal run

```powershell
powershell.exe -ExecutionPolicy Bypass -File ".\temp_file_cleaner\temp_cleaner.ps1"
```

### Useful options

- `-WhatIfOnly` previews cleanup actions without deleting files.
- `-MinimumFileAgeDays 7` only targets files older than 7 days.
- `-IncludeRegistryCleanup` enables optional cleanup of conservative registry
  history entries after backup and confirmation.
- `-IncludeWindowsUpdateCache` includes the Windows Update download cache.
- `-IncludeComponentCleanup` enables DISM component store cleanup.
- `-SkipRecycleBin` skips Recycle Bin cleanup.

Registry cleanup is intentionally conservative. This script does not perform
aggressive registry cleaning because removing unknown registry entries can break
applications or Windows settings.
