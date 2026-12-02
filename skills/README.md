# Skills

## [pdq-connect](pdq-connect/SKILL.md)

A Codex skill for PDQ Connect administration, packages, scripts, scanners,
reports, agents, and API work. The package includes the skill instructions,
Codex interface metadata, and an optional PowerShell helper for building a
local documentation cache.

To install it, copy the `pdq-connect` folder into
`~/.codex/skills/pdq-connect` (or `$CODEX_HOME/skills/pdq-connect` when
`CODEX_HOME` is set). Keep its folder structure intact.

PDQ Help Center articles and images are not included in this repository.
The skill links to live official documentation. To build an optional local
cache, run `scripts/Invoke-RefreshPdqConnectKb.ps1` from the installed
skill folder in Windows PowerShell. The generated `references/kb` directory
is ignored by Git.
