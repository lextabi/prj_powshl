<#
.SYNOPSIS
    Loops and Patterns - FizzBuzz, star shapes and a multiplication table.

.DESCRIPTION
    A tour of every kind of loop PowerShell has, used to print fun patterns.

    Concepts shown:
      - for loops (start, condition, step)
      - foreach loops and the range operator 1..10
      - ForEach-Object in the pipeline ($_ is the current item)
      - while and do/until loops
      - nested loops (a loop inside a loop)
      - break and continue
      - the % (modulo) operator, string multiplication ('*' * 5) and -join
      - the -f format operator for lining up columns

.EXAMPLE
    .\loops_patterns.ps1
    .\loops_patterns.ps1 -Size 7
#>

# param() at the top of a script declares the arguments it accepts.
# [int] makes sure the value is a whole number; = 5 is the default.
param([int]$Size = 5)

# Show-FizzBuzz uses a classic for loop with if / elseif / else.
function Show-FizzBuzz {
    # Functions have their own param() block, just like scripts.
    param([int]$Max = 15)

    # "`n" is PowerShell's newline character (the backtick is the escape character).
    Write-Host "`n--- FizzBuzz 1 to $Max (for loop) ---"
    # A for loop has three parts: start ($i = 1); keep going while ($i -le $Max); step ($i++).
    for ($i = 1; $i -le $Max; $i++) {
        # % gives the remainder of a division, so a remainder of 0 means "divisible by".
        # PowerShell compares with -eq (equal), -lt (less than), -le (less or equal) and so on.
        if ($i % 15 -eq 0) {
            Write-Host 'FizzBuzz'
        }
        elseif ($i % 3 -eq 0) {
            Write-Host 'Fizz'
        }
        elseif ($i % 5 -eq 0) {
            Write-Host 'Buzz'
        }
        else {
            # Anything that is not a multiple of 3 or 5 prints as the number itself.
            Write-Host $i
        }
    }
}

# Show-Triangle uses foreach over a range and string multiplication.
function Show-Triangle {
    param([int]$Height)

    Write-Host "`n--- Right triangle (foreach + range) ---"
    # 1..$Height creates the numbers 1, 2, 3 ... $Height. foreach visits each one.
    foreach ($row in 1..$Height) {
        # Multiplying a string repeats it: '*' * 3 gives '***'.
        Write-Host ('*' * $row)
    }
}

# Show-Pyramid combines spaces and stars so the shape is centred.
function Show-Pyramid {
    param([int]$Height)

    Write-Host "`n--- Pyramid (foreach + math) ---"
    foreach ($row in 1..$Height) {
        # The top rows need more spaces in front of them to push the stars to the middle.
        $spaces = ' ' * ($Height - $row)
        # Each row has an odd number of stars: 1, 3, 5, 7 ...
        $stars = '*' * (2 * $row - 1)
        # + joins (concatenates) two strings together.
        Write-Host ($spaces + $stars)
    }
}

# Show-MultiplicationTable shows nested loops: one loop for rows, one for columns.
function Show-MultiplicationTable {
    param([int]$Max)

    Write-Host "`n--- Multiplication table 1 to $Max (nested loops) ---"
    # The outer loop picks the row number.
    foreach ($row in 1..$Max) {
        # $line collects the text for one row before it is printed.
        $line = ''
        # The inner loop runs completely for EVERY row of the outer loop.
        foreach ($col in 1..$Max) {
            # '{0,4}' -f value right-aligns the value in a 4-character column.
            $line += '{0,4}' -f ($row * $col)
        }
        Write-Host $line
    }
}

# Show-WhileLoops compares while (checks first) with do/until (checks last).
function Show-WhileLoops {
    Write-Host "`n--- Countdown (while loop) ---"
    $count = 5
    # while checks the condition BEFORE each run, so it might run zero times.
    while ($count -gt 0) {
        Write-Host "$count..."
        # -- subtracts 1. Forgetting this line would make the loop run forever.
        $count--
    }
    Write-Host 'Lift off!'

    Write-Host "`n--- Doubling until over 100 (do/until loop) ---"
    $number = 1
    # do/until always runs at least ONCE, then stops as soon as the condition is true.
    do {
        Write-Host $number
        # *= is a shortcut for $number = $number * 2.
        $number *= 2
    } until ($number -gt 100)
}

# Show-BreakAndContinue shows how to skip an item or leave a loop early.
function Show-BreakAndContinue {
    Write-Host "`n--- Odd numbers only (continue) ---"
    # @() collects the results into an array so we can print them on one line.
    $odds = @()
    foreach ($n in 1..10) {
        # continue skips the rest of this pass and jumps to the next number.
        if ($n % 2 -eq 0) { continue }
        # += adds an item to the array.
        $odds += $n
    }
    # -join glues every array item together with the text in between.
    Write-Host ($odds -join ', ')

    Write-Host "`n--- First number divisible by both 7 and 4 (break) ---"
    foreach ($n in 1..100) {
        # -and means both sides must be true.
        if ($n % 7 -eq 0 -and $n % 4 -eq 0) {
            Write-Host "Found it: $n"
            # break stops the loop completely. No point checking the other numbers.
            break
        }
    }
}

# Show-PipelineLoop shows the PowerShell way: send items down the pipeline.
function Show-PipelineLoop {
    Write-Host "`n--- Squares (ForEach-Object in the pipeline) ---"
    # | (the pipe) sends each number to ForEach-Object one at a time.
    # Inside the { } block, $_ means "the current item".
    $squares = 1..8 | ForEach-Object { $_ * $_ }
    Write-Host ($squares -join ' ')

    Write-Host "`n--- Even numbers (Where-Object filter) ---"
    # Where-Object keeps only the items where the test in { } is true.
    $evens = 1..20 | Where-Object { $_ % 2 -eq 0 }
    Write-Host ($evens -join ' ')

    # Measure-Object can add up everything that comes down the pipeline.
    $total = (1..100 | Measure-Object -Sum).Sum
    Write-Host "Sum of 1 to 100: $total"
}

# Run every demo in order. Calling a function is just writing its name.
Show-FizzBuzz -Max 15
Show-Triangle -Height $Size
Show-Pyramid -Height $Size
Show-MultiplicationTable -Max $Size
Show-WhileLoops
Show-BreakAndContinue
Show-PipelineLoop
