# Website Uptime Checker

Checks a list of websites **in parallel** with background jobs and reports whether each is up, its HTTP status code and its response time. It also shows how much time running in parallel saved. Results can be appended to a CSV to keep a history.

## Concepts shown

- `Start-Job`, `Wait-Job`, `Receive-Job`, `Remove-Job`
- passing values into a job with `-ArgumentList` (jobs cannot see your variables)
- `Invoke-WebRequest -UseBasicParsing`
- reading the status code from a failed request (404, 500...)
- enabling TLS 1.2 in Windows PowerShell 5.1
- `[System.Diagnostics.Stopwatch]` for timing
- `Export-Csv -Append`

## Run

From this folder:

```powershell
.\uptime_checker.ps1
.\uptime_checker.ps1 -Url https://github.com, https://example.com -LogCsv .\uptime_log.csv
```

## Sample output

```
Checking 7 site(s) in parallel...

  DOWN  404     384 ms  https://www.google.com/this-page-does-not-exist-404  (Not Found)
  DOWN    0    1284 ms  https://this-site-does-not-exist.invalid  (The remote name could not be resolved: 'this-site-...)
  UP    200    1225 ms  https://www.google.com
  UP    200    1320 ms  https://example.com
  UP    200    1642 ms  https://www.microsoft.com
  UP    200    1706 ms  https://github.com
  UP    200    1848 ms  https://en.wikipedia.org

5 of 7 site(s) up.
Wall-clock time: 3.2 s. One at a time the requests alone would take about 9.4 s.
```

Needs an internet connection. The two DOWN sites in the default list are there on purpose, to show failure handling.
