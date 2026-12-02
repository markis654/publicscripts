#Requires -Version 5.1

<#
.SYNOPSIS
Enables automatic Microsoft Store application updates.

.DESCRIPTION
Run as Local System or an elevated administrator. The script configures the
machine-level Microsoft Store AutoDownload policy to 4,
which enables automatic download and installation of Store application updates.
It also restores the Microsoft Store Install Service to Manual startup when the
service has been disabled.

The script is idempotent and verifies the final registry and service state. A
domain Group Policy, MDM policy, or security baseline can reapply a conflicting
setting after the script finishes.

.PARAMETER Mode
Enable applies and verifies the required configuration. Audit reports the current
configuration without changing the policy or service.

.PARAMETER LogPath
Persistent log path. The parent directory is created when necessary. Logging
is also skipped when -WhatIf is used.

.EXAMPLE
.\Enable-MSFTAppStoreAutoUpdates.ps1

Enables automatic Microsoft Store application updates.

.EXAMPLE
.\Enable-MSFTAppStoreAutoUpdates.ps1 -Mode Audit

Reports the current automatic-update policy and Store installation service state.

.EXAMPLE
.\Enable-MSFTAppStoreAutoUpdates.ps1 -WhatIf

Shows the proposed policy and service changes without applying them.

.OUTPUTS
None. Status is written to the console and, except with -WhatIf, the log.

.NOTES
Run as: Local System or an elevated administrator for Enable mode.
Exit codes: 0=Success, 10=Not elevated, 20=Verification or runtime failure.
Supports Windows 10 and Windows 11 with Windows PowerShell 5.1 or later.
#>

[CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'Medium')]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute(
    'PSAvoidUsingWriteHost',
    '',
    Justification = 'Color-coded console output accompanies the persistent log.'
)]
param(
    [Parameter()]
    [ValidateSet('Enable', 'Audit')]
    [string]$Mode = 'Enable',

    [Parameter()]
    [ValidateNotNullOrEmpty()]
    [string]$LogPath = 'C:\Logs\Enable-MSFTAppStoreAutoUpdates.log'
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$RegistryPath = 'Registry::HKEY_LOCAL_MACHINE\SOFTWARE\Policies\Microsoft\WindowsStore'
$ValueName = 'AutoDownload'
$DesiredValue = 4
$InstallServiceName = 'InstallService'

function Write-StoreUpdateLog {
    <#
    .SYNOPSIS
    Writes a timestamped message to the console and persistent log.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [string]$Message,

        [Parameter()]
        [ValidateSet('INFO', 'SUCCESS', 'WARNING', 'ERROR')]
        [string]$Level = 'INFO'
    )

    $Color = switch ($Level) {
        'SUCCESS' { 'Green' }
        'WARNING' { 'Yellow' }
        'ERROR' { 'Red' }
        default { 'White' }
    }

    $Line = '{0} [{1}] {2}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Level, $Message
    Add-Content -LiteralPath $LogPath -Value $Line -Encoding UTF8
    Write-Host $Line -ForegroundColor $Color
}

