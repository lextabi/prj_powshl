<#
.SYNOPSIS
    Temp File Cleaner - safely frees disk space by cleaning temporary and cache files.

.DESCRIPTION
    A Windows maintenance script that:
      - offers to relaunch itself as Administrator when needed
      - scans common temp/cache locations and previews how much space can be freed
      - deletes only files older than -MinimumFileAgeDays, after you confirm
      - optionally cleans a few conservative registry history entries, with backups first
      - empties the Recycle Bin, flushes the DNS cache and checks the Windows
        component store with DISM

    Concepts shown:
      - [CmdletBinding(SupportsShouldProcess)] and $PSCmdlet.ShouldProcess()
      - checking for Administrator rights with .NET security classes
      - relaunching a script elevated with Start-Process -Verb RunAs
      - an array of hashtables as a configuration table
      - Get-ChildItem -Recurse filtering by date, Measure-Object for totals
      - stopping and starting Windows services
      - the registry as a drive (Registry::), reg.exe export for backups
      - calling native tools (dism.exe, reg.exe) and checking $LASTEXITCODE
      - a logging function that writes to the screen and a log file

.PARAMETER WhatIfOnly
    Preview everything without deleting anything.

.PARAMETER SkipAdminPrompt
    Do not offer to relaunch as Administrator.

.PARAMETER IncludeRegistryCleanup
    Also clean conservative registry history entries (after backing them up).

.PARAMETER IncludeWindowsUpdateCache
    Also clean the Windows Update download cache (stops the update services briefly).

.PARAMETER IncludeComponentCleanup
    Also run DISM StartComponentCleanup (can take several minutes).

.PARAMETER SkipRecycleBin
    Leave the Recycle Bin alone.

.PARAMETER MinimumFileAgeDays
    Only delete files that have not changed for at least this many days.

.PARAMETER LogPath
    Where to write the log file.

.EXAMPLE
    .\temp_cleaner.ps1 -WhatIfOnly
    Safe preview: shows what would be cleaned.
.EXAMPLE
    .\temp_cleaner.ps1 -MinimumFileAgeDays 7 -IncludeRegistryCleanup
#>

# SupportsShouldProcess gives the script -WhatIf and -Confirm.
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [switch]$WhatIfOnly,
    [switch]$SkipAdminPrompt,
    [switch]$IncludeRegistryCleanup,
    [switch]$IncludeWindowsUpdateCache,
    [switch]$IncludeComponentCleanup,
    [switch]$SkipRecycleBin,
    [ValidateRange(0, 3650)]
    [int]$MinimumFileAgeDays = 1,
    [string]$LogPath = "$env:TEMP\temp_cleaner_$(Get-Date -Format 'yyyyMMdd_HHmmss').log"
)

# Keep going after non-critical errors (a locked temp file should not stop the whole clean-up).
$ErrorActionPreference = 'Continue'

# Save the script's own parameters now. Inside a function, $PSBoundParameters means
# THAT function's parameters, so the relaunch code below could not see these otherwise.
$ScriptParameters = $PSBoundParameters

# Write-Log prints a timestamped line and appends it to the log file.
function Write-Log {
    param(
        [Parameter(Mandatory = $true)][string]$Message,
        # ValidateSet limits the level to these four words.
        [ValidateSet('INFO', 'WARN', 'ERROR', 'OK')][string]$Level = 'INFO'
    )

    $line = "[{0}] [{1}] {2}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Level, $Message
    # Pick a colour per level with a switch expression.
    $color = switch ($Level) { 'WARN' { 'Yellow' } 'ERROR' { 'Red' } 'OK' { 'Green' } default { 'Gray' } }
    Write-Host $line -ForegroundColor $color
    # -WhatIf:$false makes sure the log is written even during a -WhatIf preview.
    Add-Content -LiteralPath $LogPath -Value $line -ErrorAction SilentlyContinue -WhatIf:$false
}

