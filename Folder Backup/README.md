# Folder Backup

Zips a folder into a timestamped archive (`Name_yyyyMMdd_HHmmss.zip`), verifies the zip, and deletes backups older than `-KeepDays`. It always keeps the newest `-MinimumKeep` backups, so you are never left with none. Every step is logged to `backup.log`.

Run it without `-Source` to try it on a demo folder. The demo also creates fake "old" backups, so you can see the clean-up working.

## Concepts shown

- `Compress-Archive`
- `[System.IO.Compression.ZipFile]` to inspect the zip
- date maths: `.AddDays()`, `[datetime]::ParseExact()`, `New-TimeSpan`
- reading a date out of a file name with regex
- `SupportsShouldProcess` (`-WhatIf`) on a script that deletes files
- a Windows PowerShell 5.1 quirk: `$PSScriptRoot` is empty in `param()` defaults of a `[CmdletBinding()]` script
- `Select-Object -Skip` to keep the newest N
- `exit 1` so schedulers can detect failure

## Run

From this folder:

```powershell
.\backup.ps1
.\backup.ps1 -WhatIf
.\backup.ps1 -Source "$HOME\Documents\Projects" -Destination D:\Backups -KeepDays 30
```

## Sample output

```
=== Folder Backup ===
[INFO] Backing up '...\demo_project' to '...\backups' (keep 7 days, at least 2 backups).
[OK] Created demo_project_20260926_221436.zip (3 files, 0.00 MB -> 0.00 MB)
[OK] Verified: every file is in the archive.
[WARN] Deleted demo_project_20260916_090000.zip (10 days old).
[WARN] Deleted demo_project_20260827_090000.zip (30 days old).

Backups in ...\Folder Backup\backups:
  demo_project_20260926_221436.zip       0.4 KB
  demo_project_20260923_090000.zip       0.1 KB
```

Tip: run it daily with Windows Task Scheduler:

```powershell
$action  = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument '-NoProfile -ExecutionPolicy Bypass -File "C:\path\to\backup.ps1" -Source "C:\MyStuff"'
$trigger = New-ScheduledTaskTrigger -Daily -At 9pm
Register-ScheduledTask -TaskName 'Folder Backup' -Action $action -Trigger $trigger
```
