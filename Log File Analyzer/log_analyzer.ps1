<#
.SYNOPSIS
    Log File Analyzer - parses a log file with regex and summarises what happened.

.DESCRIPTION
    Reads a log where every line looks like:
        2026-06-25 14:03:22 [ERROR] (Database) Connection timeout after 30s
    and reports: lines per level, errors per source, errors per hour as a text
    bar chart, the most common error messages, and the lines around the first
    CRITICAL entry.

    If no log is given, a sample app.log is generated next to the script.

    Concepts shown:
      - regular expressions with named groups (?<name>...)
      - -match and the automatic $Matches hashtable
      - Select-String: -Pattern, -Context, and reading its .Matches
      - Group-Object, Sort-Object and Select-Object -First for "top N" lists
      - [System.Text.StringBuilder] to build a large file quickly
      - Get-Random -SetSeed so the sample log is the same every time
      - [ValidateSet()] on a script parameter

.PARAMETER LogPath
    The log file to analyse. Defaults to app.log next to the script.

.PARAMETER Level
    Show the lines around the first entry of this level. Defaults to CRITICAL.

.EXAMPLE
    .\log_analyzer.ps1
.EXAMPLE
    .\log_analyzer.ps1 -Level CRITICAL
#>

param(
    [string]$LogPath = (Join-Path $PSScriptRoot 'app.log'),
    # ValidateSet only allows these values, and gives Tab-completion for free.
    [ValidateSet('INFO', 'WARN', 'ERROR', 'CRITICAL')]
    [string]$Level = 'CRITICAL'
)

# The pattern for one log line. Each (?<name>...) is a NAMED group we can read later.
#   ^            start of the line
#   \S+          one or more non-space characters (the date)
#   \d{2}        exactly two digits (the hour)
#   \[ \]        literal square brackets (escaped with \ because [ ] mean something in regex)
#   [^)]+        one or more characters that are not a closing bracket
#   .+           the rest of the line
#   $            end of the line
$LinePattern = '^(?<date>\S+) (?<time>(?<hour>\d{2}):\d{2}:\d{2}) \[(?<level>\w+)\] \((?<source>[^)]+)\) (?<message>.+)$'

# New-SampleLog writes a realistic-looking log file with a fixed random seed.
function New-SampleLog {
    param([string]$Path)

    # -SetSeed makes Get-Random return the same "random" sequence every run.
    $null = Get-Random -SetSeed 2026

    $sources = 'WebServer', 'Database', 'Auth', 'Payments', 'Scheduler'
    $info = 'Request completed', 'User logged in', 'Cache refreshed', 'Job finished', 'Health check OK'
    $warn = 'Slow response (2.4s)', 'Retrying request', 'Disk usage at 85%', 'Deprecated API called'
    $errors = 'Connection timeout after 30s', 'Invalid token', 'Payment declined by gateway', 'Null reference in handler', 'Deadlock detected'

    # StringBuilder is much faster than += on a string when adding thousands of lines.
    $builder = [System.Text.StringBuilder]::new()
    $time = [datetime]'2026-06-25 08:00:00'

    foreach ($i in 1..600) {
        # Move the clock forward by 10 to 90 seconds.
        $time = $time.AddSeconds((Get-Random -Minimum 10 -Maximum 90))
        # Errors are more common in the afternoon, to make the chart interesting.
        $roll = Get-Random -Maximum 100
        $errorChance = if ($time.Hour -ge 14 -and $time.Hour -le 16) { 25 } else { 8 }

        # Decide the level with if/elseif, then pick a matching message.
        if ($roll -lt 1) { $lvl = 'CRITICAL'; $msg = 'Service crashed: out of memory' }
        elseif ($roll -lt 1 + $errorChance) { $lvl = 'ERROR'; $msg = Get-Random -InputObject $errors }
        elseif ($roll -lt 15 + $errorChance) { $lvl = 'WARN'; $msg = Get-Random -InputObject $warn }
        else { $lvl = 'INFO'; $msg = Get-Random -InputObject $info }

        $source = Get-Random -InputObject $sources
        # AppendLine adds the text plus a new line. [void] hides the object it returns.
        [void]$builder.AppendLine(('{0:yyyy-MM-dd HH:mm:ss} [{1}] ({2}) {3}' -f $time, $lvl, $source, $msg))
    }

    # Add one line that does NOT follow the format, to show how bad lines are handled.
    [void]$builder.AppendLine('--- log rotated by admin ---')

    Set-Content -Path $Path -Value $builder.ToString() -Encoding UTF8
    Write-Host "Created a sample log: $Path" -ForegroundColor Yellow
}

