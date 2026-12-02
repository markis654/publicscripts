# Public scripts

## Invoke-AppStoreUpdates.ps1

Requests a background Microsoft Store application update scan through the
Windows Enterprise Modern App Management WMI Bridge provider. Run it on a
Windows 10 or Windows 11 client as Local System, for example from a device
management or software deployment tool.

```powershell
.\Invoke-AppStoreUpdates.ps1
```

Use `-WhatIf` to show the proposed action without starting a scan. Exit code
`0` means the scan request was accepted (or skipped with `-WhatIf`); exit code
`1` means the request failed. A successful request does not mean that all
application updates have finished installing.

## Enable-MSFTAppStoreAutoUpdates.ps1

Enables automatic Microsoft Store app updates by setting the machine-level
`AutoDownload` policy to `4`. If the Microsoft Store Install Service is
disabled, the script sets its startup type to Manual. Run Enable mode as Local
System or an elevated administrator on Windows 10 or Windows 11.

```powershell
.\Enable-MSFTAppStoreAutoUpdates.ps1
.\Enable-MSFTAppStoreAutoUpdates.ps1 -Mode Audit
.\Enable-MSFTAppStoreAutoUpdates.ps1 -WhatIf
```

Audit mode reports the policy and service state without changing either one.
`-WhatIf` shows proposed changes and skips logging. Normal runs write a log;
use `-LogPath` to choose its location. Exit code `0` means success, `10` means
Enable mode was not elevated, and `20` means verification or execution failed.
Group Policy, MDM, or a security baseline can later replace the setting.

The `AutoDownload` policy values are documented in [Microsoft's MSIX Group
Policy guidance](https://learn.microsoft.com/windows/msix/group-policy-msix).
