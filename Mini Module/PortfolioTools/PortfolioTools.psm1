<#
    PortfolioTools.psm1 - a small PowerShell module.

    A module is a package of functions you can load with Import-Module and
    share with others. This file (.psm1) holds the code. The manifest next to
    it (PortfolioTools.psd1) describes the module: version, author, and which
    functions are public.

    Concepts shown:
      - public functions (exported) vs private helpers (hidden from users)
      - $script: scope for variables shared inside the module only
      - Export-ModuleMember and aliases
      - pipeline-friendly advanced functions with comment-based help
#>

# Strict mode catches common mistakes, like reading a variable that was never set.
Set-StrictMode -Version Latest

# A module-level variable. $script: means "belongs to this module file".
# Users of the module cannot see or change it directly.
$script:SizeUnits = 'bytes', 'KB', 'MB', 'GB', 'TB'

# ---------------------------------------------------------------------------
# PRIVATE helper: not exported, so it is only usable inside this module.
# ---------------------------------------------------------------------------
function Get-SecureRandomIndex {
    param([int]$Max)
    # A 4-byte array filled with secure random data, turned into a number.
    $bytes = [byte[]]::new(4)
    $rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
    try {
        # Reject values that would make some results more likely than others.
        $limit = [uint32]::MaxValue - ([uint32]::MaxValue % $Max)
        do {
            $rng.GetBytes($bytes)
            $value = [System.BitConverter]::ToUInt32($bytes, 0)
        } while ($value -ge $limit)
        return [int]($value % $Max)
    }
    finally {
        $rng.Dispose()
    }
}

# ---------------------------------------------------------------------------
# PUBLIC functions
# ---------------------------------------------------------------------------

function ConvertTo-FriendlySize {
    <#
    .SYNOPSIS
        Turns a number of bytes into readable text like "4.2 MB".
    .EXAMPLE
        ConvertTo-FriendlySize 1536
        1.5 KB
    .EXAMPLE
        Get-ChildItem | Select-Object Name, @{ N = 'Size'; E = { $_.Length | ConvertTo-FriendlySize } }
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true, ValueFromPipeline = $true)]
        [ValidateRange(0, [double]::MaxValue)]
        [double]$Bytes,

        [ValidateRange(0, 4)]
        [int]$Decimals = 1
    )
    process {
        $index = 0
        # Divide by 1024 until the number is small enough, moving up one unit each time.
        while ($Bytes -ge 1024 -and $index -lt $script:SizeUnits.Count - 1) {
            $Bytes /= 1024
            $index++
        }
        if ($index -eq 0) { return '{0} bytes' -f $Bytes }
        # "{0:N$Decimals}" builds a format string like {0:N1}.
        return ("{0:N$Decimals} {1}" -f $Bytes, $script:SizeUnits[$index])
    }
}

function Get-FolderSize {
    <#
    .SYNOPSIS
        Measures how much space a folder and everything inside it uses.
    .EXAMPLE
        Get-FolderSize -Path $env:TEMP
    .EXAMPLE
        Get-ChildItem C:\Projects -Directory | Get-FolderSize | Sort-Object Bytes -Descending
    #>
    [CmdletBinding()]
    param(
        # ValueFromPipelineByPropertyName: a piped object's FullName property fills -Path.
        # That is how Get-ChildItem output can be piped straight in.
        [Parameter(Mandatory = $true, ValueFromPipeline = $true, ValueFromPipelineByPropertyName = $true)]
        [Alias('FullName')]
        [string]$Path
    )
    process {
        if (-not (Test-Path -LiteralPath $Path -PathType Container)) {
            Write-Error "Not a folder: $Path"
            return
        }
        $files = Get-ChildItem -LiteralPath $Path -File -Recurse -Force -ErrorAction SilentlyContinue
        $stats = $files | Measure-Object -Property Length -Sum
        # $stats.Sum is $null for an empty folder; [double] turns that into 0.
        $bytes = [double]$stats.Sum
        [PSCustomObject]@{
            Path  = $Path
            Files = $stats.Count
            Bytes = $bytes
            Size  = ConvertTo-FriendlySize -Bytes $bytes
        }
    }
}

function New-RandomPassword {
    <#
    .SYNOPSIS
        Creates a secure random password with upper, lower, digits and symbols.
    .EXAMPLE
        New-RandomPassword -Length 20
    .EXAMPLE
        1..5 | ForEach-Object { New-RandomPassword }
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [ValidateRange(8, 128)]
        [int]$Length = 16,
        [switch]$NoSymbols
    )
    $sets = @('abcdefghijkmnpqrstuvwxyz', 'ABCDEFGHJKLMNPQRSTUVWXYZ', '23456789')
    if (-not $NoSymbols) { $sets += '!@#$%^&*-_=+?' }
    $all = -join $sets

    # One character from each set first, then fill the rest from all of them.
    $chars = [System.Collections.Generic.List[char]]::new()
    foreach ($set in $sets) { $chars.Add($set[(Get-SecureRandomIndex -Max $set.Length)]) }
    while ($chars.Count -lt $Length) { $chars.Add($all[(Get-SecureRandomIndex -Max $all.Length)]) }

    # Shuffle (Fisher-Yates) so the guaranteed characters are not always first.
    for ($i = $chars.Count - 1; $i -gt 0; $i--) {
        $j = Get-SecureRandomIndex -Max ($i + 1)
        $chars[$i], $chars[$j] = $chars[$j], $chars[$i]
    }
    return -join $chars
}

function Get-TextStatistic {
    <#
    .SYNOPSIS
        Counts lines, words and characters, and finds the most common words.
    .DESCRIPTION
        Accepts text from the pipeline, so it works with Get-Content:
        Get-Content .\notes.txt | Get-TextStatistic
    .EXAMPLE
        'the cat and the hat' | Get-TextStatistic -Top 1
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true, ValueFromPipeline = $true)]
        [AllowEmptyString()]
        [string[]]$Text,
        [ValidateRange(1, 50)]
        [int]$Top = 5
    )
    begin {
        # Collect every line from the pipeline first, then measure once in end.
        $lines = [System.Collections.Generic.List[string]]::new()
    }
    process {
        foreach ($line in $Text) { $lines.Add($line) }
    }
    end {
        $all = $lines -join "`n"
        # [regex]::Matches finds every word; \b[\w']+\b means letters/digits/apostrophes between word breaks.
        $words = @([regex]::Matches($all.ToLower(), "\b[\w']+\b") | ForEach-Object { $_.Value })
        [PSCustomObject]@{
            Lines      = $lines.Count
            Words      = $words.Count
            Characters = $all.Length
            TopWords   = ($words | Group-Object | Sort-Object Count, Name -Descending |
                          Select-Object -First $Top | ForEach-Object { '{0} ({1})' -f $_.Name, $_.Count }) -join ', '
        }
    }
}

# An alias is a short nickname for a command.
Set-Alias -Name gfs -Value Get-FolderSize

# Export-ModuleMember decides what users can see. Get-SecureRandomIndex is NOT listed, so it stays private.
Export-ModuleMember -Function ConvertTo-FriendlySize, Get-FolderSize, New-RandomPassword, Get-TextStatistic -Alias gfs
