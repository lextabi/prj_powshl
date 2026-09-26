# To-Do List

A task list that is saved to `todos.json` next to the script, so your tasks are still there the next time you run it.

## Concepts shown

- `$PSScriptRoot` to find files next to the script
- `Test-Path`, `Get-Content -Raw`, `Set-Content`
- `ConvertFrom-Json` / `ConvertTo-Json -Depth`
- the Windows PowerShell 5.1 single-item-array JSON quirk (and how to avoid it)
- a generic `List[object]` with `.Add()`, `.RemoveAt()` and `.RemoveAll()`
- if/else used as an expression (5.1 has no ternary operator)

## Run

From this folder:

```powershell
.\todo.ps1
```

## Sample output

```
 1. [x] Buy milk  (added Sep 26)
 2. [ ] Write README  (added Sep 26)
 3. [ ] Push to GitHub  (added Sep 26)
1 of 3 done.

[a]dd  [d]one  [u]ndo  [r]emove  [c]lear finished  [q]uit
Choose: c
Cleared 1 finished task(s).
```
