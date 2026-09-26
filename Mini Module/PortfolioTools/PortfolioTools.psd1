# PortfolioTools.psd1 - the module MANIFEST.
# A manifest is a hashtable that describes the module. PowerShell reads it when you run
# Import-Module. You can generate one with New-ModuleManifest and then edit it by hand.
@{
    # The .psm1 file that holds the code.
    RootModule        = 'PortfolioTools.psm1'

    # Version numbers let users know when the module changed: Major.Minor.Patch.
    ModuleVersion     = '1.0.0'

    # A unique ID for this module. Generate your own with [guid]::NewGuid().
    GUID              = '6f1d2c3a-8b4e-4f7a-9c21-5e3d7a9b0c14'

    Author            = 'LJT'
    Description       = 'Small everyday helpers: friendly file sizes, folder sizes, secure passwords and text statistics.'

    # The oldest PowerShell version this module works on.
    PowerShellVersion = '5.1'

    # Listing exports here (not '*') lets PowerShell find the commands without loading the module,
    # which makes auto-loading and Tab completion fast.
    FunctionsToExport = @('ConvertTo-FriendlySize', 'Get-FolderSize', 'New-RandomPassword', 'Get-TextStatistic')
    AliasesToExport   = @('gfs')
    CmdletsToExport   = @()
    VariablesToExport = @()

    # Extra information shown by the PowerShell Gallery if the module is published.
    PrivateData       = @{
        PSData = @{
            Tags = @('Utility', 'Files', 'Password', 'Portfolio')
        }
    }
}
