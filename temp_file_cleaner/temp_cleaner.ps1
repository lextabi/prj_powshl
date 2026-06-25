<# 
Temp Cleaner and Safe Maintenance Script

What this does:
- Prompts to relaunch as Administrator when needed.
- Scans common temporary/cache locations and previews reclaimable space.
- Cleans selected temporary files after confirmation.
- Optionally removes only conservative registry cleanup targets, with backups.
- Runs relevant Windows maintenance checks such as DNS cache flush, recycle bin
  cleanup, Windows component store analysis, and optional component cleanup.

#>

[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [switch]$WhatIfOnly,
    [switch]$SkipAdminPrompt,
    [switch]$IncludeRegistryCleanup,
    [switch]$IncludeWindowsUpdateCache,
    [switch]$IncludeComponentCleanup,
    [switch]$SkipRecycleBin,
    [int]$MinimumFileAgeDays = 1,
    [string]$LogPath = "$env:TEMP\temp_cleaner_$(Get-Date -Format 'yyyyMMdd_HHmmss').log"
)

$ErrorActionPreference = 'Continue'

function Write-Log {
    param(
        [Parameter(Mandatory = $true)][string]$Message,
        [ValidateSet('INFO', 'WARN', 'ERROR', 'OK')][string]$Level = 'INFO'
    )

    $line = "[{0}] [{1}] {2}" -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Level, $Message
    Write-Host $line
    Add-Content -LiteralPath $LogPath -Value $line -ErrorAction SilentlyContinue
}

function Test-IsAdministrator {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = [Security.Principal.WindowsPrincipal]::new($identity)
    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Confirm-YesNo {
    param(
        [Parameter(Mandatory = $true)][string]$Question,
        [bool]$DefaultYes = $false
    )

    $suffix = if ($DefaultYes) { '[Y/n]' } else { '[y/N]' }
    $answer = Read-Host "$Question $suffix"

    if ([string]::IsNullOrWhiteSpace($answer)) {
        return $DefaultYes
    }

    return $answer.Trim().ToLowerInvariant() -in @('y', 'yes')
}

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

    $scriptPath = if ($PSCommandPath) { $PSCommandPath } else { $MyInvocation.MyCommand.Path }
    if ([string]::IsNullOrWhiteSpace($scriptPath)) {
        Write-Log 'Cannot determine script path for elevation. Start PowerShell as Administrator and run again.' 'ERROR'
        return
    }

    $arguments = @(
        '-NoProfile'
        '-ExecutionPolicy'
        'Bypass'
        '-File'
        "`"$scriptPath`""
    )

    foreach ($key in $PSBoundParameters.Keys) {
        if ($key -eq 'SkipAdminPrompt') {
            continue
        }

        $value = $PSBoundParameters[$key]
        if ($value -is [switch] -and $value.IsPresent) {
            $arguments += "-$key"
        }
        elseif ($value -isnot [switch]) {
            $arguments += "-$key"
            $arguments += "`"$value`""
        }
    }

    Start-Process -FilePath 'powershell.exe' -ArgumentList $arguments -Verb RunAs
    exit
}

function Convert-BytesToFriendlySize {
    param([double]$Bytes)

    if ($Bytes -ge 1TB) { return '{0:N2} TB' -f ($Bytes / 1TB) }
    if ($Bytes -ge 1GB) { return '{0:N2} GB' -f ($Bytes / 1GB) }
    if ($Bytes -ge 1MB) { return '{0:N2} MB' -f ($Bytes / 1MB) }
    if ($Bytes -ge 1KB) { return '{0:N2} KB' -f ($Bytes / 1KB) }
    return '{0:N0} bytes' -f $Bytes
}

function Get-CleanupTarget {
    $targets = @(
        @{
            Name = 'Current user temp'
            Path = $env:TEMP
            RequiresAdmin = $false
            DeleteRoot = $false
        },
        @{
            Name = 'Windows temp'
            Path = "$env:WINDIR\Temp"
            RequiresAdmin = $true
            DeleteRoot = $false
        },
        @{
            Name = 'Prefetch cache'
            Path = "$env:WINDIR\Prefetch"
            RequiresAdmin = $true
            DeleteRoot = $false
        },
        @{
            Name = 'Thumbnail cache'
            Path = "$env:LOCALAPPDATA\Microsoft\Windows\Explorer"
            Pattern = 'thumbcache_*.db'
            RequiresAdmin = $false
            DeleteRoot = $false
        },
        @{
            Name = 'Crash dumps'
            Path = "$env:LOCALAPPDATA\CrashDumps"
            RequiresAdmin = $false
            DeleteRoot = $false
        },
        @{
            Name = 'Windows error reports'
            Path = "$env:ProgramData\Microsoft\Windows\WER\ReportArchive"
            RequiresAdmin = $true
            DeleteRoot = $false
        },
        @{
            Name = 'Windows error report queue'
            Path = "$env:ProgramData\Microsoft\Windows\WER\ReportQueue"
            RequiresAdmin = $true
            DeleteRoot = $false
        },
        @{
            Name = 'Delivery Optimization cache'
            Path = "$env:ProgramData\Microsoft\Windows\DeliveryOptimization\Cache"
            RequiresAdmin = $true
            DeleteRoot = $false
        }
    )

    if ($IncludeWindowsUpdateCache) {
        $targets += @{
            Name = 'Windows Update download cache'
            Path = "$env:WINDIR\SoftwareDistribution\Download"
            RequiresAdmin = $true
            DeleteRoot = $false
            NeedsWindowsUpdateStopped = $true
        }
    }

    return $targets
}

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
        return @(Get-ChildItem -LiteralPath $Target.Path -Filter $pattern -Force -Recurse -ErrorAction SilentlyContinue |
            Where-Object {
                $_.LastWriteTime -lt $OlderThan -and
                $_.FullName -ne $Target.Path
            })
    }
    catch {
        Write-Log "Could not scan $($Target.Name): $($_.Exception.Message)" 'WARN'
        return @()
    }
}

