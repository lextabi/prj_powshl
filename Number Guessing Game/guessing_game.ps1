<#
.SYNOPSIS
    Number Guessing Game - guess the secret number with higher/lower hints.

.DESCRIPTION
    The computer picks a secret number and you try to guess it in as few
    tries as possible. Pick a difficulty, get hints, and play again.

    Concepts shown:
      - Get-Random to pick a random number
      - Read-Host to ask the user for input
      - switch for choosing between several options
      - while and do/while loops for the game loop
      - if / elseif / else for the hints
      - [int]::TryParse to check input safely without crashing
      - [PSCustomObject] to group related settings together

.EXAMPLE
    .\guessing_game.ps1
#>

# Get-Difficulty asks the player for a level and returns its settings.
function Get-Difficulty {
    Write-Host ''
    Write-Host 'Choose a difficulty:'
    Write-Host '  1) Easy   - 1 to 50,  10 tries'
    Write-Host '  2) Normal - 1 to 100,  7 tries'
    Write-Host '  3) Hard   - 1 to 500,  9 tries'

    # Keep asking until a valid choice is made. while ($true) loops until we return.
    while ($true) {
        # Read-Host shows a prompt and waits for the user to type something.
        $choice = Read-Host 'Your choice (1-3)'

        # switch compares $choice against each value and runs the matching block.
        # [PSCustomObject]@{ } builds a small object with named properties.
        switch ($choice) {
            '1' { return [PSCustomObject]@{ Name = 'Easy';   Max = 50;  Tries = 10 } }
            '2' { return [PSCustomObject]@{ Name = 'Normal'; Max = 100; Tries = 7 } }
            '3' { return [PSCustomObject]@{ Name = 'Hard';   Max = 500; Tries = 9 } }
            # default runs when nothing above matched.
            default { Write-Host 'Please type 1, 2 or 3.' -ForegroundColor Yellow }
        }
    }
}

# Read-Guess keeps asking until the player types a whole number in range.
function Read-Guess {
    param([int]$Max)

    while ($true) {
        $text = Read-Host "Your guess (1-$Max)"
        # $guess must exist before TryParse can fill it in.
        $guess = 0
        # TryParse returns $true/$false instead of crashing on text like 'abc'.
        # [ref] lets the method write the parsed number back into $guess.
        if (-not [int]::TryParse($text, [ref]$guess)) {
            Write-Host "'$text' is not a whole number." -ForegroundColor Yellow
        }
        elseif ($guess -lt 1 -or $guess -gt $Max) {
            Write-Host "Stay between 1 and $Max." -ForegroundColor Yellow
        }
        else {
            # A valid number: hand it back to the caller.
            return $guess
        }
    }
}

# Start-Round plays one full game and returns how many tries it took (0 = lost).
function Start-Round {
    param($Level)

    # Get-Random -Maximum is EXCLUSIVE, so we add 1 to include $Level.Max itself.
    $secret = Get-Random -Minimum 1 -Maximum ($Level.Max + 1)
    $triesUsed = 0

    Write-Host "`nI'm thinking of a number between 1 and $($Level.Max). You have $($Level.Tries) tries."

    # Loop while the player still has tries left.
    while ($triesUsed -lt $Level.Tries) {
        $guess = Read-Guess -Max $Level.Max
        # ++ adds 1 to the counter.
        $triesUsed++
        $left = $Level.Tries - $triesUsed

        if ($guess -eq $secret) {
            # -ForegroundColor changes the text colour in the console.
            Write-Host "Correct! You got it in $triesUsed tries." -ForegroundColor Green
            return $triesUsed
        }
        elseif ($guess -lt $secret) {
            Write-Host "Higher! ($left tries left)"
        }
        else {
            Write-Host "Lower! ($left tries left)"
        }
    }

    # We only reach this line if the while loop ran out of tries.
    Write-Host "Out of tries! The number was $secret." -ForegroundColor Red
    return 0
}

# ---- Main program ----
Write-Host '=== Number Guessing Game ===' -ForegroundColor Cyan

# A hashtable remembers the best score for each difficulty name.
$bestScores = @{}

# do { } while ( ) plays at least one round, then repeats while the answer is yes.
do {
    $level = Get-Difficulty
    $tries = Start-Round -Level $level

    # Only a win (tries greater than 0) can set a new best score.
    if ($tries -gt 0) {
        # ContainsKey checks if we already have a score for this level.
        if (-not $bestScores.ContainsKey($level.Name) -or $tries -lt $bestScores[$level.Name]) {
            $bestScores[$level.Name] = $tries
            Write-Host "New best score for $($level.Name)!" -ForegroundColor Green
        }
    }

    $again = Read-Host "`nPlay again? (y/n)"
# -eq is not case-sensitive in PowerShell, so 'Y' and 'y' both match.
} while ($again -eq 'y')

Write-Host "`n--- Best scores ---"
# If the hashtable is empty, .Count is 0.
if ($bestScores.Count -eq 0) {
    Write-Host 'No wins this time. Better luck next game!'
}
else {
    # GetEnumerator() turns the hashtable into Key/Value pairs we can loop over.
    foreach ($entry in $bestScores.GetEnumerator()) {
        Write-Host "$($entry.Key): $($entry.Value) tries"
    }
}
Write-Host 'Thanks for playing!'
