<#
.SYNOPSIS
    Bank Account Simulator - accounts, transfers and interest built with PowerShell classes.

.DESCRIPTION
    Models a tiny bank using object-oriented programming: a base BankAccount
    class, two specialised account types that inherit from it, an enum for
    transaction types, and a custom exception for insufficient funds.
    The script runs a scripted demo that exercises every feature.

    Concepts shown (PowerShell 5.0+ classes):
      - enum
      - class with properties, a constructor, methods and a static member
      - hidden properties and $this
      - inheritance with : BaseClass, and calling the parent with ([Base]$this).Method()
      - overriding methods (Withdraw, ToString)
      - a custom exception class and catching it by type
      - [decimal] for money (no rounding surprises like 0.1 + 0.2)

.EXAMPLE
    .\bank_account.ps1
#>

# An enum is a fixed list of named values. Using one prevents typos like 'Deposti'.
enum TransactionType {
    Deposit
    Withdrawal
    TransferIn
    TransferOut
    Interest
    Fee
}

# Transaction is a small class that just holds data: one line of the bank statement.
class Transaction {
    # Properties are declared with a type and a name.
    [datetime]$Date
    [TransactionType]$Type
    [decimal]$Amount
    [decimal]$BalanceAfter
    [string]$Note

    # A constructor has the same name as the class. It runs when you create an object with ::new().
    Transaction([TransactionType]$type, [decimal]$amount, [decimal]$balanceAfter, [string]$note) {
        # $this means "the object being built".
        $this.Date = Get-Date
        $this.Type = $type
        $this.Amount = $amount
        $this.BalanceAfter = $balanceAfter
        $this.Note = $note
    }
}

# A custom exception inherits from System.Exception so it can be thrown and caught by type.
class InsufficientFundsException : System.Exception {
    [decimal]$Requested
    [decimal]$Available

    # : base($message) passes the message up to System.Exception's constructor.
    InsufficientFundsException([string]$message, [decimal]$requested, [decimal]$available) : base($message) {
        $this.Requested = $requested
        $this.Available = $available
    }
}

# BankAccount is the base class that the other account types build on.
class BankAccount {
    [string]$Owner
    [string]$Number
    # hidden keeps a property out of normal display (it can still be reached if you know its name).
    # Code outside the class should change the balance only through Deposit and Withdraw.
    hidden [decimal]$_balance = 0
    hidden [System.Collections.Generic.List[Transaction]]$_history

    # static belongs to the CLASS, not to each object. It is shared by all accounts.
    static [int]$NextNumber = 1001

    BankAccount([string]$owner) {
        # Checks inside the constructor stop invalid objects from ever existing.
        if ([string]::IsNullOrWhiteSpace($owner)) { throw [System.ArgumentException]::new('Owner name is required.') }
        $this.Owner = $owner
        # [BankAccount]::NextNumber reads the static value; ++ increments it for the next account.
        $this.Number = 'AC-{0}' -f [BankAccount]::NextNumber++
        $this._history = [System.Collections.Generic.List[Transaction]]::new()
    }

    # A method with a return type must use 'return'. [decimal] here is what it gives back.
    [decimal] GetBalance() {
        return $this._balance
    }

    # [void] means the method returns nothing.
    [void] Deposit([decimal]$amount) {
        $this.CheckAmount($amount)
        $this._balance += $amount
        $this.Record([TransactionType]::Deposit, $amount, 'Cash deposit')
    }

    # Every method in a PowerShell class can be overridden, so child classes can replace
    # Withdraw with their own rules (SavingsAccount and CheckingAccount below do).
    [void] Withdraw([decimal]$amount) {
        $this.CheckAmount($amount)
        if ($amount -gt $this._balance) {
            # Throw our own exception type with details the caller can use.
            throw [InsufficientFundsException]::new(
                "Cannot withdraw $amount from $($this.Number): balance is only $($this._balance).",
                $amount, $this._balance)
        }
        $this._balance -= $amount
        $this.Record([TransactionType]::Withdrawal, $amount, 'Cash withdrawal')
    }

