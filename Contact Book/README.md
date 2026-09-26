# Contact Book

A menu-driven contact book where contacts are stored in a **hashtable** (PowerShell's dictionary). Add, search, edit and delete contacts, plus a demo of useful hashtable tricks.

## Concepts shown

- hashtables: `@{}`, add / read / update / `.Remove()`
- `.ContainsKey()`, `.Keys`, `.Values`, `.GetEnumerator()`
- keys are case-insensitive by default
- `[ordered]` hashtables
- splatting: passing a hashtable as parameters with `@params`
- `-like` wildcards for searching and `-match` regex for email validation
- a CRUD menu loop with `while` + `switch`

## Run

From this folder:

```powershell
.\contact_book.ps1
```

## Sample output

```
===== Contact Book =====
(2 contacts saved)
1) View all contacts
2) Add a contact
...
Choose: 2
Name: Cara Lim
Phone: 0919
Email: bad
That does not look like an email address (example: name@site.com).
Email: cara@x.io
Added Cara Lim.

Choose: 3
Search for: ben
1 match(es):

Name      Phone         Email
----      -----         -----
Ben Reyes 0918-555-0202 ben@example.com
```
