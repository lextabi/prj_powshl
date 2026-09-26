# Employee CSV Report

Reads a CSV of employees and answers common HR/finance questions: headcount and pay by department, top earners, longest-serving staff and recent hires. The department summary is exported to `department_summary.csv`.

If `employees.csv` does not exist, a sample one is created next to the script.

## Concepts shown

- `Import-Csv` / `Export-Csv -NoTypeInformation`
- here-strings `@' ... '@`
- `Group-Object` + `Measure-Object` for "group by" reports
- calculated properties `@{ Name = ...; Expression = { ... } }`
- converting CSV text to `[decimal]` and `[datetime]` with `ParseExact`
- sorting on several properties, `Select-Object -First`
- date maths with `.AddYears()`

## Run

From this folder:

```powershell
.\employee_report.ps1
.\employee_report.ps1 -CsvPath .\my_team.csv
```

## Sample output

```
Employees: 12   Total payroll: 770,000   Average salary: 64,167

--- By department ---

Department  Headcount TotalPay AveragePay HighestPay
----------  --------- -------- ---------- ----------
Engineering         4   323000      80750      98000
Sales               3   156000      52000      61000
HR                  2   118000      59000      68000
Marketing           2   115000      57500      70000
Finance             1    58000      58000      58000

--- Top 3 earners ---

Name       Title            Salary
----       -----            ------
Ana Cruz   Senior Developer 98,000
Kai Flores DevOps Engineer  88,000
Ben Reyes  Developer        72,000
```

CSV columns: `Name, Department, Title, Salary, HireDate` (dates as `yyyy-MM-dd`).