# Test-IsAdministrator returns $true when the script runs elevated.
function Test-IsAdministrator {
    # WindowsIdentity is the current Windows user; WindowsPrincipal can check their roles.
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = [Security.Principal.WindowsPrincipal]::new($identity)
    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

# Confirm-YesNo asks a yes/no question. $DefaultYes decides what pressing Enter means.
function Confirm-YesNo {
    param(
        [Parameter(Mandatory = $true)][string]$Question,
        [bool]$DefaultYes = $false
    )

    # Show [Y/n] or [y/N]: the capital letter is the default.
    $suffix = if ($DefaultYes) { '[Y/n]' } else { '[y/N]' }
    $answer = Read-Host "$Question $suffix"

    if ([string]::IsNullOrWhiteSpace($answer)) {
        return $DefaultYes
    }

    # -in checks whether the answer is one of the accepted words.
    return $answer.Trim().ToLowerInvariant() -in @('y', 'yes')
}

# Request-Administrator offers to restart the script elevated, keeping the same options.
function Request-Administrator {
    if (Test-IsAdministrator) {
        Write-Log 'Running with Administrator privileges.' 'OK'
        return
    }

    Write-Log 'Administrator privileges are recommended for full cleanup.' 'WARN'

    if ($SkipAdminPrompt) {
        Write-Log 'Admin prompt skipped. Some locations will be unavailable.' 'WARN'
        return
    }

    if (-not (Confirm-YesNo 'Relaunch this script as Administrator?')) {
        Write-Log 'Continuing without Administrator privileges.' 'WARN'
        return
    }

    # $PSCommandPath is the full path of this script file.
    if ([string]::IsNullOrWhiteSpace($PSCommandPath)) {
        Write-Log 'Cannot determine script path for elevation. Start PowerShell as Administrator and run again.' 'ERROR'
        return
    }

    # Build the command line for the new PowerShell window.
    $arguments = @(
        '-NoProfile'
        '-ExecutionPolicy'
        'Bypass'
        '-File'
        "`"$PSCommandPath`""
    )

    # Pass along every option the user gave us (saved in $ScriptParameters at the top).
    foreach ($key in $ScriptParameters.Keys) {
        # The elevated copy should not ask again.
        if ($key -eq 'SkipAdminPrompt') {
            continue
        }

        $value = $ScriptParameters[$key]
        # Switches are passed by name only (-WhatIfOnly); other values as -Name "value".
        if ($value -is [switch]) {
            if ($value.IsPresent) { $arguments += "-$key" }
        }
        else {
            $arguments += "-$key"
            $arguments += "`"$value`""
        }
    }

    # -Verb RunAs triggers the Windows UAC prompt to run as Administrator.
    Start-Process -FilePath 'powershell.exe' -ArgumentList $arguments -Verb RunAs
    # Stop this (non-elevated) copy; the elevated one takes over.
    exit
}

# Convert-BytesToFriendlySize turns a byte count into KB/MB/GB/TB text.
function Convert-BytesToFriendlySize {
    param([double]$Bytes)

    # 1KB, 1MB, 1GB and 1TB are built-in PowerShell number constants.
    if ($Bytes -ge 1TB) { return '{0:N2} TB' -f ($Bytes / 1TB) }
    if ($Bytes -ge 1GB) { return '{0:N2} GB' -f ($Bytes / 1GB) }
    if ($Bytes -ge 1MB) { return '{0:N2} MB' -f ($Bytes / 1MB) }
    if ($Bytes -ge 1KB) { return '{0:N2} KB' -f ($Bytes / 1KB) }
    return '{0:N0} bytes' -f $Bytes
}

