# Security Policy

## Supported versions

Security fixes target the latest released build of **walstad loom** (this repo: [mhsenkow/SimFish](https://github.com/mhsenkow/SimFish)). Older tags are best-effort only.

## Scope

This project is a **desktop Godot game** with:

- **Local saves** under the Godot user data directory (tank state on disk; no cloud account server)
- **Optional Steam** integration for desktop builds (Steamworks where available)
- **Optional local LLM** (Guardian / in-process model on supported desktop platforms; not a network API we operate)

Out of scope for this policy unless they clearly affect player machines or save integrity: pure gameplay balance, visual/audio bugs, and content requests.

## Reporting a vulnerability

Prefer **[GitHub private vulnerability reporting](https://github.com/mhsenkow/SimFish/security/advisories/new)** so details stay non-public until a fix ships.

If private reporting is unavailable, open a **[GitHub issue](https://github.com/mhsenkow/SimFish/issues)** and mark it clearly as a security concern (avoid pasting exploit steps or secrets in the title).

Please include:

- Affected platform / build (e.g. macOS release zip, Steam, from-source)
- Impact (data exposure, code execution, save corruption, etc.)
- Steps to reproduce or a minimal proof

We do **not** currently offer a bug bounty or paid reward for reports.

## Response

We will acknowledge reports when we can and prioritize issues that risk player machines, local data, or Steam/account-adjacent surfaces. There is no fixed SLA for a solo indie project.