function Get-ItemSize {
    param([Parameter(Mandatory = $true)]$Item)

    try {
        if ($Item.PSIsContainer) {
            return [double]((Get-ChildItem -LiteralPath $Item.FullName -Force -Recurse -File -ErrorAction SilentlyContinue |
                Measure-Object -Property Length -Sum).Sum)
        }

        return [double]$Item.Length
    }
    catch {
        return 0
    }
}

function Get-CleanupPreview {
    param([datetime]$OlderThan)

    $isAdmin = Test-IsAdministrator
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
        $bytes = 0

        foreach ($item in $items) {
            $bytes += Get-ItemSize -Item $item
        }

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
            Write-Log "Could not stop service ${serviceName}: $($_.Exception.Message)" 'WARN'
        }
    }
}

function Start-WindowsUpdateServices {
    $services = 'bits', 'wuauserv'
    foreach ($serviceName in $services) {
        try {
            Start-Service -Name $serviceName -ErrorAction SilentlyContinue
        }
        catch {
            Write-Log "Could not start service ${serviceName}: $($_.Exception.Message)" 'WARN'
        }
    }
}

function Remove-CleanupTargetItems {
    param(
        [Parameter(Mandatory = $true)][hashtable]$Target,
        [datetime]$OlderThan,
        [switch]$PreviewOnly
    )

    $items = Get-TargetItems -Target $Target -OlderThan $OlderThan
    if ($items.Count -eq 0) {
        return [pscustomobject]@{ Removed = 0; Failed = 0 }
    }

    if ($Target.NeedsWindowsUpdateStopped -and -not $PreviewOnly) {
        Stop-WindowsUpdateServices
    }

    $removed = 0
    $failed = 0

    foreach ($item in $items) {
        try {
            if ($PreviewOnly) {
                Write-Log "Preview: would remove $($item.FullName)"
                continue
            }

            if ($PSCmdlet.ShouldProcess($item.FullName, 'Remove cleanup item')) {
                Remove-Item -LiteralPath $item.FullName -Recurse -Force -ErrorAction Stop
                $removed++
            }
        }
        catch {
            $failed++
            Write-Log "Could not remove $($item.FullName): $($_.Exception.Message)" 'WARN'
        }
    }

    if ($Target.NeedsWindowsUpdateStopped -and -not $PreviewOnly) {
        Start-WindowsUpdateServices
    }

    return [pscustomobject]@{ Removed = $removed; Failed = $failed }
}