# Get-CleanupTarget returns the list of places to clean, as an array of hashtables.
# Keeping this as data (instead of code) makes it easy to add or remove a location.
function Get-CleanupTarget {
    $targets = @(
        @{
            Name = 'Current user temp'
            Path = $env:TEMP
            RequiresAdmin = $false
        },
        @{
            Name = 'Windows temp'
            Path = "$env:WINDIR\Temp"
            RequiresAdmin = $true
        },
        @{
            Name = 'Prefetch cache'
            Path = "$env:WINDIR\Prefetch"
            RequiresAdmin = $true
        },
        @{
            Name = 'Thumbnail cache'
            Path = "$env:LOCALAPPDATA\Microsoft\Windows\Explorer"
            # Only these files; the Explorer folder holds other things too.
            Pattern = 'thumbcache_*.db'
            RequiresAdmin = $false
        },
        @{
            Name = 'Crash dumps'
            Path = "$env:LOCALAPPDATA\CrashDumps"
            RequiresAdmin = $false
        },
        @{
            Name = 'Windows error reports'
            Path = "$env:ProgramData\Microsoft\Windows\WER\ReportArchive"
            RequiresAdmin = $true
        },
        @{
            Name = 'Windows error report queue'
            Path = "$env:ProgramData\Microsoft\Windows\WER\ReportQueue"
            RequiresAdmin = $true
        },
        @{
            Name = 'Delivery Optimization cache'
            Path = "$env:ProgramData\Microsoft\Windows\DeliveryOptimization\Cache"
            RequiresAdmin = $true
        }
    )

    # Optional target, only added when the user asked for it.
    if ($IncludeWindowsUpdateCache) {
        $targets += @{
            Name = 'Windows Update download cache'
            Path = "$env:WINDIR\SoftwareDistribution\Download"
            RequiresAdmin = $true
            NeedsWindowsUpdateStopped = $true
        }
    }

    return $targets
}

# Get-TargetItems returns the FILES in a target that are older than the cutoff date.
# Only files are returned: removing a whole folder could also delete newer files inside it.
function Get-TargetItems {
    param(
        [Parameter(Mandatory = $true)][hashtable]$Target,
        [datetime]$OlderThan
    )

    if (-not (Test-Path -LiteralPath $Target.Path)) {
        return @()
    }

    $pattern = if ($Target.Pattern) { $Target.Pattern } else { '*' }

    try {
        # -Force includes hidden files. SilentlyContinue skips files we are not allowed to read.
        return @(Get-ChildItem -LiteralPath $Target.Path -Filter $pattern -File -Force -Recurse -ErrorAction SilentlyContinue |
            Where-Object { $_.LastWriteTime -lt $OlderThan })
    }
    catch {
        Write-Log "Could not scan $($Target.Name): $($_.Exception.Message)" 'WARN'
        return @()
    }
}

# Get-CleanupPreview scans every target and returns one summary row per location.
function Get-CleanupPreview {
    param([datetime]$OlderThan)

    $isAdmin = Test-IsAdministrator
    # Everything output inside foreach is collected into $preview.
    $preview = foreach ($target in Get-CleanupTarget) {
        if ($target.RequiresAdmin -and -not $isAdmin) {
            [pscustomobject]@{
                Name = $target.Name
                Path = $target.Path
                ItemCount = 0
                Bytes = 0
                Skipped = 'Needs Administrator'
                Target = $target
            }
            continue
        }

        $items = Get-TargetItems -Target $target -OlderThan $OlderThan
        # Measure-Object adds up the Length (size in bytes) of every file.
        $bytes = [double]($items | Measure-Object -Property Length -Sum).Sum

        [pscustomobject]@{
            Name = $target.Name
            Path = $target.Path
            ItemCount = $items.Count
            Bytes = $bytes
            Skipped = $null
            Target = $target
        }
    }

    return @($preview)
}

# Stop-WindowsUpdateServices stops the services that lock the update cache files.
function Stop-WindowsUpdateServices {
    $services = 'wuauserv', 'bits'
    foreach ($serviceName in $services) {
        try {
            $service = Get-Service -Name $serviceName -ErrorAction Stop
            if ($service.Status -eq 'Running') {
                Write-Log "Stopping service $serviceName..."
                Stop-Service -Name $serviceName -Force -ErrorAction Stop
            }
        }
        catch {
            # ${serviceName} with braces stops PowerShell reading the ':' as part of the name.
            Write-Log "Could not stop service ${serviceName}: $($_.Exception.Message)" 'WARN'
        }
    }
}

