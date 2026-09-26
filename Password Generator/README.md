# Password Generator

Generates passwords with a **cryptographically secure** random number generator (not `Get-Random`, which is predictable), and rates the strength of a password typed as hidden input.

## Concepts shown

- calling .NET classes: `[System.Security.Cryptography.RandomNumberGenerator]`
- byte arrays and rejection sampling (avoiding modulo bias)
- a Fisher-Yates shuffle and swapping with `$a, $b = $b, $a`
- `-cmatch` (case-sensitive regex) to check character types
- `Read-Host -AsSecureString` and reading a `SecureString` safely with `Marshal`
- `Set-Clipboard`

## Run

From this folder:

```powershell
.\password_tool.ps1
```

## Sample output

```
Here are 5 passwords to choose from:
  1) _pjJgM9Ehp9su%7F   [Strong]
  2) 9@7M#baamQ-fKrq^   [Strong]
  3) #$7vAXrv?4t^-W$F   [Strong]
  4) GQm7u?LP-4m9Vfui   [Strong]
  5) n77hk$V87NGMN?Mq   [Strong]
Copy one to the clipboard? Type its number (or Enter to skip): 2
Copied!

Type a password to check (it will be hidden): ********

Strength: Weak (score 0 of 6)
  - Use 12 or more characters.
  - Add uppercase letters.
  - Add numbers.
  - Add symbols like ! or #.
  - This is one of the most common passwords. Never use it!
```