function Backup-RegistryKey {
    param(
        [Parameter(Mandatory = $true)][string]$RegistryPath,
        [Parameter(Mandatory = $true)][string]$BackupDirectory
    )

    $safeName = ($RegistryPath -replace '[\\/:*?"<>| ]', '_') + '.reg'
    $backupPath = Join-Path $BackupDirectory $safeName

    try {
        & reg.exe export $RegistryPath $backupPath /y *> $null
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

function Get-SafeRegistryCleanupCandidate {
    $candidates = @(
        @{
            Name = 'Run dialog history'
            RegistryPath = 'HKCU\Software\Microsoft\Windows\CurrentVersion\Explorer\RunMRU'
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
                $property = Get-ItemProperty -LiteralPath $candidate.PowerShellPath -ErrorAction SilentlyContinue
                if ($property) {
                    $itemCount += @($property.PSObject.Properties |
                        Where-Object { $_.Name -notlike 'PS*' -and $_.Name -ne '(default)' }).Count
                }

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

    if (-not (Backup-RegistryKey -RegistryPath $Candidate.RegistryPath -BackupDirectory $BackupDirectory)) {
        Write-Log "Skipping $($Candidate.Name) because backup failed." 'WARN'
        return
    }

    try {
        if ($Candidate.Type -eq 'ValuesExceptDefault') {
            $property = Get-ItemProperty -LiteralPath $Candidate.PowerShellPath -ErrorAction Stop
            $names = @($property.PSObject.Properties |
                Where-Object { $_.Name -notlike 'PS*' -and $_.Name -ne '(default)' } |
                Select-Object -ExpandProperty Name)

            foreach ($name in $names) {
                Remove-ItemProperty -LiteralPath $Candidate.PowerShellPath -Name $name -Force -ErrorAction SilentlyContinue
            }
        }
        elseif ($Candidate.Type -eq 'SubkeysAndValues') {
            Get-ChildItem -LiteralPath $Candidate.PowerShellPath -ErrorAction SilentlyContinue |
                Remove-Item -Recurse -Force -ErrorAction SilentlyContinue

            $property = Get-ItemProperty -LiteralPath $Candidate.PowerShellPath -ErrorAction SilentlyContinue
            $names = @($property.PSObject.Properties |
                Where-Object { $_.Name -notlike 'PS*' -and $_.Name -ne '(default)' } |
                Select-Object -ExpandProperty Name)

            foreach ($name in $names) {
                Remove-ItemProperty -LiteralPath $Candidate.PowerShellPath -Name $name -Force -ErrorAction SilentlyContinue
            }
        }

        Write-Log "Cleaned registry candidate: $($Candidate.Name)" 'OK'
    }
    catch {
        Write-Log "Could not clean registry candidate $($Candidate.Name): $($_.Exception.Message)" 'WARN'
    }
}

function Invoke-RegistryCleanup {
    param([switch]$PreviewOnly)

    $candidates = @(Get-SafeRegistryCleanupCandidate)
    if ($candidates.Count -eq 0) {
        Write-Log 'No conservative registry cleanup candidates found.'
        return
    }

    Write-Log 'Registry candidates found. These are usage-history entries, not deep registry cleaning.'
    $candidates | Format-Table Name, RegistryPath, ItemCount -AutoSize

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

    $backupDirectory = Join-Path $env:TEMP "temp_cleaner_registry_backup_$(Get-Date -Format 'yyyyMMdd_HHmmss')"
    New-Item -Path $backupDirectory -ItemType Directory -Force | Out-Null

    foreach ($candidate in $candidates) {
        Clear-SafeRegistryCandidate -Candidate $candidate -BackupDirectory $backupDirectory
    }
}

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

function Invoke-MaintenanceTasks {
    param([switch]$PreviewOnly)

    if ($PreviewOnly) {
        Write-Log 'Preview: would flush DNS cache.'
    }
    else {
        try {
            Clear-DnsClientCache
            Write-Log 'DNS cache flushed.' 'OK'
        }
        catch {
            Write-Log "DNS cache flush failed: $($_.Exception.Message)" 'WARN'
        }
    }

    if (Test-IsAdministrator) {
        Write-Log 'Checking Windows component store health/cleanup recommendation...'
        try {
            & dism.exe /Online /Cleanup-Image /AnalyzeComponentStore
        }
        catch {
            Write-Log "DISM component analysis failed: $($_.Exception.Message)" 'WARN'
        }
    }
    else {
        Write-Log 'Skipping DISM component store analysis because it needs Administrator privileges.' 'WARN'
    }

    if ($IncludeComponentCleanup) {
        if ($PreviewOnly) {
            Write-Log 'Preview: would run DISM StartComponentCleanup.'
        }
        elseif (Confirm-YesNo 'Run Windows component store cleanup? This can take several minutes.') {
            try {
                & dism.exe /Online /Cleanup-Image /StartComponentCleanup
                Write-Log 'Windows component store cleanup completed.' 'OK'
            }
            catch {
                Write-Log "DISM component cleanup failed: $($_.Exception.Message)" 'WARN'
            }
        }
    }
}

function Invoke-TempCleaner {
    Request-Administrator

    $previewOnly = $WhatIfOnly -or $WhatIfPreference
    $olderThan = (Get-Date).AddDays(-[Math]::Max(0, $MinimumFileAgeDays))

    Write-Log "Log file: $LogPath"
    Write-Log "Scanning files older than $MinimumFileAgeDays day(s)."

    $preview = Get-CleanupPreview -OlderThan $olderThan
    $totalBytes = ($preview | Measure-Object -Property Bytes -Sum).Sum

    Write-Host ''
    $preview |
        Select-Object Name, Path, ItemCount, @{ Name = 'Size'; Expression = { Convert-BytesToFriendlySize $_.Bytes } }, Skipped |
        Format-Table -AutoSize
    Write-Host ''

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

    if ($IncludeRegistryCleanup) {
        Invoke-RegistryCleanup -PreviewOnly:$previewOnly
    }
    else {
        $registryCandidates = @(Get-SafeRegistryCleanupCandidate)
        if ($registryCandidates.Count -gt 0) {
            Write-Log 'Registry candidates found. These are conservative usage-history entries only.'
            $registryCandidates | Format-Table Name, RegistryPath, ItemCount -AutoSize
        }
        else {
            Write-Log 'No conservative registry cleanup candidates found.'
        }

        Write-Log 'Registry deletion is opt-in. Rerun with -IncludeRegistryCleanup to clean these entries after backup.'
    }

    Invoke-MaintenanceTasks -PreviewOnly:$previewOnly
    Write-Log 'Cleanup workflow finished.' 'OK'
}

Invoke-TempCleaner
