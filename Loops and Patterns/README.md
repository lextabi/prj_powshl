# Loops and Patterns

A tour of every kind of loop in PowerShell, used to print FizzBuzz, star triangles, a pyramid, a multiplication table and more.

## Concepts shown

- `for` loops (start, condition, step)
- `foreach` with the range operator `1..10`
- `while` and `do/until` loops
- nested loops
- `break` and `continue`
- `ForEach-Object` / `Where-Object` in the pipeline (`$_` is the current item)
- the `%` (modulo) operator, string multiplication `'*' * 5` and `-join`
- the `-f` format operator for aligned columns

## Run

From this folder:

```powershell
.\loops_patterns.ps1
.\loops_patterns.ps1 -Size 7
```

## Sample output

```
--- Pyramid (foreach + math) ---
   *
  ***
 *****
*******

--- Multiplication table 1 to 4 (nested loops) ---
   1   2   3   4
   2   4   6   8
   3   6   9  12
   4   8  12  16

--- First number divisible by both 7 and 4 (break) ---
Found it: 28
```