# Start-WindowsUpdateServices starts them again afterwards (in the reverse order).
function Start-WindowsUpdateServices {
    $services = 'bits', 'wuauserv'
    foreach ($serviceName in $services) {
        try {
            Start-Service -Name $serviceName -ErrorAction Stop
        }
        catch {
            Write-Log "Could not start service ${serviceName}: $($_.Exception.Message)" 'WARN'
        }
    }
}

# Remove-EmptyFolders deletes folders left empty after their old files were removed.
function Remove-EmptyFolders {
    # SupportsShouldProcess: Remove-Item inside will respect -WhatIf / -Confirm automatically.
    [CmdletBinding(SupportsShouldProcess = $true)]
    param([Parameter(Mandatory = $true)][string]$Path)

    # Sort by path length, longest first, so the deepest folders are removed before their parents.
    Get-ChildItem -LiteralPath $Path -Directory -Force -Recurse -ErrorAction SilentlyContinue |
        Sort-Object { $_.FullName.Length } -Descending |
        ForEach-Object {
            # A folder is empty when listing it returns nothing.
            if (-not (Get-ChildItem -LiteralPath $_.FullName -Force -ErrorAction SilentlyContinue)) {
                Remove-Item -LiteralPath $_.FullName -Force -ErrorAction SilentlyContinue
            }
        }
}

# Remove-CleanupTargetItems deletes the old files in one target and reports the counts.
function Remove-CleanupTargetItems {
    # This function deletes files, so it declares SupportsShouldProcess. That gives it its own
    # $PSCmdlet.ShouldProcess(), which follows the -WhatIf / -Confirm given to the script.
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [Parameter(Mandatory = $true)][hashtable]$Target,
        [datetime]$OlderThan
    )

    $items = Get-TargetItems -Target $Target -OlderThan $OlderThan
    if ($items.Count -eq 0) {
        return [pscustomobject]@{ Removed = 0; Failed = 0 }
    }

    if ($Target.NeedsWindowsUpdateStopped) {
        Stop-WindowsUpdateServices
    }

    $removed = 0
    $failed = 0

    # try/finally makes sure the update services are started again even if something breaks.
    try {
        foreach ($item in $items) {
            try {
                # ShouldProcess returns $false under -WhatIf and asks under -Confirm.
                if ($PSCmdlet.ShouldProcess($item.FullName, 'Remove cleanup item')) {
                    Remove-Item -LiteralPath $item.FullName -Force -ErrorAction Stop
                    $removed++
                }
            }
            catch {
                # Files in use by a running program cannot be deleted. That is normal for temp folders.
                $failed++
                Write-Log "Could not remove $($item.FullName): $($_.Exception.Message)" 'WARN'
            }
        }

        # Tidy up folders that are now empty (only when there is no file pattern, i.e. whole-folder targets).
        if (-not $Target.Pattern) {
            Remove-EmptyFolders -Path $Target.Path
        }
    }
    finally {
        if ($Target.NeedsWindowsUpdateStopped) {
            Start-WindowsUpdateServices
        }
    }

    return [pscustomobject]@{ Removed = $removed; Failed = $failed }
}

# Backup-RegistryKey exports a registry key to a .reg file (double-click it to restore).
function Backup-RegistryKey {
    param(
        [Parameter(Mandatory = $true)][string]$RegistryPath,
        [Parameter(Mandatory = $true)][string]$BackupDirectory
    )

    # Replace characters that are not allowed in file names with _.
    $safeName = ($RegistryPath -replace '[\\/:*?"<>| ]', '_') + '.reg'
    $backupPath = Join-Path $BackupDirectory $safeName

    try {
        # reg.exe is a native Windows tool. *> $null hides all its output.
        & reg.exe export $RegistryPath $backupPath /y *> $null
        # Native programs report success with exit code 0, stored in $LASTEXITCODE.
        if ($LASTEXITCODE -eq 0) {
            Write-Log "Registry backup created: $backupPath" 'OK'
            return $true
        }
    }
    catch {
        Write-Log "Could not export ${RegistryPath}: $($_.Exception.Message)" 'WARN'
    }

    return $false
}

