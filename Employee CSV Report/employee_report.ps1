<#
.SYNOPSIS
    Employee CSV Report - reads a CSV of employees and builds summary reports.

.DESCRIPTION
    Loads employees from a CSV file, then answers common questions:
    headcount and salary per department, top earners, who has been here the
    longest, and recent hires. The department summary is exported to a new CSV.

    If no CSV is given, a sample employees.csv is created next to the script.

    Concepts shown:
      - Import-Csv (every row becomes an object, every column a property)
      - Export-Csv -NoTypeInformation
      - a here-string @' '@ for multi-line text
      - Group-Object + Measure-Object for "group by" reports
      - calculated properties @{ Name = ...; Expression = { ... } }
      - casting text to [decimal] and [datetime] (CSV values are always text)
      - Sort-Object on several properties, Select-Object -First
      - Format-Table for tidy console output

.PARAMETER CsvPath
    The employee CSV to read. Columns: Name, Department, Title, Salary, HireDate (yyyy-MM-dd).

.EXAMPLE
    .\employee_report.ps1
.EXAMPLE
    .\employee_report.ps1 -CsvPath .\my_team.csv
#>

param(
    # Default to employees.csv next to this script.
    [string]$CsvPath = (Join-Path $PSScriptRoot 'employees.csv')
)

# New-SampleCsv writes a small sample file so the script works straight away.
function New-SampleCsv {
    param([string]$Path)

    # A here-string starts with @' and ends with '@ on its own line.
    # Everything in between is kept exactly as typed, including new lines.
    $sample = @'
Name,Department,Title,Salary,HireDate
Ana Cruz,Engineering,Senior Developer,98000,2018-03-12
Ben Reyes,Engineering,Developer,72000,2021-07-01
Cara Lim,Engineering,QA Engineer,65000,2023-01-16
Dan Ortiz,Sales,Account Manager,61000,2019-11-04
Eva Santos,Sales,Sales Representative,48000,2024-02-19
Finn Garcia,Sales,Sales Representative,47000,2025-05-05
Gia Tan,Marketing,Marketing Lead,70000,2017-08-21
Hugo Diaz,Marketing,Content Writer,45000,2022-09-12
Ivy Navarro,HR,HR Manager,68000,2016-04-11
Jon Mendoza,HR,Recruiter,50000,2024-10-07
Kai Flores,Engineering,DevOps Engineer,88000,2020-06-15
Lea Ramos,Finance,Accountant,58000,2019-01-28
'@
    Set-Content -Path $Path -Value $sample -Encoding UTF8
    Write-Host "Created a sample file: $Path" -ForegroundColor Yellow
}

# Import-Employee reads the CSV and converts the text columns to real types.
function Import-Employee {
    param([string]$Path)

    # Import-Csv reads EVERYTHING as text, so '98000' is a string, not a number.
    # Select-Object with calculated properties converts each column to the right type.
    Import-Csv -Path $Path | Select-Object -Property Name, Department, Title,
        # A calculated property is a hashtable with a Name and an Expression script block.
        @{ Name = 'Salary'; Expression = { [decimal]$_.Salary } },
        # ParseExact reads the date in the exact format we expect, on any PC region setting.
        @{ Name = 'HireDate'; Expression = { [datetime]::ParseExact($_.HireDate, 'yyyy-MM-dd', [cultureinfo]::InvariantCulture) } },
        # New columns can be calculated too: years since the hire date, with 1 decimal place.
        @{ Name = 'Years'; Expression = { [math]::Round(((Get-Date) - [datetime]::ParseExact($_.HireDate, 'yyyy-MM-dd', [cultureinfo]::InvariantCulture)).TotalDays / 365.25, 1) } }
}

# ---- Main program ----
Write-Host '=== Employee CSV Report ===' -ForegroundColor Cyan

# Create the sample only if the default file is missing.
if (-not (Test-Path -Path $CsvPath)) {
    New-SampleCsv -Path $CsvPath
}

try {
    # @() makes sure we always have an array, even for a one-row file.
    $employees = @(Import-Employee -Path $CsvPath)
}
catch {
    # A bad salary or date in the file lands here instead of crashing the script.
    Write-Host "Could not read ${CsvPath}: $($_.Exception.Message)" -ForegroundColor Red
    return
}

# Measure-Object gives totals for the whole company in one call.
$totals = $employees | Measure-Object -Property Salary -Sum -Average
Write-Host ("Employees: {0}   Total payroll: {1:N0}   Average salary: {2:N0}" -f $totals.Count, $totals.Sum, $totals.Average)

# --- Report 1: per department ---
Write-Host "`n--- By department ---"
# Group-Object puts rows with the same Department into one group.
# Each group has .Name (the department) and .Group (the employees in it).
$byDepartment = $employees | Group-Object -Property Department | ForEach-Object {
    # Measure only the employees inside this group.
    $stats = $_.Group | Measure-Object -Property Salary -Sum -Average -Maximum
    # Output one summary object per department.
    [PSCustomObject]@{
        Department = $_.Name
        Headcount  = $_.Count
        TotalPay   = $stats.Sum
        AveragePay = [math]::Round($stats.Average, 0)
        HighestPay = $stats.Maximum
    }
} | Sort-Object -Property TotalPay -Descending

# Out-Host sends the table to the screen right now (instead of at the very end).
$byDepartment | Format-Table -AutoSize | Out-Host

# --- Report 2: top earners ---
Write-Host '--- Top 3 earners ---'
# Sort by salary (highest first), then take the first 3.
$employees |
    Sort-Object -Property Salary -Descending |
    Select-Object -First 3 -Property Name, Title, @{ Name = 'Salary'; Expression = { '{0:N0}' -f $_.Salary } } |
    Format-Table -AutoSize | Out-Host

# --- Report 3: longest serving per department ---
Write-Host '--- Longest serving in each department ---'
$employees | Group-Object Department | ForEach-Object {
    # Sort each group by hire date (oldest first) and keep the first person.
    $_.Group | Sort-Object HireDate | Select-Object -First 1
} | Sort-Object Years -Descending |
    Format-Table Department, Name, @{ Name = 'Hired'; Expression = { $_.HireDate.ToString('yyyy-MM-dd') } }, Years -AutoSize |
    Out-Host

# --- Report 4: recent hires ---
# AddYears(-2) gives the date exactly two years ago.
$cutoff = (Get-Date).AddYears(-2)
Write-Host "--- Hired in the last 2 years (since $($cutoff.ToString('yyyy-MM-dd'))) ---"
$recent = @($employees | Where-Object { $_.HireDate -ge $cutoff } | Sort-Object HireDate)
if ($recent.Count -eq 0) {
    Write-Host 'Nobody.'
}
else {
    # Sorting on two properties: first by Department, then by Name inside each department.
    $recent | Sort-Object Department, Name |
        Format-Table Name, Department, Title, @{ Name = 'Hired'; Expression = { $_.HireDate.ToString('yyyy-MM-dd') } } -AutoSize |
        Out-Host
}

# --- Export ---
$outFile = Join-Path $PSScriptRoot 'department_summary.csv'
# -NoTypeInformation stops Windows PowerShell 5.1 from adding a '#TYPE ...' line at the top.
$byDepartment | Export-Csv -Path $outFile -NoTypeInformation -Encoding UTF8
Write-Host "Department summary saved to $outFile" -ForegroundColor Green
