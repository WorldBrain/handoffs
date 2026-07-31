# Handoffs

Handoffs is an open protocol and macOS bridge for securely delivering work from external services into local coding agents.

The first host integration targets Codex. A per-user LaunchAgent maintains outbound, authenticated WebSocket connections to approved providers, discovers known or explicitly enrolled Codex task roots authorized for each provider, and creates tasks in the exact root selected by the provider. Providers own their user authentication and project-selection UX; the bridge owns local authorization, reliable delivery, and Codex lifecycle integration.

> [!IMPORTANT]
> Handoffs is currently in the architecture and planning stage. It is not ready for production installation.

## Design principles

- No public inbound listener: remote connectivity is initiated from the user's Mac.
- Provider-owned authentication: the bridge stores opaque delivery grants but does not implement provider OAuth.
- Exact project selection: providers return a project reference obtained from discovery; the bridge never guesses or maps project names.
- Durable, replay-safe delivery: reconnects reconcile the provider queue and never start a second turn for the same request; ambiguous task creation fails closed for reconciliation.
- Native Codex integration: tasks are created and tracked through supported Codex App Server methods.
- Preserved user control: Codex sandbox and approval policies are never silently weakened, and providers cannot answer local approvals.

## Planned architecture

```mermaid
flowchart LR
    P["Provider services"] -->|"outbound WSS + opaque grant"| D["handoffsd LaunchAgent"]
    A["Provider desktop app or CLI"] -->|"same-user local control socket"| D
    D --> K["macOS Keychain"]
    D --> L["SQLite delivery ledger"]
    D -->|"JSON-RPC over managed control socket"| C["Codex managed App Server daemon"]
    C --> X["Codex tasks and project worktrees"]
```

## Project documents

- [Implementation plan](docs/plans/2026-07-31-001-feat-handoffs-bridge-plan.md)
- [macOS signing and notarization](docs/macos-release.md)
- [Security policy](SECURITY.md)
- [Contributing](CONTRIBUTING.md)

## Status

The public protocol, daemon, CLI, installer, provider conformance kit, and Memex reference integration are planned as separate delivery units. The Swift package and macOS release pipeline are scaffolded now so every tagged release must pass Developer ID signing, Apple notarization, ticket stapling, Gatekeeper assessment, checksum generation, SBOM generation, and provenance attestation. Follow the repository issues and the [Handoffs GitHub Project](https://github.com/orgs/WorldBrain/projects/2) for progress.

## License

MIT. See [LICENSE](LICENSE).