    # TransferTo moves money between two accounts. It takes another BankAccount as input.
    [void] TransferTo([BankAccount]$target, [decimal]$amount) {
        # Withdraw first: if it throws, the deposit never happens and no money is lost.
        $this.Withdraw($amount)
        # Relabel the last history line (Withdraw recorded it as a plain withdrawal).
        $last = $this._history[$this._history.Count - 1]
        $last.Type = [TransactionType]::TransferOut
        $last.Note = "To $($target.Number)"

        $target.Receive($amount, "From $($this.Number)")
    }

    # Receive is used by transfers, so the other account records a TransferIn.
    [void] Receive([decimal]$amount, [string]$note) {
        $this._balance += $amount
        $this.Record([TransactionType]::TransferIn, $amount, $note)
    }

    # Returns a copy of the history as an array, so callers cannot change the real list.
    [Transaction[]] GetStatement() {
        return $this._history.ToArray()
    }

    # hidden methods are helpers meant for use inside the class.
    hidden [void] CheckAmount([decimal]$amount) {
        if ($amount -le 0) { throw [System.ArgumentOutOfRangeException]::new('amount', 'Amount must be more than zero.') }
    }

    hidden [void] Record([TransactionType]$type, [decimal]$amount, [string]$note) {
        $this._history.Add([Transaction]::new($type, $amount, $this._balance, $note))
    }

    # Overriding ToString controls how the object looks inside a string: "$account".
    [string] ToString() {
        # GetType().Name gives the real class name, e.g. SavingsAccount.
        return '{0} {1} ({2}): {3:N2}' -f $this.GetType().Name, $this.Number, $this.Owner, $this._balance
    }
}

# SavingsAccount INHERITS everything from BankAccount and adds interest and a withdrawal limit.
class SavingsAccount : BankAccount {
    [decimal]$InterestRate
    [int]$MaxWithdrawals = 3
    hidden [int]$_withdrawals = 0

    # : base($owner) runs the BankAccount constructor first.
    SavingsAccount([string]$owner, [decimal]$interestRate) : base($owner) {
        $this.InterestRate = $interestRate
    }

    # Override Withdraw: same name and parameters as the parent, but with an extra rule.
    [void] Withdraw([decimal]$amount) {
        if ($this._withdrawals -ge $this.MaxWithdrawals) {
            throw [System.InvalidOperationException]::new("Savings accounts allow only $($this.MaxWithdrawals) withdrawals per month.")
        }
        # Call the PARENT version by casting $this to the base class.
        ([BankAccount]$this).Withdraw($amount)
        $this._withdrawals++
    }

    # AddInterest is new: only savings accounts have it.
    [decimal] AddInterest() {
        # [math]::Round(value, 2) keeps money to 2 decimal places.
        $interest = [math]::Round($this._balance * $this.InterestRate / 12, 2)
        if ($interest -gt 0) {
            $this._balance += $interest
            $this.Record([TransactionType]::Interest, $interest, ('Monthly interest at {0:P1} a year' -f $this.InterestRate))
        }
        return $interest
    }
}

# CheckingAccount allows going below zero up to an overdraft limit, with a fee.
class CheckingAccount : BankAccount {
    [decimal]$OverdraftLimit
    [decimal]$OverdraftFee = 15

    CheckingAccount([string]$owner, [decimal]$overdraftLimit) : base($owner) {
        $this.OverdraftLimit = $overdraftLimit
    }

    [void] Withdraw([decimal]$amount) {
        $this.CheckAmount($amount)
        # The account may go negative, but not further than the overdraft limit.
        $available = $this._balance + $this.OverdraftLimit
        if ($amount -gt $available) {
            throw [InsufficientFundsException]::new(
                "Cannot withdraw $amount from $($this.Number): only $available available including overdraft.",
                $amount, $available)
        }
        $this._balance -= $amount
        $this.Record([TransactionType]::Withdrawal, $amount, 'Cash withdrawal')
        # Charge a fee if this withdrawal went into overdraft.
        if ($this._balance -lt 0) {
            $this._balance -= $this.OverdraftFee
            $this.Record([TransactionType]::Fee, $this.OverdraftFee, 'Overdraft fee')
        }
    }
}

# Show-Step prints a heading for each part of the demo.
function Show-Step {
    param([string]$Text)
    Write-Host "`n>> $Text" -ForegroundColor Cyan
}

