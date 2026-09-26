<#
.SYNOPSIS
    Converts temperature, length and weight values between units.

.DESCRIPTION
    Convert-Unit is written as an "advanced script": it behaves like a real
    PowerShell cmdlet. It validates its parameters, accepts values from the
    pipeline, outputs objects (not text), supports -Verbose, and has this help
    page, which you can read with:  Get-Help .\Convert-Unit.ps1 -Full

    Supported units:
      Temperature : C, F, K
      Length      : mm, cm, m, km, in, ft, yd, mi
      Weight      : mg, g, kg, oz, lb

    Concepts shown:
      - comment-based help (this block) that works with Get-Help
      - [CmdletBinding()] and the [Parameter()] attribute
      - Mandatory, Position, ValueFromPipeline and parameter sets
      - validation attributes: [ValidateSet()], [ValidateRange()], [ValidateScript()]
      - begin / process / end blocks for pipeline input
      - Write-Verbose and Write-Error
      - outputting [PSCustomObject]s so results can be sorted, filtered or exported

.PARAMETER Value
    One or more numbers to convert. Can come from the pipeline.

.PARAMETER From
    The unit the values are in.

.PARAMETER To
    The unit to convert to. Must be the same kind of unit as -From.

.PARAMETER Decimals
    How many decimal places to round to (0-10). Default is 2.

.PARAMETER ListUnits
    Show every supported unit instead of converting.

.EXAMPLE
    .\Convert-Unit.ps1 100 -From C -To F
    Converts 100 degrees Celsius to Fahrenheit.

.EXAMPLE
    0, 37, 100 | .\Convert-Unit.ps1 -From C -To K
    Converts three values sent through the pipeline.

.EXAMPLE
    .\Convert-Unit.ps1 -Value 5 -From km -To mi -Decimals 4 -Verbose
    Shows extra detail about what the script is doing.

.EXAMPLE
    .\Convert-Unit.ps1 -ListUnits

.OUTPUTS
    PSCustomObject with Value, From, Result and To properties.
#>

# CmdletBinding turns this script into an advanced script (common parameters like -Verbose).
# DefaultParameterSetName picks 'Convert' when PowerShell cannot tell which set you meant.
[CmdletBinding(DefaultParameterSetName = 'Convert')]
param(
    # Mandatory: PowerShell asks for it if missing. Position 0: the name -Value can be left out.
    # ValueFromPipeline: numbers piped into the script land here.
    [Parameter(Mandatory = $true, Position = 0, ValueFromPipeline = $true, ParameterSetName = 'Convert')]
    # ValidateScript runs a test on every value. NaN (not a number) is rejected.
    [ValidateScript({ -not [double]::IsNaN($_) })]
    [double[]]$Value,

    # ValidateSet only allows these words and gives Tab completion in the console.
    [Parameter(Mandatory = $true, ParameterSetName = 'Convert')]
    [ValidateSet('C', 'F', 'K', 'mm', 'cm', 'm', 'km', 'in', 'ft', 'yd', 'mi', 'mg', 'g', 'kg', 'oz', 'lb')]
    [string]$From,

    [Parameter(Mandatory = $true, ParameterSetName = 'Convert')]
    [ValidateSet('C', 'F', 'K', 'mm', 'cm', 'm', 'km', 'in', 'ft', 'yd', 'mi', 'mg', 'g', 'kg', 'oz', 'lb')]
    [string]$To,

    # ValidateRange rejects anything outside 0-10 before the script even starts.
    [Parameter(ParameterSetName = 'Convert')]
    [ValidateRange(0, 10)]
    [int]$Decimals = 2,

    # A different parameter set: -ListUnits cannot be combined with -Value/-From/-To.
    [Parameter(Mandatory = $true, ParameterSetName = 'List')]
    [switch]$ListUnits
)

