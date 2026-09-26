<#
.SYNOPSIS
    Password Generator - makes secure random passwords and rates password strength.

.DESCRIPTION
    Option 1 generates passwords using a cryptographically secure random
    number generator (not Get-Random, which is predictable).
    Option 2 checks how strong a password is, reading it as hidden input.

    Concepts shown:
      - .NET classes from PowerShell: [System.Security.Cryptography.RandomNumberGenerator]
      - byte arrays and "rejection sampling" to get fair random numbers
      - char arrays, -join, and a Fisher-Yates shuffle
      - -cmatch (case-sensitive regex) to test for character types
      - Read-Host -AsSecureString and turning a SecureString back into text safely
      - Set-Clipboard to copy the result

.EXAMPLE
    .\password_tool.ps1
#>

# The character groups a password can be built from.
# Similar-looking characters like l, 1, O and 0 are left out so passwords are easier to read.
$Lower   = 'abcdefghijkmnpqrstuvwxyz'
$Upper   = 'ABCDEFGHJKLMNPQRSTUVWXYZ'
$Digits  = '23456789'
$Symbols = '!@#$%^&*-_=+?'

# One shared secure random generator for the whole script.
# ::Create() is a static method: it is called on the class itself, not on an object.
$Rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()

# Get-SecureRandomNumber returns a fair random whole number from 0 up to (not including) $Max.
function Get-SecureRandomNumber {
    param([int]$Max)

    # A byte array with room for 4 bytes = one 32-bit number.
    $bytes = [byte[]]::new(4)
    # Numbers at or above $limit are thrown away. Otherwise some results would come up
    # slightly more often than others (this is called "modulo bias").
    $limit = [uint32]::MaxValue - ([uint32]::MaxValue % $Max)
    do {
        # GetBytes fills the array with secure random bytes.
        $Rng.GetBytes($bytes)
        # BitConverter turns the 4 bytes into one unsigned 32-bit number.
        $value = [System.BitConverter]::ToUInt32($bytes, 0)
    } while ($value -ge $limit)
    # % keeps the result between 0 and $Max - 1.
    return [int]($value % $Max)
}

# New-Password builds a password with at least one character from each chosen group.
function New-Password {
    param(
        [int]$Length = 16,
        [bool]$UseSymbols = $true
    )

    # Build the list of groups to use. @() starts an empty array.
    $groups = @($Lower, $Upper, $Digits)
    if ($UseSymbols) { $groups += $Symbols }

    # -join '' glues every group into one big string of allowed characters.
    $allChars = $groups -join ''

    # A generic List of characters that we can add to.
    $chars = [System.Collections.Generic.List[char]]::new()

    # Step 1: one guaranteed character from each group.
    foreach ($group in $groups) {
        # A string can be indexed like an array: $group[3] is its 4th character.
        $chars.Add($group[(Get-SecureRandomNumber -Max $group.Length)])
    }

    # Step 2: fill the rest of the length from all allowed characters.
    while ($chars.Count -lt $Length) {
        $chars.Add($allChars[(Get-SecureRandomNumber -Max $allChars.Length)])
    }

    # Step 3: shuffle, so the guaranteed characters are not always at the start.
    # Fisher-Yates: walk backwards and swap each item with a random earlier (or same) one.
    for ($i = $chars.Count - 1; $i -gt 0; $i--) {
        $j = Get-SecureRandomNumber -Max ($i + 1)
        # PowerShell can swap two values in one line with multiple assignment.
        $chars[$i], $chars[$j] = $chars[$j], $chars[$i]
    }

    # Turn the list of characters back into a single string.
    return -join $chars
}

