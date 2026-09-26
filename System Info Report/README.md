# System Info Report

Collects computer, OS, CPU, memory, disk, network and top-process information with CIM/WMI, prints a short summary, and builds a styled **HTML report** (`system_report.html`) with colour-coded disk status.

## Concepts shown

- `Get-CimInstance` with `Win32_OperatingSystem`, `Win32_Processor`, `Win32_LogicalDisk`...
- `-Filter` so Windows does the filtering
- calculated properties for unit conversion (bytes to GB)
- `[TimeSpan]` maths for uptime
- `ConvertTo-Html -Fragment -PreContent -As List` and `-Head` with CSS
- single- vs double-quoted here-strings
- `-replace` to post-process HTML, `Invoke-Item` to open it

## Run

From this folder:

```powershell
.\system_report.ps1
.\system_report.ps1 -Open
```

## Sample output

```
=== System Info Report ===
Collecting information...

Computer : MY-PC - Microsoft Windows 11 Home
CPU      : Intel(R) Core(TM) i5-14500HX
RAM      : 15.7 GB (73% used)
Uptime   : 3d 8h 13m
Disk C:  : 172.4 GB free of 475.7 GB (36%)
Disk D:  : 440 GB free of 931.5 GB (47%)

Report saved to ...\System Info Report\system_report.html
```

The generated HTML contains details about your PC, so it is listed in `.gitignore`.
