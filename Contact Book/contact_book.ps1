<#
.SYNOPSIS
    Contact Book - add, search, edit and delete contacts from a menu.

.DESCRIPTION
    Keeps contacts in a hashtable (PowerShell's dictionary), where the key is
    the contact's name and the value is an object holding phone and email.

    Concepts shown:
      - hashtables: @{}, adding, reading, updating and removing keys
      - .ContainsKey(), .Keys, .Count and .GetEnumerator()
      - hashtable keys are case-insensitive by default
      - [ordered] hashtables that keep their insertion order
      - [PSCustomObject] values and Format-Table for display
      - -like with * wildcards for searching
      - -match with a regular expression to validate an email
      - a menu loop built with while + switch (CRUD: Create, Read, Update, Delete)

.EXAMPLE
    .\contact_book.ps1
#>

# $contacts is the main hashtable. Written with @{ } and starting with a few entries.
# Each value is a [PSCustomObject] so it can hold several fields.
$contacts = @{
    'Ana Cruz'  = [PSCustomObject]@{ Name = 'Ana Cruz';  Phone = '0917-555-0101'; Email = 'ana@example.com' }
    'Ben Reyes' = [PSCustomObject]@{ Name = 'Ben Reyes'; Phone = '0918-555-0202'; Email = 'ben@example.com' }
}

# Show-Menu prints the list of choices.
function Show-Menu {
    Write-Host ''
    Write-Host '===== Contact Book =====' -ForegroundColor Cyan
    # $contacts.Count is the number of keys in the hashtable.
    Write-Host "($($contacts.Count) contacts saved)"
    Write-Host '1) View all contacts'
    Write-Host '2) Add a contact'
    Write-Host '3) Search'
    Write-Host '4) Edit a contact'
    Write-Host '5) Delete a contact'
    Write-Host '6) Hashtable tricks demo'
    Write-Host '0) Quit'
}

# Test-Email checks the email format with a regular expression.
function Test-Email {
    param([string]$Email)
    # -match tests text against a regex pattern:
    #   ^ start, [^@\s]+ one or more non-space/non-@ characters, @, a dot, then the end $.
    return $Email -match '^[^@\s]+@[^@\s]+\.[^@\s]+$'
}

# Read-Email asks until the email looks valid. An empty answer keeps $Current.
function Read-Email {
    param([string]$Current = '')

    while ($true) {
        $email = Read-Host 'Email'
        # Blank input means "keep the old value" when editing.
        if ([string]::IsNullOrWhiteSpace($email) -and $Current) { return $Current }
        if (Test-Email -Email $email) { return $email.Trim() }
        Write-Host 'That does not look like an email address (example: name@site.com).' -ForegroundColor Yellow
    }
}

# Show-Contacts prints every contact sorted by name, as a table.
function Show-Contacts {
    if ($contacts.Count -eq 0) {
        Write-Host 'The contact book is empty.'
        return
    }
    # .Values gives just the objects (without the keys).
    # Format-Table lines them up in columns, and Out-Host sends the table to the screen.
    $contacts.Values | Sort-Object -Property Name | Format-Table -AutoSize | Out-Host
}

# Add-Contact creates a new key in the hashtable.
function Add-Contact {
    $name = (Read-Host 'Name').Trim()
    if (-not $name) {
        Write-Host 'Name cannot be empty.' -ForegroundColor Yellow
        return
    }
    # ContainsKey stops us from silently overwriting someone.
    # The check ignores upper/lower case, so 'ana cruz' matches 'Ana Cruz'.
    if ($contacts.ContainsKey($name)) {
        Write-Host "$name is already in the contact book. Use Edit instead." -ForegroundColor Yellow
        return
    }
    $phone = Read-Host 'Phone'
    $email = Read-Email

    # Assigning to a new key adds it: $table[key] = value.
    $contacts[$name] = [PSCustomObject]@{ Name = $name; Phone = $phone; Email = $email }
    Write-Host "Added $name." -ForegroundColor Green
}

# Find-Contact searches names, phones and emails for the search text.
function Find-Contact {
    $term = Read-Host 'Search for'
    # -like uses wildcards: * means "any characters", so *term* means "contains term".
    # Where-Object checks all three fields with -or.
    $found = @($contacts.Values | Where-Object {
        $_.Name -like "*$term*" -or $_.Phone -like "*$term*" -or $_.Email -like "*$term*"
    })

    if ($found.Count -eq 0) {
        Write-Host "No contacts match '$term'."
    }
    else {
        Write-Host "$($found.Count) match(es):"
        $found | Format-Table -AutoSize | Out-Host
    }
}

# Edit-Contact updates the fields of an existing contact.
function Edit-Contact {
    $name = Read-Host 'Name of the contact to edit'
    if (-not $contacts.ContainsKey($name)) {
        Write-Host "No contact called '$name'." -ForegroundColor Yellow
        return
    }

    # Reading a value: $table[key] returns the object stored under that key.
    $contact = $contacts[$name]
    Write-Host "Press Enter to keep the current value."

    $phone = Read-Host "Phone [$($contact.Phone)]"
    # Only replace the phone if something was typed.
    if ($phone) { $contact.Phone = $phone }

    Write-Host "Current email: $($contact.Email)"
    # Objects are passed by reference, so changing $contact changes the one in the hashtable.
    $contact.Email = Read-Email -Current $contact.Email
    Write-Host "Updated $($contact.Name)." -ForegroundColor Green
}

# Remove-Contact deletes a key after asking for confirmation.
function Remove-Contact {
    $name = Read-Host 'Name of the contact to delete'
    if (-not $contacts.ContainsKey($name)) {
        Write-Host "No contact called '$name'." -ForegroundColor Yellow
        return
    }
    $sure = Read-Host "Really delete $($contacts[$name].Name)? (y/n)"
    if ($sure -eq 'y') {
        # .Remove(key) deletes the key and its value.
        $contacts.Remove($name)
        Write-Host 'Deleted.' -ForegroundColor Green
    }
    else {
        Write-Host 'Nothing was deleted.'
    }
}

# Show-HashtableTricks demonstrates a few extra hashtable features.
function Show-HashtableTricks {
    Write-Host "`n--- Normal hashtable: order is NOT guaranteed ---"
    $normal = @{ first = 1; second = 2; third = 3; fourth = 4 }
    # .Keys lists every key. The order may differ from how you typed them.
    Write-Host ($normal.Keys -join ', ')

    Write-Host "`n--- [ordered] hashtable keeps insertion order ---"
    $ordered = [ordered]@{ first = 1; second = 2; third = 3; fourth = 4 }
    Write-Host ($ordered.Keys -join ', ')

    Write-Host "`n--- Keys ignore upper/lower case ---"
    # 'ANA CRUZ' finds the 'Ana Cruz' key.
    Write-Host "`$contacts.ContainsKey('ANA CRUZ') = $($contacts.ContainsKey('ANA CRUZ'))"

    Write-Host "`n--- Dot notation works too ---"
    $settings = @{ Theme = 'Dark'; FontSize = 12 }
    # $table.Key is the same as $table['Key'].
    $settings.FontSize = 14
    Write-Host "Theme = $($settings.Theme), FontSize = $($settings['FontSize'])"

    Write-Host "`n--- Looping over key/value pairs ---"
    # GetEnumerator() gives each entry with .Key and .Value properties.
    $settings.GetEnumerator() | Sort-Object Key | ForEach-Object {
        Write-Host "$($_.Key) -> $($_.Value)"
    }

    Write-Host "`n--- Splatting: a hashtable as command parameters ---"
    # @params (with @ instead of $) passes each key as a -Parameter to the command.
    $params = @{ Object = 'Hello from splatting!'; ForegroundColor = 'Magenta' }
    Write-Host @params
}

# ---- Main program: the menu loop ----
$running = $true
while ($running) {
    Show-Menu
    $choice = Read-Host 'Choose'
    # switch runs the block that matches the user's choice.
    switch ($choice) {
        '1' { Show-Contacts }
        '2' { Add-Contact }
        '3' { Find-Contact }
        '4' { Edit-Contact }
        '5' { Remove-Contact }
        '6' { Show-HashtableTricks }
        '0' { $running = $false }
        default { Write-Host 'Please choose a number from the menu.' -ForegroundColor Yellow }
    }
}
Write-Host 'Goodbye!'
