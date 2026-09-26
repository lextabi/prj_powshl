<#
.SYNOPSIS
    Error Handling Demo - how PowerShell scripts survive bad input and failures.

.DESCRIPTION
    Walks through PowerShell's two kinds of errors and every tool for
    handling them, then finishes with an interactive calculator and age
    checker that never crash on bad input.

    Concepts shown:
      - non-terminating errors (the script keeps going) vs terminating errors (it stops)
      - -ErrorAction (SilentlyContinue, Stop) and -ErrorVariable
      - the automatic $Error list
      - try / catch / finally
      - catching specific exception types in separate catch blocks
      - $_ inside catch: .Exception.Message, .FullyQualifiedErrorId, line number
      - throw to raise your own errors, and Write-Error for softer ones
      - $ErrorActionPreference to change the default for a whole block

.EXAMPLE
    .\error_handling.ps1
#>

# Show-Section prints a heading so the output is easy to follow.
function Show-Section {
    param([string]$Title)
    Write-Host "`n=== $Title ===" -ForegroundColor Cyan
}

# ---------------------------------------------------------------------------
Show-Section '1. Non-terminating errors: the script keeps going'
# Most cmdlets report a problem and then CONTINUE. This is a non-terminating error.
# -ErrorAction SilentlyContinue hides the red message, and -ErrorVariable saves it for us.
Get-Item -Path 'C:\this\folder\does\not\exist' -ErrorAction SilentlyContinue -ErrorVariable missingError
Write-Host 'Still running after Get-Item failed.'
# The error was saved in $missingError (note: no $ inside -ErrorVariable).
Write-Host "Saved error message: $($missingError[0].Exception.Message)"
# $Error is an automatic list of recent errors. $Error[0] is the newest.
Write-Host "Errors recorded in `$Error so far: $($Error.Count)"

# ---------------------------------------------------------------------------
Show-Section '2. try/catch needs a TERMINATING error'
try {
    # Without -ErrorAction Stop, this error would NOT jump into catch.
    # Stop turns the non-terminating error into a terminating one.
    Get-Item -Path 'C:\this\folder\does\not\exist' -ErrorAction Stop
    # This line is skipped because the line above failed.
    Write-Host 'You will not see this.'
}
catch {
    # Inside catch, $_ is the error record that was caught.
    Write-Host "Caught: $($_.Exception.Message)" -ForegroundColor Yellow
    # FullyQualifiedErrorId is a stable ID, handy for logging and searching.
    Write-Host "Error ID: $($_.FullyQualifiedErrorId)"
    # InvocationInfo tells you WHERE it happened.
    Write-Host "Script line: $($_.InvocationInfo.ScriptLineNumber)"
}

# ---------------------------------------------------------------------------
Show-Section '3. Several catch blocks for different exception types'

# Test-Conversion tries to turn text into a number and shows which catch block ran.
function Test-Conversion {
    param([string]$Text, [int]$Divisor)
    try {
        # [int]::Parse throws a FormatException on text like 'abc'
        # and an OverflowException on numbers that are too big for an [int].
        $number = [int]::Parse($Text)
        # Dividing an integer by 0 throws a DivideByZeroException.
        $result = [int]($number / $Divisor)
        Write-Host "  '$Text' / $Divisor = $result" -ForegroundColor Green
    }
    # PowerShell picks the FIRST catch block whose type matches the error.
    catch [System.FormatException] {
        Write-Host "  '$Text' is not a number (FormatException)" -ForegroundColor Yellow
    }
    catch [System.OverflowException] {
        Write-Host "  '$Text' is too big for an [int] (OverflowException)" -ForegroundColor Yellow
    }
    catch [System.DivideByZeroException] {
        Write-Host "  Cannot divide '$Text' by zero (DivideByZeroException)" -ForegroundColor Yellow
    }
    # A catch with no type is the safety net for anything else.
    catch {
        Write-Host "  Something unexpected: $($_.Exception.GetType().Name)" -ForegroundColor Red
    }
}

Test-Conversion -Text '84' -Divisor 2
Test-Conversion -Text 'abc' -Divisor 2
Test-Conversion -Text '99999999999' -Divisor 2
Test-Conversion -Text '10' -Divisor 0

# ---------------------------------------------------------------------------
Show-Section '4. finally ALWAYS runs'
# A common real-world use: always close a file, even if reading it failed.
$reader = $null
try {
    Write-Host 'Opening a file that does not exist...'
    # .NET methods throw terminating errors, so try/catch sees them directly.
    $reader = [System.IO.StreamReader]::new('C:\missing\notes.txt')
}
catch [System.IO.DirectoryNotFoundException], [System.IO.FileNotFoundException] {
    # One catch block can handle several exception types, separated by commas.
    Write-Host "Could not open it: $($_.Exception.GetType().Name)" -ForegroundColor Yellow
}
finally {
    # finally runs whether the try worked or not, so cleanup code goes here.
    if ($reader) { $reader.Dispose() }
    Write-Host 'finally block ran: cleanup done.'
}

