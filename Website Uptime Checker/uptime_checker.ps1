<#
.SYNOPSIS
    Website Uptime Checker - checks many websites at the same time using background jobs.

.DESCRIPTION
    Sends a web request to every URL in parallel, then reports whether each
    site is up, its HTTP status code and how long it took to answer.
    It also shows how much time running in parallel saved.

    Concepts shown:
      - Start-Job, Wait-Job, Receive-Job and Remove-Job (background jobs)
      - passing values into a job with -ArgumentList and param()
      - Invoke-WebRequest (with -UseBasicParsing for Windows PowerShell 5.1)
      - [System.Diagnostics.Stopwatch] to time things precisely
      - reading the HTTP status code from a failed request
      - forcing TLS 1.2 on older .NET versions
      - Export-Csv -Append to build a history log over time

.PARAMETER Url
    One or more addresses to check.

.PARAMETER TimeoutSec
    How long to wait for each site before giving up.

.PARAMETER LogCsv
    Optional CSV file to append the results to, for keeping a history.

.EXAMPLE
    .\uptime_checker.ps1
.EXAMPLE
    .\uptime_checker.ps1 -Url https://github.com, https://example.com -LogCsv .\uptime_log.csv
#>

param(
    # [string[]] accepts one or many URLs separated by commas.
    [string[]]$Url = @(
        'https://www.google.com',
        'https://github.com',
        'https://www.microsoft.com',
        'https://example.com',
        'https://en.wikipedia.org',
        # This address can never resolve (.invalid is reserved), so it shows a DOWN result.
        'https://this-site-does-not-exist.invalid',
        # A page that does not exist on a real site returns a 404 status code.
        'https://www.google.com/this-page-does-not-exist-404'
    ),
    [ValidateRange(1, 120)]
    [int]$TimeoutSec = 15,
    [string]$LogCsv
)

# $checkSite is a script block: a piece of code stored in a variable.
# Each background job runs this same code with a different URL.
$checkSite = {
    # A job runs in a SEPARATE PowerShell process, so it cannot see our variables.
    # Everything it needs must be passed in through param() and -ArgumentList.
    param([string]$Address, [int]$Timeout)

    # Windows PowerShell 5.1 (.NET Framework) may default to old TLS versions that
    # many sites now reject. This turns TLS 1.2 on for this process.
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

    # A Stopwatch measures elapsed time very accurately.
    $timer = [System.Diagnostics.Stopwatch]::StartNew()
    try {
        # -UseBasicParsing avoids needing Internet Explorer's engine in 5.1 (and is faster).
        $response = Invoke-WebRequest -Uri $Address -UseBasicParsing -TimeoutSec $Timeout -ErrorAction Stop
        $status = [int]$response.StatusCode
        $detail = 'OK'
    }
    catch {
        # A 404 or 500 still means the server answered. Its code is inside the exception.
        if ($_.Exception.Response) {
            $status = [int]$_.Exception.Response.StatusCode
            $detail = [string]$_.Exception.Response.StatusDescription
        }
        else {
            # No response at all: DNS failure, timeout, refused connection...
            $status = 0
            $detail = $_.Exception.Message
        }
    }
    $timer.Stop()

    # Whatever the job outputs is sent back to us through Receive-Job.
    [PSCustomObject]@{
        Url        = $Address
        # 2xx and 3xx codes mean the site is working.
        Up         = ($status -ge 200 -and $status -lt 400)
        StatusCode = $status
        Ms         = $timer.ElapsedMilliseconds
        Detail     = $detail
    }
}

# ---- Main program ----
Write-Host '=== Website Uptime Checker ===' -ForegroundColor Cyan
Write-Host "Checking $($Url.Count) site(s) in parallel...`n"

$totalTimer = [System.Diagnostics.Stopwatch]::StartNew()

# Start one background job per URL. Start-Job returns immediately, so they all run at once.
$jobs = foreach ($address in $Url) {
    Start-Job -ScriptBlock $checkSite -ArgumentList $address, $TimeoutSec
}

# Wait-Job pauses until every job is finished (or the overall time limit is reached).
# Starting each job's process takes a few seconds, so allow extra time on top of the timeout.
$null = $jobs | Wait-Job -Timeout ($TimeoutSec + 30)

# Receive-Job collects the output of each job.
# Objects come back "serialized" with extra properties (RunspaceId, PSComputerName...),
# so Select-Object keeps only the ones we created.
$results = $jobs | Receive-Job | Select-Object Url, Up, StatusCode, Ms, Detail

# Jobs stay in memory until removed. -Force also removes any that are still running.
$jobs | Remove-Job -Force
$totalTimer.Stop()

# Show each result, green for up and red for down.
foreach ($r in ($results | Sort-Object Up, Ms)) {
    if ($r.Up) {
        Write-Host ('  UP    {0,3}  {1,6} ms  {2}' -f $r.StatusCode, $r.Ms, $r.Url) -ForegroundColor Green
    }
    else {
        # Shorten long error messages so the line stays readable.
        $why = if ($r.Detail.Length -gt 50) { $r.Detail.Substring(0, 50) + '...' } else { $r.Detail }
        Write-Host ('  DOWN  {0,3}  {1,6} ms  {2}  ({3})' -f $r.StatusCode, $r.Ms, $r.Url, $why) -ForegroundColor Red
    }
}

# Summary numbers.
$upCount = @($results | Where-Object Up).Count
$sumMs = ($results | Measure-Object -Property Ms -Sum).Sum
Write-Host ("`n{0} of {1} site(s) up." -f $upCount, $results.Count)
Write-Host ('Wall-clock time: {0:N1} s. One at a time the requests alone would take about {1:N1} s.' -f $totalTimer.Elapsed.TotalSeconds, ($sumMs / 1000))

# Append to a CSV log if requested. -Append adds rows instead of replacing the file.
if ($LogCsv) {
    $results | Select-Object @{ Name = 'Checked'; Expression = { Get-Date -Format 's' } }, Url, Up, StatusCode, Ms |
        Export-Csv -Path $LogCsv -Append -NoTypeInformation -Encoding UTF8
    Write-Host "Results appended to $LogCsv" -ForegroundColor Green
}
