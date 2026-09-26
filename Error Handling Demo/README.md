# Error Handling Demo

Walks through PowerShell's two kinds of errors and every tool for handling them, then finishes with a small calculator and age checker that never crash on bad input.

## Concepts shown

- non-terminating vs terminating errors
- `-ErrorAction` (`SilentlyContinue`, `Stop`) and `-ErrorVariable`
- the automatic `$Error` list
- `try / catch / finally`, including several typed `catch` blocks
- `$_.Exception.Message`, `.FullyQualifiedErrorId`, `.InvocationInfo`
- `throw` vs `Write-Error`
- why `[CmdletBinding()]` is needed for `-ErrorAction` to work on your own functions
- `$ErrorActionPreference`

## Run

From this folder:

```powershell
.\error_handling.ps1
```

## Sample output

```
=== 3. Several catch blocks for different exception types ===
  '84' / 2 = 42
  'abc' is not a number (FormatException)
  '99999999999' is too big for an [int] (OverflowException)
  Cannot divide '10' by zero (DivideByZeroException)

=== 4. finally ALWAYS runs ===
Opening a file that does not exist...
Could not open it: DirectoryNotFoundException
finally block ran: cleanup done.

=== 8. Try it yourself: a calculator that never crashes ===
First number: ten
  'ten' is not a number, try again.
First number: 10
Divide it by: 0
You cannot divide by zero.
```
