<#
.SYNOPSIS
    To-Do List - a task list that is saved to a JSON file between runs.

.DESCRIPTION
    Add tasks, mark them done, delete them and clear finished ones.
    Everything is saved to todos.json next to this script, so the list is
    still there the next time you run it.

    Concepts shown:
      - $PSScriptRoot to find files next to the script
      - Test-Path to check if a file exists
      - Get-Content -Raw + ConvertFrom-Json to load data
      - ConvertTo-Json + Set-Content to save data
      - the Windows PowerShell 5.1 quirks with single-item arrays in JSON
      - a generic List[object] that can grow and shrink
      - [datetime] and Get-Date for timestamps

.EXAMPLE
    .\todo.ps1
#>

# $PSScriptRoot is the folder this script lives in, so the file is always found
# no matter which folder you run the script from. Join-Path adds the \ for us.
$TodoFile = Join-Path -Path $PSScriptRoot -ChildPath 'todos.json'

# Import-Todo reads the tasks from the JSON file (or starts an empty list).
function Import-Todo {
    # A List can grow with .Add() and shrink with .Remove(), unlike a plain array.
    $list = [System.Collections.Generic.List[object]]::new()

    # Test-Path returns $true if the file exists.
    if (Test-Path -Path $TodoFile) {
        try {
            # -Raw reads the whole file as ONE string, which is what ConvertFrom-Json expects.
            $json = Get-Content -Path $TodoFile -Raw
            # ConvertFrom-Json turns JSON text back into PowerShell objects.
            # In PowerShell 5.1 it outputs a JSON array as a single item, so we loop over it
            # and add each task on its own.
            foreach ($task in (ConvertFrom-Json -InputObject $json)) {
                $list.Add($task)
            }
        }
        catch {
            # A damaged file should not crash the program.
            Write-Host "Could not read $TodoFile, starting with an empty list. ($($_.Exception.Message))" -ForegroundColor Yellow
        }
    }
    # The leading comma returns the list as ONE object instead of unrolling its items.
    return , $list
}

# Export-Todo writes all tasks to the JSON file.
function Export-Todo {
    param($Tasks)
    # -InputObject with @() keeps it a JSON array even when there is only one task.
    # (Piping a single item would save it as an object { } instead of an array [ ].)
    $json = ConvertTo-Json -InputObject @($Tasks) -Depth 3
    # Set-Content writes (and replaces) the file. UTF8 keeps special characters safe.
    Set-Content -Path $TodoFile -Value $json -Encoding UTF8
}

# Show-Todo prints the tasks with a number, a checkbox and the date added.
function Show-Todo {
    param($Tasks)
    if ($Tasks.Count -eq 0) {
        Write-Host 'Nothing to do. Add a task!'
        return
    }
    # for gives us an index we can show as the task number (starting at 1).
    for ($i = 0; $i -lt $Tasks.Count; $i++) {
        $task = $Tasks[$i]
        # PowerShell 5.1 has no ternary operator (a ? b : c), so we use if/else as an expression.
        $box = if ($task.Done) { '[x]' } else { '[ ]' }
        # Dates are stored as text in JSON, so we turn them back into a [datetime].
        $added = ([datetime]$task.Added).ToString('MMM d')
        $color = if ($task.Done) { 'DarkGray' } else { 'White' }
        Write-Host ('{0,2}. {1} {2}  (added {3})' -f ($i + 1), $box, $task.Title, $added) -ForegroundColor $color
    }
    # Where-Object keeps only the finished tasks; @() makes .Count work even for 0 or 1 result.
    $done = @($Tasks | Where-Object { $_.Done }).Count
    Write-Host "$done of $($Tasks.Count) done."
}

# Read-TaskNumber asks for a task number and returns its index (or -1 if invalid).
function Read-TaskNumber {
    param($Tasks, [string]$Action)
    $text = Read-Host "Number of the task to $Action"
    $number = 0
    # The number must parse AND be between 1 and the number of tasks.
    if ([int]::TryParse($text, [ref]$number) -and $number -ge 1 -and $number -le $Tasks.Count) {
        # Lists start at index 0, so task 1 is at index 0.
        return $number - 1
    }
    Write-Host 'That task number does not exist.' -ForegroundColor Yellow
    return -1
}

# ---- Main program ----
$tasks = Import-Todo
Write-Host "=== To-Do List === (saved in $TodoFile)" -ForegroundColor Cyan

while ($true) {
    Write-Host ''
    Show-Todo -Tasks $tasks
    Write-Host "`n[a]dd  [d]one  [u]ndo  [r]emove  [c]lear finished  [q]uit"
    # ToLower() so 'A' and 'a' both work in the switch below.
    $choice = (Read-Host 'Choose').ToLower()

    switch ($choice) {
        'a' {
            $title = Read-Host 'New task'
            if ($title.Trim()) {
                # Get-Date -Format 'o' gives a standard, sortable timestamp (ISO 8601).
                $tasks.Add([PSCustomObject]@{ Title = $title.Trim(); Done = $false; Added = (Get-Date -Format 'o') })
                Export-Todo -Tasks $tasks
                Write-Host 'Task added and saved.' -ForegroundColor Green
            }
        }
        'd' {
            $index = Read-TaskNumber -Tasks $tasks -Action 'mark as done'
            if ($index -ge 0) {
                $tasks[$index].Done = $true
                Export-Todo -Tasks $tasks
            }
        }
        'u' {
            $index = Read-TaskNumber -Tasks $tasks -Action 'mark as NOT done'
            if ($index -ge 0) {
                $tasks[$index].Done = $false
                Export-Todo -Tasks $tasks
            }
        }
        'r' {
            $index = Read-TaskNumber -Tasks $tasks -Action 'remove'
            if ($index -ge 0) {
                # RemoveAt deletes the item at a given index.
                Write-Host "Removed '$($tasks[$index].Title)'." -ForegroundColor Green
                $tasks.RemoveAt($index)
                Export-Todo -Tasks $tasks
            }
        }
        'c' {
            # RemoveAll takes a test and deletes every item that passes it.
            # [Predicate[object]] turns our script block into the type of test .NET expects.
            $removed = $tasks.RemoveAll([Predicate[object]] { param($t) $t.Done })
            Export-Todo -Tasks $tasks
            Write-Host "Cleared $removed finished task(s)." -ForegroundColor Green
        }
        'q' {
            Write-Host 'Your tasks are saved. Bye!'
            # return at the top level of a script ends the script.
            return
        }
        default { Write-Host 'Unknown choice.' -ForegroundColor Yellow }
    }
}
