#Requires -Version 5.1

<#
.SYNOPSIS
    Requests a background Microsoft Store application update scan.

.DESCRIPTION
    Uses the Windows Enterprise Modern App Management WMI Bridge provider to
    request a background scan for Microsoft Store application updates. The
    script is intended to run on a Windows client as Local System, such as
    through a device management or software deployment tool.

    A successful return means Windows accepted the scan request. It does not
    mean that every available application update finished installing before
    the script exited.

.EXAMPLE
    .\Invoke-AppStoreUpdates.ps1
    Starts a background Microsoft Store application update scan.

.EXAMPLE
    .\Invoke-AppStoreUpdates.ps1 -WhatIf
    Shows the proposed action without starting the update scan.

.OUTPUTS
    System.String

.NOTES
    Run as: Local System
    Exit code 0: scan request accepted, or skipped with -WhatIf
    Exit code 1: scan request failed
    Supported client: Windows 10 and Windows 11
#>

[CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'Low')]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$Namespace = 'root\cimv2\mdm\dmmap'
$ClassName = 'MDM_EnterpriseModernAppManagement_AppManagement01'

try {
    if (-not $PSCmdlet.ShouldProcess($env:COMPUTERNAME, 'Start a Microsoft Store application update scan')) {
        Write-Output 'Microsoft Store application update scan was not started.'
        exit 0
    }

    $Instances = @(
        Get-CimInstance `
            -Namespace $Namespace `
            -ClassName $ClassName `
            -ErrorAction Stop
    )

    $Instance = $Instances |
        Where-Object { $_.InstanceID -eq 'AppManagement' } |
        Select-Object -First 1

    if ($null -eq $Instance) {
        throw 'The Enterprise Modern App Management update provider was not found.'
    }

    $Result = Invoke-CimMethod `
        -InputObject $Instance `
        -MethodName 'UpdateScanMethod' `
        -ErrorAction Stop

    if ([int]$Result.ReturnValue -ne 0) {
        throw "The Microsoft Store application update scan returned code $($Result.ReturnValue)."
    }

    Write-Output 'Microsoft Store application update scan started successfully.'
    exit 0
}
catch {
    Write-Error "Unable to start the Microsoft Store application update scan: $($_.Exception.Message)" -ErrorAction Continue
    exit 1
}
