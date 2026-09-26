# Number Guessing Game

The computer picks a secret number and you guess it with higher/lower hints. Three difficulty levels, input that never crashes, and a best score for each level.

## Concepts shown

- `Get-Random` and `Read-Host`
- `switch` for menu choices
- `while` and `do { } while ( )` game loops
- `if / elseif / else` for hints
- `[int]::TryParse()` with `[ref]` for safe number input
- `[PSCustomObject]` to group settings
- hashtables for best scores

## Run

From this folder:

```powershell
.\guessing_game.ps1
```

## Sample output

```
Your choice (1-3): 1

I'm thinking of a number between 1 and 50. You have 10 tries.
Your guess (1-50): abc
'abc' is not a whole number.
Your guess (1-50): 25
Higher! (9 tries left)
Your guess (1-50): 37
Lower! (8 tries left)
Your guess (1-50): 31
Correct! You got it in 3 tries.
New best score for Easy!
```