# ---------------------------------------------------------------------------
Show-Section '5. throw your own errors'

# Get-Discount throws when it gets a value that makes no sense.
function Get-Discount {
    param([double]$Price, [double]$Percent)
    if ($Percent -lt 0 -or $Percent -gt 100) {
        # throw stops the function immediately with a terminating error.
        # Throwing a .NET exception type lets callers catch it by type.
        throw [System.ArgumentOutOfRangeException]::new('Percent', "Discount must be 0-100, got $Percent.")
    }
    return $Price * (1 - $Percent / 100)
}

try {
    Write-Host ('20% off 500 = {0}' -f (Get-Discount -Price 500 -Percent 20))
    # This call throws, so the next Write-Host never runs.
    Write-Host ('150% off 500 = {0}' -f (Get-Discount -Price 500 -Percent 150))
}
catch [System.ArgumentOutOfRangeException] {
    Write-Host "Caught our own error: $($_.Exception.Message)" -ForegroundColor Yellow
}

# ---------------------------------------------------------------------------
Show-Section '6. Write-Error vs throw'

# Write-Error reports a problem but lets the caller decide whether to stop.
function Test-Positive {
    # [CmdletBinding()] makes this an "advanced function". That gives it the common
    # parameters like -ErrorAction and -ErrorVariable. Without it they are silently ignored!
    [CmdletBinding()]
    param([int]$Number)
    if ($Number -le 0) {
        # Non-terminating: the function reports and keeps going.
        Write-Error "$Number is not positive."
        return
    }
    Write-Host "$Number is positive."
}

# Each number is checked. The bad one reports an error, the rest still run.
foreach ($n in 5, -3, 8) {
    Test-Positive -Number $n -ErrorAction SilentlyContinue -ErrorVariable positiveError
    if ($positiveError) { Write-Host "Reported (not thrown): $($positiveError[0])" -ForegroundColor Yellow }
}

# ---------------------------------------------------------------------------
Show-Section '7. $ErrorActionPreference changes the default'
try {
    # Setting it to 'Stop' makes EVERY error in this scope terminating.
    # Many scripts put this at the top so no failure goes unnoticed.
    $ErrorActionPreference = 'Stop'
    Get-ChildItem -Path 'C:\no\such\place'
}
catch {
    Write-Host "With `$ErrorActionPreference = 'Stop', even Get-ChildItem is caught." -ForegroundColor Yellow
}
finally {
    # Put the setting back to the normal value.
    $ErrorActionPreference = 'Continue'
}

# ---------------------------------------------------------------------------
Show-Section '8. Try it yourself: a calculator that never crashes'

# Read-Number keeps asking until the text is a valid number.
function Read-Number {
    param([string]$Prompt)
    while ($true) {
        $text = Read-Host $Prompt
        try {
            # Casting with [double] throws if the text is not a number.
            # InvariantCulture means '2.5' is read the same way on every PC's region settings.
            return [double]::Parse($text, [System.Globalization.CultureInfo]::InvariantCulture)
        }
        catch {
            Write-Host "  '$text' is not a number, try again." -ForegroundColor Yellow
        }
    }
}

$a = Read-Number -Prompt 'First number'
$b = Read-Number -Prompt 'Divide it by'
try {
    # Dividing two [double] values by zero does NOT throw; it gives Infinity.
    # So we check ourselves and throw a clear error.
    if ($b -eq 0) { throw [System.DivideByZeroException]::new('You cannot divide by zero.') }
    Write-Host "Result: $($a / $b)" -ForegroundColor Green
}
catch [System.DivideByZeroException] {
    Write-Host $_.Exception.Message -ForegroundColor Yellow
}

# Read-Age uses throw inside the loop and catch to ask again.
function Read-Age {
    while ($true) {
        try {
            $text = Read-Host 'How old are you?'
            $age = 0
            if (-not [int]::TryParse($text, [ref]$age)) { throw "'$text' is not a whole number." }
            if ($age -lt 0 -or $age -gt 130) { throw "$age is not a realistic age." }
            return $age
        }
        catch {
            # A plain throw 'text' creates a RuntimeException whose message is that text.
            Write-Host "  $($_.Exception.Message)" -ForegroundColor Yellow
        }
    }
}

$age = Read-Age
Write-Host "In 10 years you will be $($age + 10)." -ForegroundColor Green
Write-Host "`nDone. The script handled every error without crashing."
