# PDQ Connect Scripts

These PowerShell scripts are designed for PDQ Connect PowerShell Script steps
on Windows 10 and Windows 11. Run the steps as Local System. They can also be
run directly with Windows PowerShell 5.1 or later; see each script's help for
its requirements and exit codes.

## Updates

### [Invoke-AppStoreUpdates.ps1](<Updates/Invoke-AppStoreUpdates.ps1>)

Requests a background Microsoft Store app update scan through the Windows
Enterprise Modern App Management WMI Bridge provider. Exit code `0` means
Windows accepted the request, or the action was skipped with `-WhatIf`;
`1` means the request failed. An accepted request does not mean all updates
have finished installing.

### [Enable-MSFTAppStoreAutoUpdates.ps1](<Updates/Enable-MSFTAppStoreAutoUpdates.ps1>)

Sets the machine-level `AutoDownload` policy to `4` to enable automatic
Microsoft Store app updates. If the Microsoft Store Install Service is
disabled, the script sets its startup type to Manual. Enable mode requires
Local System or an elevated administrator. `-Mode Audit` reports the policy
and service state without changing them; `-WhatIf` previews changes.

Normal runs write a log to `C:\Logs\Enable-MSFTAppStoreAutoUpdates.log`.
Use `-LogPath` to choose another location. `-WhatIf` skips logging. Exit
code `0` means success, `10` means Enable mode was not elevated, and `20`
means verification or execution failed. Group Policy, MDM, or a security
baseline can later replace the setting.

The `AutoDownload` policy values are documented in [Microsoft's MSIX Group
Policy guidance](https://learn.microsoft.com/windows/msix/group-policy-msix).