# Get-PasswordStrength scores a password and returns a result object.
function Get-PasswordStrength {
    param([string]$Password)

    # A few passwords that are always weak, no matter how they look.
    $common = 'password', '123456', '12345678', 'qwerty', 'letmein', 'admin', 'welcome', 'iloveyou'

    $score = 0
    # A List of tips to show the user.
    $tips = [System.Collections.Generic.List[string]]::new()

    # Length is the most important rule, so it is worth the most points.
    if ($Password.Length -ge 12) { $score += 2 }
    elseif ($Password.Length -ge 8) { $score += 1; $tips.Add('Use 12 or more characters.') }
    else { $tips.Add('Too short: use at least 12 characters.') }

    # -cmatch is the case-SENSITIVE version of -match. Plain -match would treat a-z and A-Z the same.
    if ($Password -cmatch '[a-z]') { $score++ } else { $tips.Add('Add lowercase letters.') }
    if ($Password -cmatch '[A-Z]') { $score++ } else { $tips.Add('Add uppercase letters.') }
    # \d means "any digit".
    if ($Password -match '\d') { $score++ } else { $tips.Add('Add numbers.') }
    # [^a-zA-Z0-9] means "any character that is NOT a letter or digit", so a symbol.
    if ($Password -match '[^a-zA-Z0-9]') { $score++ } else { $tips.Add('Add symbols like ! or #.') }

    # (.)\1\1 finds the same character three times in a row, like 'aaa' or '111'.
    if ($Password -match '(.)\1\1') { $score--; $tips.Add('Avoid repeating the same character.') }

    # -contains checks if the lowercase password is in the common list.
    if ($common -contains $Password.ToLower()) {
        $score = 0
        $tips.Add('This is one of the most common passwords. Never use it!')
    }

    # switch with conditions turns the score into a label.
    $rating = switch ($score) {
        { $_ -ge 6 } { 'Strong'; break }
        { $_ -ge 4 } { 'Medium'; break }
        default      { 'Weak' }
    }

    # Return everything in one object. [Math]::Max keeps the score from going below 0.
    return [PSCustomObject]@{
        Score  = [Math]::Max(0, $score)
        Rating = $rating
        Tips   = $tips
    }
}

# ConvertFrom-SecureStringToPlainText reads the text back out of a SecureString.
function ConvertFrom-SecureStringToPlainText {
    param([securestring]$Secure)
    # SecureStringToBSTR copies the secret into unmanaged memory and gives us a pointer to it.
    $pointer = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($Secure)
    try {
        # PtrToStringBSTR reads the text from that memory.
        return [Runtime.InteropServices.Marshal]::PtrToStringBSTR($pointer)
    }
    finally {
        # Always wipe and free the memory, even if something failed.
        [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($pointer)
    }
}

# Invoke-Generator asks for options and prints some passwords.
function Invoke-Generator {
    $length = 16
    $text = Read-Host 'Password length (8-64, Enter for 16)'
    # Only replace the default if a valid number was typed.
    if ($text) {
        if (-not [int]::TryParse($text, [ref]$length) -or $length -lt 8 -or $length -gt 64) {
            Write-Host 'Using 16 (length must be a number from 8 to 64).' -ForegroundColor Yellow
            $length = 16
        }
    }
    # -ne 'n' means "anything except n", so symbols are on by default.
    $useSymbols = (Read-Host 'Include symbols? (Y/n)') -ne 'n'

    Write-Host "`nHere are 5 passwords to choose from:"
    # 1..5 | ForEach-Object runs the block five times.
    $passwords = 1..5 | ForEach-Object { New-Password -Length $length -UseSymbols $useSymbols }
    $number = 1
    foreach ($p in $passwords) {
        $rating = (Get-PasswordStrength -Password $p).Rating
        Write-Host ('  {0}) {1}   [{2}]' -f $number, $p, $rating) -ForegroundColor Green
        $number++
    }

    $pick = Read-Host 'Copy one to the clipboard? Type its number (or Enter to skip)'
    $index = 0
    if ([int]::TryParse($pick, [ref]$index) -and $index -ge 1 -and $index -le 5) {
        # Set-Clipboard puts text on the Windows clipboard, ready to paste.
        Set-Clipboard -Value $passwords[$index - 1]
        Write-Host 'Copied!' -ForegroundColor Green
    }
}

# Invoke-Checker reads a password without showing it and rates it.
function Invoke-Checker {
    # -AsSecureString shows * instead of the characters you type.
    $secure = Read-Host 'Type a password to check (it will be hidden)' -AsSecureString
    $plain = ConvertFrom-SecureStringToPlainText -Secure $secure
    $result = Get-PasswordStrength -Password $plain

    # Pick a colour to match the rating.
    $color = switch ($result.Rating) { 'Strong' { 'Green' } 'Medium' { 'Yellow' } default { 'Red' } }
    Write-Host "`nStrength: $($result.Rating) (score $($result.Score) of 6)" -ForegroundColor $color
    foreach ($tip in $result.Tips) { Write-Host "  - $tip" }

    # Clear the plain text copy from our variable as soon as we are done.
    $plain = $null
}

# ---- Main program ----
Write-Host '=== Password Tool ===' -ForegroundColor Cyan
while ($true) {
    Write-Host "`n1) Generate passwords   2) Check a password   0) Quit"
    switch (Read-Host 'Choose') {
        '1' { Invoke-Generator }
        '2' { Invoke-Checker }
        '0' {
            # Dispose releases the random generator's resources when we are finished.
            $Rng.Dispose()
            return
        }
        default { Write-Host 'Please choose 1, 2 or 0.' -ForegroundColor Yellow }
    }
}
