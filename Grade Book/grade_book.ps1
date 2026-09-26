<#
.SYNOPSIS
    Grade Book - stores student scores in arrays and prints a class report.

.DESCRIPTION
    Starts with a short demo of array basics, then builds a class report
    (average, highest, lowest, passing students, letter grades and ranking)
    from scores you type in or from built-in sample data.

    Concepts shown:
      - creating arrays with @() and the comma operator
      - indexing ($a[0], $a[-1]) and slicing ($a[1..3])
      - why += on an array is slow, and the faster List[T] alternative
      - Measure-Object for sum / average / min / max
      - Sort-Object and Where-Object on arrays of objects
      - switch with script-block conditions for letter grades
      - [PSCustomObject] to keep a name and score together

.EXAMPLE
    .\grade_book.ps1
#>

# Get-LetterGrade turns a number score into a letter.
function Get-LetterGrade {
    param([double]$Score)

    # A switch can use a script block { } as the test. $_ is the value being checked.
    # return leaves at the first match. Without it, EVERY true condition would run (switch doesn't stop by itself).
    switch ($Score) {
        { $_ -ge 90 } { return 'A' }
        { $_ -ge 80 } { return 'B' }
        { $_ -ge 70 } { return 'C' }
        { $_ -ge 60 } { return 'D' }
        default       { return 'F' }
    }
}

# Show-ArrayBasics shows the core array operations with a small example.
function Show-ArrayBasics {
    Write-Host "`n--- Array basics demo ---"
    # An array can be written with @( ) or just commas: 'a', 'b', 'c'.
    $fruits = @('apple', 'banana', 'cherry', 'date')
    # -join prints the array on one line.
    Write-Host "The array     : $($fruits -join ', ')"

    # Indexes start at 0, so [0] is the FIRST item.
    Write-Host "First  [0]    : $($fruits[0])"
    # Negative indexes count from the end: [-1] is the LAST item.
    Write-Host "Last   [-1]   : $($fruits[-1])"
    # A range inside [ ] returns a slice: items 1, 2 and 3.
    Write-Host "Slice  [1..2] : $($fruits[1..2] -join ', ')"
    # .Count tells you how many items there are.
    Write-Host "Count         : $($fruits.Count)"

    # Arrays have a FIXED size. += actually builds a brand new, bigger array every time.
    # That is fine for a few items, but slow for thousands.
    $fruits += 'elderberry'
    Write-Host "After +=      : $($fruits -join ', ')"

    # -contains checks if an item exists in the array. It returns $true or $false.
    Write-Host "Has 'cherry'? : $($fruits -contains 'cherry')"
    # -notcontains is the opposite: $true when the item is missing.
    Write-Host "Kiwi missing? : $($fruits -notcontains 'kiwi')"

    # For a growing collection, a generic List is the better tool.
    # [System.Collections.Generic.List[string]] can only hold strings, and .Add() is fast.
    $list = [System.Collections.Generic.List[string]]::new()
    $list.Add('first')
    $list.Add('second')
    # Insert puts an item at a specific position.
    $list.Insert(0, 'zeroth')
    # Remove deletes the first matching item.
    [void]$list.Remove('second')
    Write-Host "List[string]  : $($list -join ', ')"

    # Comparison operators also work on whole arrays: they act like a filter.
    $numbers = 4, 15, 8, 23, 42
    Write-Host "Numbers > 10  : $(($numbers -gt 10) -join ', ')"
}

# Read-Students asks for names and scores, or returns sample data.
function Read-Students {
    Write-Host "`nEnter each student's name and score. Leave the name blank to finish."
    Write-Host 'Press Enter right away to use the sample class.'

    # A List of objects that grows as students are added.
    $students = [System.Collections.Generic.List[object]]::new()

    while ($true) {
        $name = Read-Host 'Student name'
        # IsNullOrWhiteSpace is true for '', '   ' and $null.
        if ([string]::IsNullOrWhiteSpace($name)) { break }

        $score = 0.0
        # Keep asking until the score is a number from 0 to 100.
        while ($true) {
            $text = Read-Host "Score for $name (0-100)"
            if ([double]::TryParse($text, [ref]$score) -and $score -ge 0 -and $score -le 100) { break }
            Write-Host 'Please enter a number from 0 to 100.' -ForegroundColor Yellow
        }

        # Trim() removes spaces from the start and end of the name.
        $students.Add([PSCustomObject]@{ Name = $name.Trim(); Score = $score })
    }

    # If nobody was entered, fall back to a sample class.
    if ($students.Count -eq 0) {
        Write-Host 'Using the sample class.'
        # Two arrays side by side: names[i] belongs to scores[i].
        $names = 'Ana', 'Ben', 'Cole', 'Dana', 'Eli', 'Faye'
        $scores = 95, 88, 62, 74, 51, 83
        # Walk both arrays with one index number.
        for ($i = 0; $i -lt $names.Count; $i++) {
            $students.Add([PSCustomObject]@{ Name = $names[$i]; Score = $scores[$i] })
        }
    }

    # The comma in front stops PowerShell from "unrolling" the list into single items.
    return , $students
}

# Show-Report prints the statistics for the whole class.
function Show-Report {
    param($Students)

    # Measure-Object calculates several statistics in one pass.
    $stats = $Students | Measure-Object -Property Score -Average -Maximum -Minimum
    # Where-Object keeps only the students with 60 or more.
    $passing = @($Students | Where-Object { $_.Score -ge 60 })
    # Sort-Object -Descending puts the highest score first.
    $ranked = @($Students | Sort-Object -Property Score -Descending)

    Write-Host "`n--- Class report ---"
    # {0:N1} formats a number with 1 decimal place.
    Write-Host ('Number of students : {0}' -f $stats.Count)
    Write-Host ('Average score      : {0:N1}' -f $stats.Average)
    Write-Host ('Highest score      : {0} ({1})' -f $stats.Maximum, $ranked[0].Name)
    Write-Host ('Lowest score       : {0} ({1})' -f $stats.Minimum, $ranked[-1].Name)
    Write-Host ('Students passing   : {0} of {1}' -f $passing.Count, $stats.Count)

    Write-Host "`n--- Ranking (highest first) ---"
    # $rank counts 1, 2, 3 ... as we go down the sorted array.
    $rank = 1
    foreach ($student in $ranked) {
        $grade = Get-LetterGrade -Score $student.Score
        # {0,-6} pads the name to 6 characters, left-aligned, so the columns line up.
        Write-Host ('{0}. {1,-6} {2,5}  {3}' -f $rank, $student.Name, $student.Score, $grade)
        $rank++
    }

    Write-Host "`n--- How many of each grade ---"
    # Group-Object counts how many students share each letter grade.
    $Students |
        Group-Object -Property { Get-LetterGrade -Score $_.Score } |
        Sort-Object -Property Name |
        ForEach-Object { Write-Host ('{0}: {1}' -f $_.Name, ('#' * $_.Count)) }

    # The top half of the ranking, using a slice from 0 to the middle.
    $half = [math]::Ceiling($ranked.Count / 2)
    $topHalf = $ranked[0..($half - 1)] | ForEach-Object { $_.Name }
    Write-Host "`nTop half of the class: $($topHalf -join ', ')"
}

# ---- Main program ----
Write-Host '=== Grade Book ===' -ForegroundColor Cyan
Show-ArrayBasics
$students = Read-Students
Show-Report -Students $students
