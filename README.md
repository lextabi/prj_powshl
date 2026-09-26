# prj_powshl

A collection of PowerShell scripts I built to practise the language, from the basics up to real-world automation.

Every project is:

- **one folder**, using **only what ships with Windows**, with no modules to install
- **commented line by line** like a tutorial, so you can follow how the code was built
- documented with its own `README.md` listing the concepts it shows and some sample output

## Projects

### Fundamentals

| # | Project | What it does | Main concepts |
|---|---|---|---|
| 1 | [Loops and Patterns](Loops%20and%20Patterns/) | FizzBuzz, triangles, pyramid, multiplication table | `for`, `foreach`, `while`, `do/until`, ranges, `-f` |
| 2 | [Number Guessing Game](Number%20Guessing%20Game/) | Guess the secret number with higher/lower hints | `Get-Random`, `Read-Host`, `switch`, `TryParse` |
| 3 | [Grade Book](Grade%20Book/) | Class report: average, ranking, letter grades | **arrays**, slicing, `List[T]`, `Measure-Object` |
| 4 | [Contact Book](Contact%20Book/) | Add, search, edit and delete contacts | **hashtables**, `[ordered]`, splatting, CRUD |
| 5 | [To-Do List](To-Do%20List/) | Tasks saved between runs | **JSON** file I/O, `$PSScriptRoot` |
| 6 | [Error Handling Demo](Error%20Handling%20Demo/) | Survive bad input and failures | `try/catch/finally`, `-ErrorAction`, `throw` |
| 7 | [Password Generator](Password%20Generator/) | Secure passwords and a strength checker | .NET crypto RNG, regex, `SecureString` |

### Working with data and files

| # | Project | What it does | Main concepts |
|---|---|---|---|
| 8 | [Employee CSV Report](Employee%20CSV%20Report/) | Department totals, top earners, recent hires | **`Import-Csv`**, `Group-Object`, calculated properties |
| 9 | [Log File Analyzer](Log%20File%20Analyzer/) | Error counts, hourly chart, top messages | **regex** named groups, `Select-String` |
| 10 | [File Organizer](File%20Organizer/) | Sorts a messy folder by file type | **`-WhatIf` / `SupportsShouldProcess`**, `Move-Item` |
| 11 | [Duplicate File Finder](Duplicate%20File%20Finder/) | Finds identical files by content | `Get-FileHash`, two-pass grouping |
| 12 | [System Info Report](System%20Info%20Report/) | Hardware/OS details as an HTML report | **CIM/WMI**, `ConvertTo-Html` |

### Writing PowerShell like a pro

| # | Project | What it does | Main concepts |
|---|---|---|---|
| 13 | [Unit Converter](Unit%20Converter/) | Temperature, length and weight conversion | **advanced functions**, validation, pipeline, `Get-Help` |
| 14 | [Bank Account Simulator](Bank%20Account%20Simulator/) | Accounts, transfers, interest, overdraft | **classes**, `enum`, inheritance, custom exceptions |

### Real-world scripting

| # | Project | What it does | Main concepts |
|---|---|---|---|
| 15 | [Website Uptime Checker](Website%20Uptime%20Checker/) | Checks many sites at the same time | **background jobs**, `Invoke-WebRequest` |
| 16 | [Folder Backup](Folder%20Backup/) | Timestamped zips with automatic retention | `Compress-Archive`, date maths, logging |
| 17 | [Weather CLI](Weather%20CLI/) | Current weather and forecast for any city | **REST API**, `Invoke-RestMethod` |
| 18 | [Mini Module](Mini%20Module/) | Reusable tools packaged as a module | **modules**, `.psm1` / `.psd1`, exports |
| 19 | [Temp File Cleaner](Temp%20File%20Cleaner/) | Safely frees disk space | admin elevation, registry, services, DISM |

## Requirements

- Windows 10 or 11 with **Windows PowerShell 5.1** (already installed on every Windows PC)
- Internet access only for **Website Uptime Checker** and **Weather CLI**

## Run

Windows blocks unsigned scripts by default. The easiest way to run a project is to bypass the execution policy just for that one run:

```powershell
powershell -ExecutionPolicy Bypass -File ".\Loops and Patterns\loops_patterns.ps1"
powershell -ExecutionPolicy Bypass -File ".\File Organizer\file_organizer.ps1" -WhatIf
powershell -ExecutionPolicy Bypass -File ".\Temp File Cleaner\temp_cleaner.ps1" -WhatIfOnly
```

Or allow local scripts for your user once, then run them directly:

```powershell
Set-ExecutionPolicy -Scope CurrentUser RemoteSigned
.\Grade Book\grade_book.ps1
```

Most scripts have built-in help:

```powershell
Get-Help ".\Unit Converter\Convert-Unit.ps1" -Full
```