# ---- Main program ----
Write-Host '=== Log File Analyzer ===' -ForegroundColor Cyan
if (-not (Test-Path $LogPath)) { New-SampleLog -Path $LogPath }

# --- A quick look at -match and $Matches on one line ---
$firstLine = Get-Content -Path $LogPath -TotalCount 1
Write-Host "`nFirst line: $firstLine"
# -match returns $true/$false AND fills the automatic $Matches hashtable.
if ($firstLine -match $LinePattern) {
    Write-Host "  `$Matches['level']  = $($Matches['level'])"
    Write-Host "  `$Matches.source    = $($Matches.source)"
    Write-Host "  `$Matches.message   = $($Matches.message)"
}

# --- Parse the whole file with Select-String ---
# Select-String reads the file and returns only the lines that match the pattern.
# Each result keeps the regex match in .Matches, so the named groups are still available.
$entries = Select-String -Path $LogPath -Pattern $LinePattern | ForEach-Object {
    # .Groups['name'].Value reads a named group from the match.
    $groups = $_.Matches[0].Groups
    [PSCustomObject]@{
        LineNumber = $_.LineNumber
        Time       = [datetime]"$($groups['date'].Value) $($groups['time'].Value)"
        Hour       = [int]$groups['hour'].Value
        Level      = $groups['level'].Value
        Source     = $groups['source'].Value
        Message    = $groups['message'].Value
    }
}

# Count all lines to find the ones that did not match the pattern.
$totalLines = (Get-Content -Path $LogPath | Where-Object { $_.Trim() }).Count
Write-Host "`nParsed $($entries.Count) of $totalLines lines ($($totalLines - $entries.Count) did not match the format)."
Write-Host "From $($entries[0].Time) to $($entries[-1].Time)"

# --- Lines per level ---
Write-Host "`n--- Lines per level ---"
# Group-Object -NoElement only keeps the counts, which saves memory on big logs.
$entries | Group-Object -Property Level -NoElement | Sort-Object Count -Descending |
    ForEach-Object { Write-Host ('{0,-9} {1,5}' -f $_.Name, $_.Count) }

# The rest of the report is about problems, so keep only ERROR and CRITICAL lines.
# -in checks whether the value is one of the items in the list.
$problems = @($entries | Where-Object { $_.Level -in 'ERROR', 'CRITICAL' })

# --- Errors per source ---
Write-Host "`n--- Errors per source ---"
$problems | Group-Object Source -NoElement | Sort-Object Count -Descending |
    ForEach-Object { Write-Host ('{0,-10} {1,4}' -f $_.Name, $_.Count) }

# --- Errors per hour as a bar chart ---
Write-Host "`n--- Errors per hour ---"
$perHour = $problems | Group-Object Hour -NoElement | Sort-Object { [int]$_.Name }
foreach ($hour in $perHour) {
    # '#' * count draws the bar. {0:D2} pads the hour with a zero, like 09.
    Write-Host ('{0:D2}:00  {1,3}  {2}' -f [int]$hour.Name, $hour.Count, ('#' * $hour.Count)) -ForegroundColor Red
}

# --- Top 3 error messages ---
Write-Host "`n--- Most common error messages ---"
$problems | Group-Object Message -NoElement | Sort-Object Count -Descending | Select-Object -First 3 |
    ForEach-Object { Write-Host ('{0,3}x  {1}' -f $_.Count, $_.Name) }

# --- Context around the first line of the chosen level ---
Write-Host "`n--- Lines around the first [$Level] entry ---"
# -SimpleMatch searches for plain text, not a regex. -Context 2,2 includes 2 lines before and after.
# -List stops after the first match.
$hit = Select-String -Path $LogPath -Pattern "[$Level]" -SimpleMatch -Context 2, 2 -List
if ($hit) {
    # .Context.PreContext and .PostContext hold the surrounding lines.
    $hit.Context.PreContext | ForEach-Object { Write-Host "   $_" -ForegroundColor DarkGray }
    Write-Host ">> $($hit.Line)" -ForegroundColor Yellow
    $hit.Context.PostContext | ForEach-Object { Write-Host "   $_" -ForegroundColor DarkGray }
}
else {
    Write-Host "No [$Level] entries found."
}
