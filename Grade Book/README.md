# Grade Book

Stores student scores in **arrays** and prints a class report: average, highest, lowest, passing count, letter grades, a ranking and a grade chart. It starts with a short demo of array basics.

## Concepts shown

- creating arrays with `@()` and commas
- indexing `$a[0]`, `$a[-1]` and slicing `$a[1..2]`
- `-contains` / `-notcontains` and comparison operators used as filters
- why `+=` on an array is slow, and the faster `List[T]`
- `Measure-Object -Average -Maximum -Minimum`
- `Sort-Object`, `Where-Object`, `Group-Object`
- `switch` with script-block conditions for letter grades

## Run

From this folder:

```powershell
.\grade_book.ps1
```

## Sample output

```
--- Class report ---
Number of students : 6
Average score      : 75.5
Highest score      : 95 (Ana)
Lowest score       : 51 (Eli)
Students passing   : 5 of 6

--- Ranking (highest first) ---
1. Ana       95  A
2. Ben       88  B
3. Faye      83  B
4. Dana      74  C
5. Cole      62  D
6. Eli       51  F

--- How many of each grade ---
A: #
B: ##
C: #
D: #
F: #
```
