# Bank Account Simulator

A tiny bank built with **PowerShell classes**: a base `BankAccount`, a `SavingsAccount` with interest and a monthly withdrawal limit, a `CheckingAccount` with an overdraft and fee, an `enum` for transaction types and a custom `InsufficientFundsException`. A scripted demo exercises every feature.

## Concepts shown

- `enum`
- `class` with properties, constructors, methods and a `static` member
- `hidden` members and `$this`
- inheritance (`class SavingsAccount : BankAccount`) and `: base(...)` constructors
- overriding methods and calling the parent version with `([BankAccount]$this).Withdraw()`
- a custom exception class caught by type
- polymorphism: different account types in one `List[BankAccount]`
- `[decimal]` for money

## Run

From this folder:

```powershell
.\bank_account.ps1
```

## Sample output

```
>> Checking account: go past the overdraft limit
  Declined: Cannot withdraw 500 from AC-1002: only 85 available including overdraft.
  (asked for 500.00, available 85.00)

>> Savings withdrawals: limit is 3 per month (the transfer used one)
  Withdrawal OK. SavingsAccount AC-1001 (Ana Cruz): 3,700.00
  Withdrawal OK. SavingsAccount AC-1001 (Ana Cruz): 3,600.00
  Error: Savings accounts allow only 3 withdrawals per month.

>> Statement for AC-1002

      Type Amount   Balance  Note
      ---- ------   -------  ----
   Deposit 800.00   800.00   Cash deposit
Withdrawal 900.00   -100.00  Cash withdrawal
       Fee 15.00    -115.00  Overdraft fee
TransferIn 1,200.00 1,085.00 From AC-1001

>> Why [decimal] for money?
  [double]  0.1 + 0.2 = 0.30000000000000004
  [decimal] 0.1 + 0.2 = 0.3
```
