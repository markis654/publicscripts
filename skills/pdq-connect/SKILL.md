---
name: pdq-connect
description: Administer, automate, design, review, and troubleshoot PDQ Connect using official PDQ documentation and an optional local Help Center cache. Use for Connect packages, scripts, scanners, groups, reports, custom fields, variables, automations, agents, Windows/macOS management, vulnerabilities, Windows Update, API/MCP integrations, multi-tenancy, deployment failures, or migration from PDQ Deploy & Inventory. Do not use for PDQ Deploy or PDQ Inventory unless the task explicitly concerns migration or product differences.
---

# PDQ Connect

Ground PDQ Connect work in official documentation and keep Connect-specific behavior separate from PDQ Deploy & Inventory. This public skill does not include copies of PDQ articles or images.

## Start here

1. Identify the requested PDQ Connect capability and the execution target: Windows, macOS, tenant administration, or API integration.
2. Search the [official PDQ Connect Help Center](https://connect.pdq.com/hc/en-us/categories/9015154341787-Documentation) for relevant articles. If a local cache has been generated, search `references/kb/INDEX.md` first for article titles and source URLs.
3. Read the relevant official articles. Use cached `references/kb/articles/<id>-<slug>/article.md` files for fast lookup, then check the live source when behavior may have changed.
4. Inspect official screenshots or cached `source.html` and images only when UI wording, field placement, or formatting matters.
5. State any inference that is not explicit in the official material. Use live official PDQ sources when the cache is absent, incomplete, or stale.

If the optional local cache exists, search it efficiently:

```powershell
rg -i "script step|run as|success codes" references/kb/INDEX.md references/kb/articles
```

## Apply the right workflow

### Create or review packages and scripts

- Read the articles for Custom Packages, Deploying Packages, package files, conditions, and the requested step type.
- Determine the required run context, exit/success codes, attachments, timeout, parameters, and target OS before writing code.
- Treat Local System, logged-on user, and deploy-user execution as different security and profile contexts.
- Make endpoint scripts non-interactive, bounded by timeouts, explicit about exit codes, and useful in PDQ deployment output.
- Do not assume PDQ Deploy package XML, variables, repository paths, or console behavior apply to Connect.

### Build scanners, groups, reports, or custom fields

- Read the matching Scanners, Groups, Reports, Custom fields, and Variables articles.
- Separate live runtime conditions from inventory data collected by the agent or a scanner.
- Return compact, stable scanner data that can be filtered or reported; avoid decorative console output.
- Verify the supported operators, data types, refresh behavior, and permissions in official documentation.

### Diagnose deployments or agents

- Establish the exact deployment, package version, failed step, return code, output log, device OS, agent state, and execution identity.
- Distinguish queued/offline behavior from an actively running or failed step.
- Use official network, system-requirement, agent, and troubleshooting articles before recommending firewall, proxy, service, or reinstall changes.
- Prefer reversible diagnostics before agent removal, package changes, or broad endpoint remediation.

### Work with API, MCP, integrations, or multi-tenancy

- Read current official API/MCP or integration articles before implementing endpoints, authentication, permissions, or schemas.
- Never invent an endpoint from a UI route or from PDQ Deploy & Inventory conventions.
- Keep secrets out of scripts, logs, manifests, and examples.
- Confirm tenant and organization scope before any state-changing operation.

## Deliverables

When producing a PDQ Connect script or configuration, include:

- intended PDQ Connect location and step type;
- supported OS and PowerShell/runtime assumptions;
- execution identity and privilege expectations;
- parameters, attachments, conditions, timeout, success codes, and reboot behavior where applicable;
- validation or rollback guidance proportional to risk;
- the official PDQ Connect article URLs used.

## Optional local documentation cache

Run the refresh script if a searchable offline cache would help. It downloads public PDQ Help Center articles and images to `references/kb/`, which is excluded from this repository:

```powershell
& "./scripts/Invoke-RefreshPdqConnectKb.ps1" -Confirm:$false
```

Run the command from the `pdq-connect` skill folder. The script uses PDQ Connect's public Help Center API, saves Markdown, raw HTML, plain text, images, per-article manifests, and generates `references/kb/INDEX.md` plus `manifest.json`. Use `-Prune` only when intentionally removing local folders for articles no longer returned by the API.

## Guardrails

- Treat PDQ Connect as a cloud product with endpoint agents; do not silently substitute PDQ Deploy & Inventory behavior.
- Use only official PDQ sources for technical claims when browsing.
- Do not expose credentials, tenant identifiers, device names, or deployment logs in examples.
- Do not initiate deployments, modify tenants, or change endpoint state unless the user asked for implementation and the target scope is clear.
- Do not reproduce whole vendor articles in responses; summarize and link to the official source.