# Get-SafeRegistryCleanupCandidate lists the few registry keys this script is willing to clean.
# They only hold usage history (recent files, Run box entries), never settings programs depend on.
function Get-SafeRegistryCleanupCandidate {
    $candidates = @(
        @{
            Name = 'Run dialog history'
            RegistryPath = 'HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\RunMRU'
            # The Registry:: prefix lets normal cmdlets (Get-Item, Remove-Item...) work on the registry.
            PowerShellPath = 'Registry::HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Explorer\RunMRU'
            Type = 'ValuesExceptDefault'
        },
        @{
            Name = 'Explorer recent documents history'
            RegistryPath = 'HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\RecentDocs'
            PowerShellPath = 'Registry::HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Explorer\RecentDocs'
            Type = 'SubkeysAndValues'
        },
        @{
            Name = 'Explorer typed paths history'
            RegistryPath = 'HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\TypedPaths'
            PowerShellPath = 'Registry::HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Explorer\TypedPaths'
            Type = 'ValuesExceptDefault'
        }
    )

    foreach ($candidate in $candidates) {
        if (Test-Path -LiteralPath $candidate.PowerShellPath) {
            $itemCount = 0

            try {
                # Registry values show up as properties. The PS* ones are added by PowerShell itself.
                $property = Get-ItemProperty -LiteralPath $candidate.PowerShellPath -ErrorAction SilentlyContinue
                if ($property) {
                    $itemCount += @($property.PSObject.Properties |
                        Where-Object { $_.Name -notlike 'PS*' -and $_.Name -ne '(default)' }).Count
                }

                # Subkeys are listed like folders.
                $itemCount += @(Get-ChildItem -LiteralPath $candidate.PowerShellPath -ErrorAction SilentlyContinue).Count
            }
            catch {
                Write-Log "Could not inspect registry candidate $($candidate.Name): $($_.Exception.Message)" 'WARN'
            }

            [pscustomobject]@{
                Name = $candidate.Name
                RegistryPath = $candidate.RegistryPath
                PowerShellPath = $candidate.PowerShellPath
                Type = $candidate.Type
                ItemCount = $itemCount
            }
        }
    }
}

# Remove-RegistryValuesExceptDefault deletes every value in a key except the (default) one.
function Remove-RegistryValuesExceptDefault {
    param([Parameter(Mandatory = $true)][string]$Path)

    $property = Get-ItemProperty -LiteralPath $Path -ErrorAction SilentlyContinue
    if (-not $property) { return }
    $names = @($property.PSObject.Properties |
        Where-Object { $_.Name -notlike 'PS*' -and $_.Name -ne '(default)' } |
        Select-Object -ExpandProperty Name)

    foreach ($name in $names) {
        Remove-ItemProperty -LiteralPath $Path -Name $name -Force -ErrorAction SilentlyContinue
    }
}

