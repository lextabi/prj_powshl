# Mini Module (PortfolioTools)

Packages reusable functions as a real PowerShell **module**, with a code file (`.psm1`), a manifest (`.psd1`) and a demo script that imports, inspects and uses it.

```
Mini Module/
  demo_module.ps1              <- run this
  PortfolioTools/
    PortfolioTools.psd1        <- manifest: version, author, exports
    PortfolioTools.psm1        <- the code
```

| Command | What it does |
|---|---|
| `ConvertTo-FriendlySize` | `1536` -> `1.5 KB` (pipeline friendly) |
| `Get-FolderSize` (alias `gfs`) | total size and file count of a folder; accepts `Get-ChildItem` output |
| `New-RandomPassword` | secure random password |
| `Get-TextStatistic` | lines, words, characters and top words of piped text |

## Concepts shown

- module structure: `.psm1` + `.psd1` manifest in a folder with the same name
- public vs private functions with `Export-ModuleMember`
- `$script:` scope for module-level variables
- aliases (`Set-Alias`, `AliasesToExport`)
- `ValueFromPipelineByPropertyName` + `[Alias('FullName')]`
- `Import-Module -Force`, `Get-Command -Module`, `Get-Help`, `Remove-Module`
- `Set-StrictMode`, `Test-ModuleManifest`, `$env:PSModulePath`

## Run

From this folder:

```powershell
.\demo_module.ps1

# or use it yourself:
Import-Module .\PortfolioTools
Get-ChildItem C:\Projects -Directory | Get-FolderSize | Sort-Object Bytes -Descending
```

## Sample output

```
>> Private helpers stay hidden
Get-SecureRandomIndex visible outside the module? False

>> ConvertTo-FriendlySize (pipeline input)
             512  ->  512 bytes
           1,536  ->  1.5 KB
       5,242,880  ->  5.0 MB
   3,758,096,384  ->  3.5 GB
2,199,023,255,552  ->  2.0 TB

>> Get-FolderSize (piping folders from Get-ChildItem, using the gfs alias)

Folder                 Files Size
------                 ----- ----
Duplicate File Finder      9 52.7 KB
Log File Analyzer          2 40.7 KB
Temp File Cleaner          1 26.4 KB

>> New-RandomPassword
  jPJ8mnMJQh4rYRM7@NJz
  wZeWVvJ4Aade  (no symbols)
```

To make it available in every PowerShell session, copy the `PortfolioTools` folder into `$HOME\Documents\WindowsPowerShell\Modules`.