function Test-IsAdministrator {
    <#
    .SYNOPSIS
    Returns true when the current process is elevated.
    #>
    [CmdletBinding()]
    param()

    $Identity = [System.Security.Principal.WindowsIdentity]::GetCurrent()
    $Principal = New-Object -TypeName System.Security.Principal.WindowsPrincipal -ArgumentList $Identity
    return $Principal.IsInRole([System.Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Get-StoreUpdateState {
    <#
    .SYNOPSIS
    Returns the current Store automatic-update policy and service state.
    #>
    [CmdletBinding()]
    param()

    $AutoDownload = $null
    if (Test-Path -LiteralPath $RegistryPath) {
        $AutoDownload = Get-ItemPropertyValue -LiteralPath $RegistryPath -Name $ValueName -ErrorAction SilentlyContinue
    }

    $InstallService = Get-CimInstance -ClassName Win32_Service -Filter "Name='$InstallServiceName'" -ErrorAction SilentlyContinue

    return [pscustomobject]@{
        AutoDownload            = $AutoDownload
        InstallServicePresent   = $null -ne $InstallService
        InstallServiceStartMode = if ($null -ne $InstallService) { $InstallService.StartMode } else { $null }
        AutomaticUpdatesEnabled = $AutoDownload -eq $DesiredValue -and
            ($null -eq $InstallService -or $InstallService.StartMode -ne 'Disabled')
    }
}

$LogDirectory = Split-Path -Path $LogPath -Parent
if (-not [string]::IsNullOrWhiteSpace($LogDirectory) -and -not (Test-Path -LiteralPath $LogDirectory -PathType Container)) {
    $null = New-Item -Path $LogDirectory -ItemType Directory -Force
}

try {
    Write-StoreUpdateLog -Message ('=' * 72)
    Write-StoreUpdateLog -Message "Starting Microsoft Store automatic-update task in '$Mode' mode."

    $InitialState = Get-StoreUpdateState
    Write-StoreUpdateLog -Message "Current AutoDownload value: $($InitialState.AutoDownload)."
    Write-StoreUpdateLog -Message "Microsoft Store Install Service present: $($InitialState.InstallServicePresent); start mode: $($InitialState.InstallServiceStartMode)."

    if ($Mode -eq 'Audit') {
        if ($InitialState.AutomaticUpdatesEnabled) {
            Write-StoreUpdateLog -Message 'Microsoft Store automatic updates are enabled.' -Level 'SUCCESS'
        }
        else {
            Write-StoreUpdateLog -Message 'Microsoft Store automatic updates are not explicitly enabled or the Store installation service is disabled.' -Level 'WARNING'
        }

        exit 0
    }

    if (-not $WhatIfPreference -and -not (Test-IsAdministrator)) {
        Write-StoreUpdateLog -Message 'Enable mode requires Local System or an elevated administrator.' -Level 'ERROR'
        exit 10
    }

    if (-not (Test-Path -LiteralPath $RegistryPath)) {
        if ($PSCmdlet.ShouldProcess($RegistryPath, 'Create Microsoft Store policy registry key')) {
            $null = New-Item -Path $RegistryPath -Force
            Write-StoreUpdateLog -Message "Created '$RegistryPath'." -Level 'SUCCESS'
        }
    }

    if ($InitialState.AutoDownload -ne $DesiredValue) {
        if ($PSCmdlet.ShouldProcess("$RegistryPath\$ValueName", "Set DWORD value to $DesiredValue")) {
            $null = New-ItemProperty -LiteralPath $RegistryPath -Name $ValueName -PropertyType DWord -Value $DesiredValue -Force
            Write-StoreUpdateLog -Message "Set AutoDownload to $DesiredValue, enabling automatic Store application updates." -Level 'SUCCESS'
        }
    }
    else {
        Write-StoreUpdateLog -Message "AutoDownload is already set to $DesiredValue."
    }

    if ($InitialState.InstallServicePresent -and $InitialState.InstallServiceStartMode -eq 'Disabled') {
        if ($PSCmdlet.ShouldProcess($InstallServiceName, 'Set service startup type to Manual')) {
            Set-Service -Name $InstallServiceName -StartupType Manual -ErrorAction Stop
            Write-StoreUpdateLog -Message 'Restored the Microsoft Store Install Service startup type to Manual.' -Level 'SUCCESS'
        }
    }

    if ($WhatIfPreference) {
        Write-StoreUpdateLog -Message 'WhatIf completed; no policy or service configuration was changed.' -Level 'SUCCESS'
        exit 0
    }

    $FinalState = Get-StoreUpdateState
    if (-not $FinalState.AutomaticUpdatesEnabled) {
        Write-StoreUpdateLog -Message "Verification failed. AutoDownload=$($FinalState.AutoDownload); InstallServiceStartMode=$($FinalState.InstallServiceStartMode)." -Level 'ERROR'
        exit 20
    }

    Write-StoreUpdateLog -Message 'Microsoft Store automatic application updates are enabled and verified.' -Level 'SUCCESS'
    exit 0
}
catch {
    Write-StoreUpdateLog -Message "Unhandled error: $($_.Exception.Message)" -Level 'ERROR'
    exit 20
}