# Clear-SafeRegistryCandidate backs up one key and then cleans it.
function Clear-SafeRegistryCandidate {
    param(
        [Parameter(Mandatory = $true)]$Candidate,
        [Parameter(Mandatory = $true)][string]$BackupDirectory,
        [switch]$PreviewOnly
    )

    if ($PreviewOnly) {
        Write-Log "Preview: would clean registry key $($Candidate.RegistryPath)"
        return
    }

    # No backup, no delete. This is the safety rule for anything registry related.
    if (-not (Backup-RegistryKey -RegistryPath $Candidate.RegistryPath -BackupDirectory $BackupDirectory)) {
        Write-Log "Skipping $($Candidate.Name) because backup failed." 'WARN'
        return
    }

    try {
        if ($Candidate.Type -eq 'SubkeysAndValues') {
            # Remove the subkeys first...
            Get-ChildItem -LiteralPath $Candidate.PowerShellPath -ErrorAction SilentlyContinue |
                Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
        }
        # ...then the values (both types need this step).
        Remove-RegistryValuesExceptDefault -Path $Candidate.PowerShellPath

        Write-Log "Cleaned registry candidate: $($Candidate.Name)" 'OK'
    }
    catch {
        Write-Log "Could not clean registry candidate $($Candidate.Name): $($_.Exception.Message)" 'WARN'
    }
}

# Invoke-RegistryCleanup shows the candidates, asks, backs up and cleans.
function Invoke-RegistryCleanup {
    param([switch]$PreviewOnly)

    $candidates = @(Get-SafeRegistryCleanupCandidate)
    if ($candidates.Count -eq 0) {
        Write-Log 'No conservative registry cleanup candidates found.'
        return
    }

    Write-Log 'Registry candidates found. These are usage-history entries, not deep registry cleaning.'
    $candidates | Format-Table Name, RegistryPath, ItemCount -AutoSize | Out-Host

    if ($PreviewOnly) {
        foreach ($candidate in $candidates) {
            Clear-SafeRegistryCandidate -Candidate $candidate -BackupDirectory $env:TEMP -PreviewOnly
        }
        return
    }

    if (-not (Confirm-YesNo 'Clean these registry history entries after exporting backups?')) {
        Write-Log 'Registry cleanup skipped.'
        return
    }

    # Each run gets its own timestamped backup folder.
    $backupDirectory = Join-Path $env:TEMP "temp_cleaner_registry_backup_$(Get-Date -Format 'yyyyMMdd_HHmmss')"
    New-Item -Path $backupDirectory -ItemType Directory -Force | Out-Null

    foreach ($candidate in $candidates) {
        Clear-SafeRegistryCandidate -Candidate $candidate -BackupDirectory $backupDirectory
    }
}

# Invoke-RecycleBinCleanup empties the Recycle Bin after asking.
function Invoke-RecycleBinCleanup {
    param([switch]$PreviewOnly)

    if ($SkipRecycleBin) {
        Write-Log 'Recycle Bin cleanup skipped by parameter.'
        return
    }

    try {
        if ($PreviewOnly) {
            Write-Log 'Preview: would empty the Recycle Bin.'
            return
        }

        if (Confirm-YesNo 'Empty the Recycle Bin?') {
            # -Force skips the built-in "are you sure" prompt (we already asked).
            Clear-RecycleBin -Force -ErrorAction Stop
            Write-Log 'Recycle Bin emptied.' 'OK'
        }
        else {
            Write-Log 'Recycle Bin cleanup skipped.'
        }
    }
    catch {
        Write-Log "Recycle Bin cleanup failed: $($_.Exception.Message)" 'WARN'
    }
}

# Invoke-MaintenanceTasks runs the extra Windows maintenance steps.
function Invoke-MaintenanceTasks {
    param([switch]$PreviewOnly)

    if ($PreviewOnly) {
        Write-Log 'Preview: would flush DNS cache.'
    }
    else {
        try {
            # Clears remembered website addresses; fixes some "site not found" problems.
            Clear-DnsClientCache -ErrorAction Stop
            Write-Log 'DNS cache flushed.' 'OK'
        }
        catch {
            Write-Log "DNS cache flush failed: $($_.Exception.Message)" 'WARN'
        }
    }

    if (Test-IsAdministrator) {
        Write-Log 'Checking Windows component store health/cleanup recommendation...'
        # & runs a native program. /AnalyzeComponentStore only reads; it changes nothing.
        & dism.exe /Online /Cleanup-Image /AnalyzeComponentStore
        if ($LASTEXITCODE -ne 0) {
            Write-Log "DISM component analysis failed (exit code $LASTEXITCODE)." 'WARN'
        }
    }
    else {
        Write-Log 'Skipping DISM component store analysis because it needs Administrator privileges.' 'WARN'
    }

    if ($IncludeComponentCleanup) {
        if ($PreviewOnly) {
            Write-Log 'Preview: would run DISM StartComponentCleanup.'
        }
        elseif (-not (Test-IsAdministrator)) {
            Write-Log 'Component cleanup needs Administrator privileges. Skipped.' 'WARN'
        }
        elseif (Confirm-YesNo 'Run Windows component store cleanup? This can take several minutes.') {
            & dism.exe /Online /Cleanup-Image /StartComponentCleanup
            if ($LASTEXITCODE -eq 0) {
                Write-Log 'Windows component store cleanup completed.' 'OK'
            }
            else {
                Write-Log "DISM component cleanup failed (exit code $LASTEXITCODE)." 'WARN'
            }
        }
    }
}

