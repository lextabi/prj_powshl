# Unit Converter (Advanced Function)

`Convert-Unit.ps1` converts temperature, length and weight. It is written as an **advanced script** that behaves like a real cmdlet: validated parameters, pipeline input, object output, `-Verbose` support, and a full help page for `Get-Help`.

| Kind | Units |
|---|---|
| Temperature | C, F, K |
| Length | mm, cm, m, km, in, ft, yd, mi |
| Weight | mg, g, kg, oz, lb |

## Concepts shown

- comment-based help that works with `Get-Help .\Convert-Unit.ps1 -Full`
- `[CmdletBinding()]` and `[Parameter(Mandatory, Position, ValueFromPipeline)]`
- parameter sets (`-ListUnits` vs converting)
- `[ValidateSet()]`, `[ValidateRange()]`, `[ValidateScript()]`
- `begin / process / end` blocks
- `Write-Verbose`, `Write-Error` (non-terminating) and `throw`
- outputting `[PSCustomObject]`s so results can be sorted, filtered or exported

## Run

From this folder:

```powershell
.\Convert-Unit.ps1 100 -From C -To F
0, 37, 100 | .\Convert-Unit.ps1 -From C -To K
.\Convert-Unit.ps1 -Value 5 -From km -To mi -Decimals 4 -Verbose
.\Convert-Unit.ps1 -ListUnits
Get-Help .\Convert-Unit.ps1 -Examples
```

## Sample output

```
PS> 0, 37, 100 | .\Convert-Unit.ps1 -From C -To K

Value From Result To
----- ---- ------ --
    0 C    273.15 K
   37 C    310.15 K
  100 C    373.15 K

PS> .\Convert-Unit.ps1 5 -From km -To mi -Decimals 4 -Verbose
VERBOSE: Converting Length from 'km' to 'mi', rounding to 4 decimal places.
VERBOSE: 5 km = 3.10685596118667 mi (before rounding)

Value From Result To
----- ---- ------ --
    5 km   3.1069 mi

PS> .\Convert-Unit.ps1 5 -From kg -To m
Cannot convert Weight (kg) to Length (m).
```