# Invoke-Safely runs a script block and reports errors instead of stopping the demo.
function Invoke-Safely {
    param([scriptblock]$Action)
    try {
        # & runs (invokes) the script block.
        & $Action
    }
    # Our custom exception is caught by its class name, and its extra properties are available.
    catch [InsufficientFundsException] {
        Write-Host "  Declined: $($_.Exception.Message)" -ForegroundColor Red
        Write-Host ('  (asked for {0:N2}, available {1:N2})' -f $_.Exception.Requested, $_.Exception.Available) -ForegroundColor DarkGray
    }
    # Method calls wrap errors in a MethodInvocationException; .InnerException is the real one.
    catch {
        $inner = if ($_.Exception.InnerException) { $_.Exception.InnerException } else { $_.Exception }
        Write-Host "  Error: $($inner.Message)" -ForegroundColor Red
    }
}

# ---- Scripted demo ----
Write-Host '=== Bank Account Simulator ===' -ForegroundColor Cyan

Show-Step 'Open accounts'
# ::new() calls the constructor. The d suffix makes a [decimal] literal.
$savings = [SavingsAccount]::new('Ana Cruz', 0.045d)
$checking = [CheckingAccount]::new('Ana Cruz', 200d)
$friend = [BankAccount]::new('Ben Reyes')
# Putting objects in a string calls our ToString() override.
Write-Host "  $savings"
Write-Host "  $checking"
Write-Host "  $friend"

Show-Step 'Deposits'
$savings.Deposit(5000)
$checking.Deposit(800)
$friend.Deposit(150.75)
Write-Host "  $savings`n  $checking`n  $friend"

Show-Step 'Invalid amount (-50)'
Invoke-Safely { $friend.Deposit(-50) }

Show-Step 'Plain account: withdraw more than the balance'
Invoke-Safely { $friend.Withdraw(500) }

Show-Step 'Checking account: dip into the overdraft (fee applies)'
Invoke-Safely { $checking.Withdraw(900) }
Write-Host "  $checking"

Show-Step 'Checking account: go past the overdraft limit'
Invoke-Safely { $checking.Withdraw(500) }

Show-Step 'Transfer 1,200 from savings to checking'
Invoke-Safely { $savings.TransferTo($checking, 1200) }
Write-Host "  $savings`n  $checking"

Show-Step 'Savings withdrawals: limit is 3 per month (the transfer used one)'
foreach ($i in 1..3) {
    Invoke-Safely {
        $savings.Withdraw(100)
        Write-Host "  Withdrawal OK. $savings"
    }
}

Show-Step 'Add monthly interest to savings'
$interest = $savings.AddInterest()
Write-Host ('  Interest added: {0:N2}. {1}' -f $interest, $savings)

Show-Step 'Polymorphism: every account in one list, same method call'
# All three are BankAccounts, so they fit in one typed list and all have GetBalance().
$allAccounts = [System.Collections.Generic.List[BankAccount]]::new()
$allAccounts.Add($savings)
$allAccounts.Add($checking)
$allAccounts.Add($friend)
foreach ($account in $allAccounts) {
    # -is checks the type, including inherited ones.
    $kind = if ($account -is [SavingsAccount]) { 'earns interest' } elseif ($account -is [CheckingAccount]) { 'has overdraft' } else { 'basic' }
    Write-Host ('  {0,-8} {1,-10} {2,10:N2}   ({3})' -f $account.Number, $account.Owner, $account.GetBalance(), $kind)
}
$total = ($allAccounts | ForEach-Object { $_.GetBalance() } | Measure-Object -Sum).Sum
Write-Host ('  Total held by the bank: {0:N2}' -f $total)

Show-Step "Statement for $($checking.Number)"
# Class objects work with normal cmdlets like Format-Table.
$checking.GetStatement() | Format-Table Type, @{ Name = 'Amount'; Expression = { '{0:N2}' -f $_.Amount } },
    @{ Name = 'Balance'; Expression = { '{0:N2}' -f $_.BalanceAfter } }, Note -AutoSize | Out-Host

Show-Step 'Why [decimal] for money?'
Write-Host ('  [double]  0.1 + 0.2 = {0:R}' -f (0.1 + 0.2))
Write-Host ('  [decimal] 0.1 + 0.2 = {0}' -f (0.1d + 0.2d))