# Invoke-TempCleaner is the main workflow that ties every step together.
function Invoke-TempCleaner {
    Request-Administrator

    # Preview if the user passed -WhatIfOnly OR the standard -WhatIf.
    $previewOnly = $WhatIfOnly -or $WhatIfPreference
    # AddDays with a negative number goes back in time. [Math]::Max stops negative ages.
    $olderThan = (Get-Date).AddDays(-[Math]::Max(0, $MinimumFileAgeDays))

    Write-Log "Log file: $LogPath"
    Write-Log "Scanning files older than $MinimumFileAgeDays day(s)."

    $preview = Get-CleanupPreview -OlderThan $olderThan
    $totalBytes = ($preview | Measure-Object -Property Bytes -Sum).Sum

    Write-Host ''
    # A calculated property shows the byte count as friendly text in the table.
    $preview |
        Select-Object Name, Path, ItemCount, @{ Name = 'Size'; Expression = { Convert-BytesToFriendlySize $_.Bytes } }, Skipped |
        Format-Table -AutoSize | Out-Host

    Write-Log "Estimated reclaimable temporary file space: $(Convert-BytesToFriendlySize $totalBytes)"

    if ($previewOnly) {
        Write-Log 'Preview mode is enabled. No temporary files will be deleted.' 'WARN'
    }
    elseif ($totalBytes -le 0) {
        Write-Log 'No temporary file cleanup candidates found.'
    }
    elseif (-not (Confirm-YesNo 'Remove the listed temporary file candidates?')) {
        Write-Log 'Temporary file cleanup skipped.'
    }
    else {
        foreach ($row in $preview) {
            if ($row.Skipped) {
                Write-Log "Skipping $($row.Name): $($row.Skipped)" 'WARN'
                continue
            }

            $result = Remove-CleanupTargetItems -Target $row.Target -OlderThan $olderThan
            Write-Log "$($row.Name): removed $($result.Removed), failed $($result.Failed)."
        }
    }

    Invoke-RecycleBinCleanup -PreviewOnly:$previewOnly

    # -PreviewOnly:$previewOnly passes a switch on or off from a variable.
    if ($IncludeRegistryCleanup) {
        Invoke-RegistryCleanup -PreviewOnly:$previewOnly
    }
    else {
        $registryCandidates = @(Get-SafeRegistryCleanupCandidate)
        if ($registryCandidates.Count -gt 0) {
            Write-Log 'Registry candidates found. These are conservative usage-history entries only.'
            $registryCandidates | Format-Table Name, RegistryPath, ItemCount -AutoSize | Out-Host
        }
        else {
            Write-Log 'No conservative registry cleanup candidates found.'
        }

        Write-Log 'Registry deletion is opt-in. Rerun with -IncludeRegistryCleanup to clean these entries after backup.'
    }

    Invoke-MaintenanceTasks -PreviewOnly:$previewOnly
    Write-Log 'Cleanup workflow finished.' 'OK'
}

# Start the script.
Invoke-TempCleaner
