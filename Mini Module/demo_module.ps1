<#
.SYNOPSIS
    Mini Module demo - loads the PortfolioTools module and tries every command.

.DESCRIPTION
    Shows how a module is imported, inspected, used and removed.

    Concepts shown:
      - Import-Module from a path, and -Force to reload after changes
      - Get-Module and Get-Command -Module to see what a module offers
      - Get-Help working on module functions (from their comment-based help)
      - private functions really are private
      - Remove-Module to unload it
      - how to install a module so it auto-loads ($env:PSModulePath)

.EXAMPLE
    .\demo_module.ps1
#>

# Show-Step prints a heading.
function Show-Step {
    param([string]$Text)
    Write-Host "`n>> $Text" -ForegroundColor Cyan
}

# The module folder has the SAME name as the .psd1/.psm1 inside it. That is required.
$modulePath = Join-Path $PSScriptRoot 'PortfolioTools'

Show-Step 'Import-Module (from a folder path)'
# -Force reloads the module if it was already loaded, so code changes are picked up.
Import-Module -Name $modulePath -Force
# Get-Module shows loaded modules. Select-Object picks a few details from the manifest.
Get-Module PortfolioTools | Select-Object Name, Version, Author, Description | Format-List | Out-Host

Show-Step 'What commands does it export?'
Get-Command -Module PortfolioTools | Format-Table CommandType, Name -AutoSize | Out-Host

Show-Step 'Private helpers stay hidden'
# Get-SecureRandomIndex exists inside the module but was not exported.
# -ErrorAction SilentlyContinue turns "not found" into $null instead of an error.
$private = Get-Command Get-SecureRandomIndex -ErrorAction SilentlyContinue
Write-Host "Get-SecureRandomIndex visible outside the module? $([bool]$private)"

Show-Step 'Get-Help works because each function has comment-based help'
Get-Help ConvertTo-FriendlySize -Examples | Out-Host

Show-Step 'ConvertTo-FriendlySize (pipeline input)'
# Several numbers piped in, one result each.
512, 1536, 5MB, 3.5GB, 2TB | ForEach-Object {
    Write-Host ('{0,16:N0}  ->  {1}' -f $_, ($_ | ConvertTo-FriendlySize))
}

Show-Step 'Get-FolderSize (piping folders from Get-ChildItem, using the gfs alias)'
# Each folder object's FullName property binds to -Path automatically.
Get-ChildItem -Path (Split-Path $PSScriptRoot -Parent) -Directory |
    gfs |
    Sort-Object Bytes -Descending |
    Select-Object -First 5 @{ Name = 'Folder'; Expression = { Split-Path $_.Path -Leaf } }, Files, Size |
    Format-Table -AutoSize | Out-Host

Show-Step 'New-RandomPassword'
1..3 | ForEach-Object { Write-Host "  $(New-RandomPassword -Length 20)" }
Write-Host "  $(New-RandomPassword -Length 12 -NoSymbols)  (no symbols)"

Show-Step 'Get-TextStatistic (reading this very script)'
Get-Content -Path $PSCommandPath | Get-TextStatistic -Top 5 | Format-List | Out-Host

Show-Step 'Remove-Module'
Remove-Module PortfolioTools
Write-Host "Still loaded? $([bool](Get-Module PortfolioTools))"

Show-Step 'Want it available everywhere?'
# Any module folder placed inside one of these paths loads automatically when you use its commands.
Write-Host 'Copy the PortfolioTools folder into one of these folders:'
$env:PSModulePath -split ';' | Where-Object { $_ } | ForEach-Object { Write-Host "  $_" }
