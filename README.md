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
