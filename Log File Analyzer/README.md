# Log File Analyzer

Parses a log file with a **regular expression** and summarises it: lines per level, errors per source, an errors-per-hour bar chart, the most common error messages, and the lines around the first CRITICAL entry.

If `app.log` does not exist, a realistic sample log is generated (always the same, thanks to a fixed random seed).

## Concepts shown

- regex with named groups `(?<name>...)`
- `-match` and the automatic `$Matches` hashtable
- `Select-String` with `-Pattern`, `-SimpleMatch`, `-Context` and `-List`
- `Group-Object -NoElement`, `Sort-Object`, `Select-Object -First` for top-N lists
- `[System.Text.StringBuilder]` for building big strings fast
- `Get-Random -SetSeed` for repeatable "random" data
- `[ValidateSet()]` on a script parameter

## Run

From this folder:

```powershell
.\log_analyzer.ps1
.\log_analyzer.ps1 -Level WARN
.\log_analyzer.ps1 -LogPath C:\path\to\your.log
```

## Sample output

```
Parsed 600 of 601 lines (1 did not match the format).

--- Lines per level ---
INFO        440
ERROR        81
WARN         75
CRITICAL      4

--- Errors per hour ---
08:00    3  ###
09:00    9  #########
...
14:00   17  #################
15:00   24  ########################
16:00   14  ##############

--- Most common error messages ---
 22x  Connection timeout after 30s
 19x  Payment declined by gateway
 18x  Deadlock detected

--- Lines around the first [CRITICAL] entry ---
   2026-06-25 09:49:01 [WARN] (Payments) Disk usage at 85%
   2026-06-25 09:49:47 [INFO] (Database) Request completed
>> 2026-06-25 09:50:15 [CRITICAL] (WebServer) Service crashed: out of memory
   2026-06-25 09:51:39 [INFO] (Auth) Cache refreshed
```

Expected line format: `2026-06-25 14:03:22 [ERROR] (Database) Connection timeout after 30s`
