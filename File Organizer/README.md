# File Organizer

Sorts a messy folder into subfolders (Images, Documents, Archives, Code...) by file extension. Supports `-WhatIf` to preview and `-Confirm` to approve each move, and never overwrites a file with the same name.

Run it without `-Path` to try it on a demo folder full of sample files.

## Concepts shown

- `[CmdletBinding(SupportsShouldProcess)]` gives the script `-WhatIf` and `-Confirm`
- `$PSCmdlet.ShouldProcess()` guarding every change
- `-WhatIf:$false` for steps that must always run
- `switch -Regex` mapping extensions to categories
- `Get-ChildItem -File`, `Move-Item -LiteralPath`, `New-Item`
- `[System.IO.Path]` helpers for file names
- `Group-Object` summary

## Run

From this folder:

```powershell
.\file_organizer.ps1 -WhatIf
.\file_organizer.ps1
.\file_organizer.ps1 -Path "$HOME\Downloads" -WhatIf
```

## Sample output

```
Found 15 file(s) in ...\File Organizer\demo_messy_folder

  backup.ps1                   -> Code
  budget.xlsx                  -> Spreadsheets and Slides
  clip.mp4                     -> Videos
  holiday.jpg                  -> Images
  mystery_file                 -> Other
  notes.txt                    -> Documents
  photos.zip                   -> Archives
  ...

--- Summary ---

Category                Count
--------                -----
Documents                   4
Images                      3
Spreadsheets and Slides     2
...
Moved 15 file(s).
```

Always try `-WhatIf` first on a real folder.