# begin runs ONCE, before any pipeline input arrives. Good for setup.
begin {
    # Lookup tables: how many base units (metres / grams) are in one of each unit.
    $lengthInMetres = @{ mm = 0.001; cm = 0.01; m = 1; km = 1000; in = 0.0254; ft = 0.3048; yd = 0.9144; mi = 1609.344 }
    $weightInGrams = @{ mg = 0.001; g = 1; kg = 1000; oz = 28.349523125; lb = 453.59237 }
    $temperatures = 'C', 'F', 'K'

    # Get-UnitKind tells us which family a unit belongs to.
    function Get-UnitKind {
        param([string]$Unit)
        if ($temperatures -contains $Unit) { return 'Temperature' }
        if ($lengthInMetres.ContainsKey($Unit)) { return 'Length' }
        return 'Weight'
    }

    # -ListUnits: print the table and stop.
    # $PSCmdlet.ParameterSetName tells us which parameter set was used.
    if ($PSCmdlet.ParameterSetName -eq 'List') {
        [PSCustomObject]@{ Kind = 'Temperature'; Units = $temperatures -join ', ' }
        [PSCustomObject]@{ Kind = 'Length'; Units = ($lengthInMetres.Keys | Sort-Object { $lengthInMetres[$_] }) -join ', ' }
        [PSCustomObject]@{ Kind = 'Weight'; Units = ($weightInGrams.Keys | Sort-Object { $weightInGrams[$_] }) -join ', ' }
        return
    }

    $fromKind = Get-UnitKind $From
    $toKind = Get-UnitKind $To
    # Converting metres to kilograms makes no sense, so stop with a clear error.
    # throw inside begin stops the whole script before any value is processed.
    if ($fromKind -ne $toKind) {
        throw "Cannot convert $fromKind ($From) to $toKind ($To)."
    }
    Write-Verbose "Converting $fromKind from '$From' to '$To', rounding to $Decimals decimal places."

    # Convert-Temperature goes through Celsius: first From -> C, then C -> To.
    function Convert-Temperature {
        param([double]$Number, [string]$FromUnit, [string]$ToUnit)
        # switch returns the value of the matching block, so we can assign it directly.
        $celsius = switch ($FromUnit) {
            'C' { $Number }
            'F' { ($Number - 32) * 5 / 9 }
            'K' { $Number - 273.15 }
        }
        switch ($ToUnit) {
            'C' { $celsius }
            'F' { $celsius * 9 / 5 + 32 }
            'K' { $celsius + 273.15 }
        }
    }

    # A counter we update in process and report in end.
    $count = 0
}

# process runs once for EVERY value that comes down the pipeline.
process {
    # In the 'List' parameter set there is nothing to convert.
    if ($PSCmdlet.ParameterSetName -eq 'List') { return }

    # $Value is an array, because you can also pass several at once: -Value 1, 2, 3
    foreach ($number in $Value) {
        if ($fromKind -eq 'Temperature') {
            $result = Convert-Temperature -Number $number -FromUnit $From -ToUnit $To
            # Nothing can be colder than absolute zero (-273.15 C = 0 K).
            # Write-Error reports it but lets the other values carry on (non-terminating).
            if ((Convert-Temperature -Number $number -FromUnit $From -ToUnit 'K') -lt 0) {
                Write-Error "$number $From is below absolute zero."
                continue
            }
        }
        elseif ($fromKind -eq 'Length') {
            # value in From units -> metres -> To units.
            $result = $number * $lengthInMetres[$From] / $lengthInMetres[$To]
        }
        else {
            $result = $number * $weightInGrams[$From] / $weightInGrams[$To]
        }

        $count++
        Write-Verbose "$number $From = $result $To (before rounding)"

        # Output an object, not text. Callers can use Format-Table, Export-Csv, Sort-Object...
        [PSCustomObject]@{
            Value  = $number
            From   = $From
            Result = [math]::Round($result, $Decimals)
            To     = $To
        }
    }
}

# end runs ONCE, after all pipeline input is finished.
end {
    if ($PSCmdlet.ParameterSetName -eq 'Convert') {
        Write-Verbose "Done. Converted $count value(s)."
    }
}
