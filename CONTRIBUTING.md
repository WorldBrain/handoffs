# Contributing

Handoffs is currently plan-first. Before proposing implementation changes, read the [implementation plan](docs/plans/2026-07-31-001-feat-handoffs-bridge-plan.md) and open or join the matching GitHub issue.

## Principles

- Keep the wire protocol provider-neutral and platform-neutral.
- Use only documented Codex interfaces; do not scrape Codex Desktop state.
- Keep provider authentication outside the bridge.
- Never weaken sandbox or approval settings for unattended delivery.
- Never retry an ambiguous App Server task-creation outcome blindly.
- Do not persist prompts, credentials, or absolute paths in ordinary logs.
- Treat protocol and security changes as compatibility changes and document them.

Security vulnerabilities belong in the private reporting channel documented in [SECURITY.md](SECURITY.md), not in public issues.

## Pull requests

Keep pull requests scoped to one implementation unit or issue. Include the requirement IDs addressed, the verification commands run, and any compatibility or security implications.
