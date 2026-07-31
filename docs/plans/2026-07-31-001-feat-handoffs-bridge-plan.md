---
title: Handoffs Bridge - Plan
type: feat
date: 2026-07-31
deepened: 2026-07-31
artifact_contract: ce-unified-plan/v1
artifact_readiness: implementation-ready
execution: code
product_contract_source: ce-plan-bootstrap
---

# Handoffs Bridge - Plan

## Goal Capsule

Build a public, provider-neutral Handoffs protocol and a macOS 13+ per-user helper that reliably creates Codex tasks from approved external services without exposing an inbound internet listener or transferring provider authentication and project-selection responsibilities into the helper.

Authority order is: the confirmed product scope in this plan; supported Codex App Server behavior; the public Handoffs protocol; then existing Memex implementation patterns. Existing Memex behavior is evidence, not a compatibility contract.

The first release targets Codex on macOS. The wire protocol must remain portable. Implementation stops rather than scraping Codex Desktop state, accepting arbitrary remote filesystem paths, weakening Codex approvals, or inventing an undocumented App Server dependency.

The implementation profile is a Swift 6 package, a signed universal macOS executable, a per-user LaunchAgent, a local control CLI, a durable SQLite ledger, and outbound WSS provider sessions. Each implementation unit should land independently in dependency order. The final unit owns public release preparation and removal of abandoned experimental code.

## Product Contract

### Summary

Handoffs separates provider-specific product logic from local agent delivery. A provider authenticates its own user, issues an opaque delivery grant, presents the user with projects returned by the helper, and submits a handoff with the exact selected project reference. The helper validates that reference, starts a Codex task through App Server, durably records the returned task identifier, and reports lifecycle changes to the provider.

### Problem Frame

Codex plugins and MCP servers run only while their host keeps them alive, so they cannot own an always-on connection. A remote service cannot safely initiate a connection into a user's Mac, and a plugin cannot silently create durable desktop tasks merely because it receives a WebSocket event. The missing layer is a user-installed, OS-managed process that owns outbound connectivity, local authorization, durable recovery, and the supported App Server task lifecycle.

### Actors

- **User:** installs the helper, authorizes providers and capabilities, and retains Codex approval control.
- **Provider service:** owns user authentication, its durable queue, handoff creation, and project-selection UX.
- **Provider bootstrap:** a provider's native client or web product exports a short-lived signed registration bundle after its own authentication flow; Handoffs owns the local import and consent affordance.
- **Handoffs helper:** owns local provider authorization, outbound connections, project discovery pass-through, delivery durability, and host routing.
- **Codex App Server:** creates tasks, starts turns, emits lifecycle events, and enforces the user's Codex configuration.

### Requirements

- **R1 — Public and provider-neutral:** Publish a versioned protocol and reference host whose core types contain no Memex-specific endpoints, identifiers, or authentication logic.
- **R2 — Always-on macOS host:** Install a per-user LaunchAgent that starts at login, survives crashes with bounded restart behavior, and does not require root at runtime.
- **R3 — Outbound-only remote connectivity:** The helper initiates WSS sessions to explicitly approved provider endpoints and exposes no remotely reachable listener.
- **R4 — Provider-owned authentication:** Providers perform OAuth or equivalent authentication and give the helper only an opaque, revocable delivery grant; the helper never handles provider passwords or OAuth client secrets.
- **R5 — Local authorization:** First-time provider registration requires user-presence authentication and records separately approved capabilities plus an explicit all-projects grant or project-reference allowlist. Capability, project, or endpoint expansion requires renewed consent.
- **R6 — Project discovery pass-through:** A provider with `projects:read` can request only the Codex task roots permitted by its local project grant and receive exact project references that it can return unchanged in a handoff.
- **R7 — No project inference:** The helper validates an exact returned project reference against a fresh catalog but never matches names, aliases, URLs, or folder basenames and never substitutes another project.
- **R8 — Reliable handoff creation:** A handoff with `handoffs:create`, a valid project reference, and a unique provider request ID creates at most one started Codex turn in that project; ambiguous task-creation outcomes never trigger blind recreation.
- **R9 — Durable replay safety:** WebSocket notifications wake the helper; connection and restart recovery reconcile the provider's durable queue, atomically claim work, reuse a committed Codex thread mapping, and quarantine an uncommitted ambiguous outcome for reconciliation.
- **R10 — Two-stage acknowledgement:** The helper durably records the stable Codex thread ID before `turn/start`, then starts the turn and asynchronously replays task-created, running, needs-attention, completed, failed, interrupted, outcome-unknown, and provider-confirmed updates until acknowledged.
- **R11 — Preserve Codex controls:** The helper does not override sandbox, approval, model, tool, or network policies supplied by the user's Codex configuration; approval requests enter a trusted local approval queue and can never be answered by the provider.
- **R12 — Multi-provider isolation:** Multiple providers can connect concurrently without sharing grants, queue cursors, capabilities, rate budgets, task mappings, or diagnostics; bounded global and per-provider concurrency leaves workspace scheduling to Codex.
- **R13 — Secret and privacy safety:** Store grants in macOS Keychain, keep non-secret state in user-protected storage, and omit grants, prompts, full paths, and Codex credentials from ordinary logs.
- **R14 — Operable distribution:** Ship status, diagnostics, provider revocation, install, upgrade, and uninstall commands plus signed and notarized release artifacts and checksums.
- **R15 — Compatibility visibility:** Publish protocol, provider, Codex CLI, App Server, and macOS compatibility information; fail closed with an actionable error for unsupported combinations.

### User Flows

#### F1. Install and start

1. The user installs a signed package or verified source build.
2. The installer resolves the absolute Codex executable path, installs the per-user LaunchAgent, and starts it.
3. `handoffs status` reports daemon, Codex adapter, ledger, and provider health without revealing secrets.

#### F2. Register a provider

1. The provider completes provider-owned authentication in its native or web product.
2. It hands the user a short-lived signed `.handoffs-provider` registration bundle containing the provider-origin-bound manifest, WSS endpoint, requested capabilities, requested project grant, one-time nonce, and opaque bootstrap grant.
3. The user runs `handoffs providers import <bundle>`, or a native provider client submits the same bundle to the local control API.
4. The helper records a pending request and returns a short approval code without storing the grant outside Keychain staging.
5. The user independently runs `handoffs providers approve <code>`, reviews the exact provider origin, endpoint, capabilities, and project grant, then completes a macOS LocalAuthentication prompt.
6. The helper consumes the nonce, commits the approved provider and project grant, stores the exchanged delivery grant in Keychain, securely removes any imported temporary bundle, and opens the provider session.

#### F3. Discover and select a project

1. The provider requests `projects.list` over its authenticated session.
2. The helper asks its Codex project-catalog adapter for supported task roots.
3. The helper filters the catalog through that provider's project grant and returns exact canonical project references only when the provider has `projects:read`.
4. The provider owns display, search, and selection and stores the selected reference with its handoff.

The v1 Codex adapter defines a project as a canonical, existing `cwd` observed through supported App Server `thread/list` results or explicitly enrolled by the user with `handoffs projects enroll <path>`. This covers known task roots and an authorized first-handoff path without claiming parity with every Codex Desktop saved project. The provider still receives and returns the exact root; the helper performs no name resolution. A richer supported Codex catalog method can replace the partial source later, but the helper must not scrape desktop state.

#### F4. Deliver a handoff

1. A WSS event announces available work, or a reconnect triggers catch-up.
2. The helper synchronizes and atomically claims bounded work from the provider queue.
3. It validates schema, capabilities, request ID, size limits, and the exact project reference.
4. It starts a Codex thread with that `cwd`, records the thread mapping transactionally, and enqueues a replayable task-created update containing the thread ID.
5. It starts one turn without waiting for provider availability, records the turn ID, and follows App Server events until a terminal or needs-attention state while asynchronously replaying each monotonic transition.
6. It acknowledges provider completion only after the provider confirms receipt of the terminal update.

#### F5. Recover

After a network loss, daemon restart, or provider retry, the helper reconnects to Codex's managed App Server daemon, resumes from the provider cursor, reclaims expired leases, reads its delivery mapping, and reconciles the recorded thread and turn state. A crash after App Server may have created a thread but before the mapping commit produces `outcome_unknown`; the helper does not create a replacement automatically.

#### F6. Revoke or uninstall

Revoking a provider closes its connection, deletes its Keychain items, invalidates local capabilities and cursors, and retains only minimal non-secret task history needed for audit or an explicit retention window. Uninstall stops and removes the LaunchAgent, executable, socket, and configurable local state while never deleting Codex tasks or provider-side records.

### Acceptance Examples

- **AE1:** Given two providers with valid grants, when both announce work, each can create tasks within its own concurrency limit and neither can read the other's connection or task state.
- **AE2:** Given a provider sends `projectRef=/repo/a` that was not returned by its latest authorized catalog, when it submits a handoff, the helper rejects it and creates no Codex thread.
- **AE3:** Given thread `T1` was durably mapped and the daemon crashes before provider acknowledgement, when recovery runs, the provider receives `T1`; no `T2` is created.
- **AE3a:** Given the daemon crashes after sending `thread/start` but before durably recording its result, when recovery runs, the delivery becomes `outcome_unknown` and no replacement thread or turn is created automatically.
- **AE4:** Given a task requests command approval, when App Server emits the approval request, the helper reports `needs_attention` and waits for a decision through its trusted local approval surface rather than approving it.
- **AE5:** Given a WSS event is lost, when the helper reconnects, durable synchronization discovers and processes the outstanding request exactly once.
- **AE6:** Given a provider lacks `projects:read` or a project lies outside its project grant, when it requests projects or targets that reference, the helper returns an authorization error without disclosing the excluded label or path.
- **AE7:** Given a root has no stored Codex task, when the user explicitly enrolls it and grants it to a provider, the next discovery response includes that exact root with source `handoffs.enrolled-root`; the helper performs no name matching or desktop scraping.

### Success Criteria

- A signed install starts at login and recovers from a killed daemon without manual reconnection.
- Conformance tests demonstrate zero duplicate started turns across replay and crash-injection scenarios, including fail-closed `outcome_unknown` handling at the irreducibly ambiguous task-creation boundary.
- Every accepted handoff has durable provider request, bridge delivery, and monotonic lifecycle records. Every successfully mapped handoff also has a durable Codex thread ID; `outcome_unknown` records why no thread ID could be committed.
- Provider revocation makes its delivery grant unusable locally and removes it from Keychain.
- Logs and support bundles contain no prompt bodies, bearer tokens, Codex credentials, or unsanitized absolute paths.
- A provider integration can be built from the public protocol and conformance kit without importing Handoffs implementation modules.

### Scope Boundaries

**Included now:** protocol v1; Swift macOS helper and CLI; LaunchAgent packaging; Keychain and SQLite storage; WSS session management; known and explicitly enrolled project-root discovery; Codex App Server adapter; task lifecycle reporting; provider conformance kit; Memex reference integration documentation; signed-release workflow.

**Deferred:** Windows and Linux hosts; provider-triggered cancellation; a GUI settings application; hosted provider directory; automatic self-update; full saved-project parity if Codex publishes a dedicated API; non-Codex agent hosts.

**Excluded:** provider OAuth implementation; provider business logic; project-name matching or route persistence; provider-triggered interruption in v1; remote inbound tunnels; arbitrary remote filesystem paths; prompt interpretation; silent approval; Codex Desktop state scraping; deletion or mutation of existing Codex tasks during uninstall.

### Dependencies and Sources

- Codex App Server documentation: `thread/start`, `turn/start`, `thread/list`, lifecycle events, approvals, and authenticated local transports.
- Apple LaunchAgent guidance: per-user agents are loaded at login and managed by `launchd`; managed processes must not daemonize themselves.
- Apple Keychain Services: secrets belong in encrypted Keychain items with the most restrictive background-compatible accessibility.
- GitHub public-repository guidance: README, license, contribution expectations, security policy, and repository security features.
- Existing Memex bridge evidence: `memex-codex/mcp/realtime-server.mjs`, `memex-codex/mcp/codex-app-server-client.mjs`, and the handoff migrations in `memex-v2`.

## Planning Contract

### Key Technical Decisions

- **KTD1 — Swift host, portable protocol:** Implement the macOS host in Swift 6 for native Keychain, process, socket, signing, and LaunchAgent integration. Keep JSON schemas and conformance fixtures language-neutral.
- **KTD2 — Per-user LaunchAgent:** Run one helper per logged-in user. Do not install a root LaunchDaemon or daemonize inside the process. Use `launchd` for lifecycle and bounded restart behavior.
- **KTD3 — No remote listener:** Provider sessions are outbound WSS only. Local configuration uses a launchd-managed Unix-domain control socket restricted to the user's session and verified with same-user peer credentials. Same-user identity permits status queries only; registration, endpoint changes, capability/project expansion, revocation, and attention decisions require a nonce-bound macOS LocalAuthentication prompt.
- **KTD4 — Split authentication from authorization:** A provider-issued grant authenticates the helper to that service. The helper separately records locally approved capabilities and an all-projects or explicit project-reference grant. Possession of a grant never implies unrestricted local access.
- **KTD5 — Exact project references:** Protocol v1 uses the canonical `cwd` returned by the active catalog adapter as `projectRef`. This discloses a local path only to providers granted `projects:read`; the helper validates equality against a fresh result and performs no lookup or mapping.
- **KTD6 — Supported v1 catalog:** Build the initial catalog from distinct, canonical, existing `cwd` values returned by paginated App Server `thread/list` plus roots explicitly enrolled through user-presence-authenticated local commands. Identify each source and catalog completeness. Replace or supplement these sources only when Codex publishes a richer supported method.
- **KTD7 — Use Codex's managed daemon:** Bootstrap and start the supported Codex App Server daemon and connect through its control socket or `codex app-server proxy`; do not install a second App Server supervisor. The Handoffs daemon reconnects after its own crash, performs one initialize handshake per connection, and reconciles recorded threads and turns. Pin supported Codex versions and stop safely if the managed-daemon contract changes.
- **KTD8 — Durable delivery ledger:** Use the system SQLite3 library behind one `DeliveryLedgerActor`; embed ordered SQL migrations and use WAL, foreign keys, a busy timeout, and `synchronous=FULL` for delivery-boundary commits. Uniqueness constraints cover provider request IDs, delivery IDs, claims, cursors, Codex thread mappings, lifecycle transitions, and provider confirmations. Do not persist prompt bodies. Model the non-atomic App Server/SQLite boundary as `outcome_unknown` rather than claiming exactly-once task creation.
- **KTD9 — Wake and synchronize:** Treat WSS events as hints. On connect, reconnect, cursor gap, and wake event, request bounded pages from the provider's durable queue; claim with a lease and use replay-safe acknowledgements.
- **KTD10 — Bounded state machines:** Give each provider a connection state machine and bounded worker queue. Use capped exponential backoff with jitter, per-provider rate budgets, lease expiry, and shutdown draining.
- **KTD11 — Preserve host policy with a typed attention queue:** Omit App Server sandbox and approval overrides by default. Reject provider attempts to set them. Handle command, file, permission, tool-input, and MCP elicitation requests as typed local attention items. Store only correlation IDs, kind, timestamps, and a redacted summary; keep full payloads in memory, expire them on timeout or process loss, and accept supported responses only after local user-presence authentication.
- **KTD12 — Signed, inspectable distribution:** Produce reproducible SwiftPM builds and universal signed artifacts. Use Developer ID signing and notarization for releases, publish checksums and provenance, and retain a source-build path.

### High-Level Technical Design

```mermaid
flowchart TB
    subgraph Remote["Remote providers"]
      M["Memex"]
      O["Other services"]
    end

    subgraph Mac["User's macOS session"]
      LC["Provider local client"]
      CLI["handoffs CLI"]
      D["handoffsd"]
      PC["ProviderConnections"]
      CO["DeliveryCoordinator"]
      PJ["ProjectCatalog"]
      CA["CodexAdapter"]
      DB[("SQLite ledger")]
      KC[("Keychain")]
      AS["Codex managed app-server daemon"]
    end

    M -->|"WSS"| PC
    O -->|"WSS"| PC
    LC -->|"local socket"| D
    CLI -->|"local socket"| D
    D --> PC
    PC --> CO
    CO --> DB
    PC --> KC
    CO --> PJ
    CO --> CA
    PJ --> AS
    CA --> AS
```

The daemon process composes independent targets. Provider conformance requires a durable replay source; the generic protocol does not promise reliable automation for providers that discard a handoff after one WebSocket send.

- `HandoffsProtocol`: envelopes, capabilities, errors, versions, and lifecycle types.
- `HandoffsSecurity`: Keychain storage, local peer checks, endpoint validation, and redaction.
- `ProviderConnections`: session negotiation, queue synchronization, leases, reconnects, and per-provider isolation.
- `DeliveryLedger`: SQLite schema, atomic claims, mappings, transitions, cursors, and retention.
- `ProjectCatalog`: exact project enumeration and validation through host adapters.
- `CodexAdapter`: App Server process lifecycle, JSON-RPC, thread/turn creation, event translation, and diagnostics.
- `HandoffsDaemon`: orchestration, bounded concurrency, shutdown, and health.
- `HandoffsCLI`: install, provider registration/revocation, project/status display, diagnostics, and uninstall.

### Protocol State Model

```mermaid
stateDiagram-v2
    [*] --> announced
    announced --> claimed
    claimed --> task_created
    claimed --> outcome_unknown
    task_created --> running
    running --> needs_attention
    needs_attention --> running
    running --> completed
    running --> failed
    running --> interrupted
    claimed --> rejected
    task_created --> failed
    completed --> provider_confirmed
    failed --> provider_confirmed
    interrupted --> provider_confirmed
    rejected --> provider_confirmed
    outcome_unknown --> provider_confirmed
```

Transitions are monotonic except that `needs_attention` can return to `running`. A delivery cannot return to `claimed` after `task_created`; recovery resumes the recorded thread. `outcome_unknown` is fail-closed and requires an explicit reconciliation decision.

### Security Boundaries

- Remote providers are untrusted input sources even after authentication.
- A locally registered provider receives only explicitly approved capabilities and project grants.
- `projectRef` is sensitive local metadata and is disclosed only with `projects:read`.
- Prompt text can be adversarial. Size and encoding are validated, but its meaning is delegated to Codex under existing sandbox and approval policy.
- Keychain contains only provider grants and keys. SQLite contains no provider grants, Codex credentials, prompt bodies, full approval payloads, command text, or file-change content.
- Ordinary logs use provider and delivery hashes, error codes, and redacted root labels. Opt-in support bundles require a preview before export.
- The helper pins no long-lived provider certificate by default; it requires WSS and platform trust validation so providers can rotate certificates safely.
- Registration rejects non-WSS endpoints unless an explicit development mode is active, and development mode cannot be enabled remotely.

### Local Interaction Contracts

#### Provider consent

`providers import` validates the bundle before showing consent. The consent view displays provider name and signing identity, HTTPS/WSS origins, requested capabilities with plain-language effects, the all-projects or selected-project grant, expiry, and whether any endpoint is private or development-only. The user can approve all requested access, approve a strict subset, deny, or cancel. Every reduction is returned to the provider as the granted set; any later expansion creates a new pending request. Invalid, replayed, expired, origin-mismatched, and unverifiable bundles fail before consent. Pending requests expire automatically. Approval succeeds only after LocalAuthentication and reports provider ID, granted access, connection state, and a revocation command to both the CLI and local client.

#### Local attention

A macOS notification identifies the provider, project label, Codex thread, attention kind, and age without showing command text or file content. It hands off to `handoffs attention list` and `handoffs attention show <id>`. The list is oldest-first and distinguishes pending, expired, already resolved, unavailable after daemon loss, and failed response states; an empty queue says no action is required. `attention show` retrieves the in-memory full request only while valid, explains the requested effect, and offers only responses supported by that App Server request kind. Responding requires LocalAuthentication and a confirmation that names the task and effect. Multiple pending items remain independent, and providers receive lifecycle state only.

#### Ambiguous delivery reconciliation

`handoffs deliveries reconcile <delivery-id>` shows the provider, project, request time, last durable boundary, and candidate Codex threads discovered through supported App Server reads. The user may link a candidate only after the helper verifies its `cwd`, creation window, and absence of a conflicting delivery mapping; the helper then resumes the recorded lifecycle. The user may instead abandon the delivery, which reports a terminal failure and never starts a replacement turn, or defer it unchanged. No retry action exists for an `outcome_unknown` delivery. Resolved, unavailable, invalid-candidate, canceled-prompt, and failed-response states remain auditable.

#### Install, upgrade, and uninstall

Interactive install lists verified Codex executable candidates and asks the user only when zero or multiple valid identities exist. It verifies the managed App Server contract, installs the Handoffs LaunchAgent, starts it, runs a health check, and reports the first failing layer with a recovery command. Partial failure rolls back newly installed Handoffs files while preserving pre-existing Codex configuration. Non-interactive install requires an explicit verified Codex path and returns stable machine-readable errors.

Upgrade quiesces new intake, preserves the ledger and Keychain items, applies files atomically, restarts, verifies health, and rolls back on failure. Uninstall refuses while deliveries are active unless the user explicitly confirms detachment; it always revokes local providers and deletes Keychain grants, leaves Codex tasks untouched, and retains the redacted ledger by default for reconciliation. `--purge-state` requires destructive confirmation and LocalAuthentication. Every path ends with a component-by-component summary and remediation for anything left behind.

#### Status and diagnostics

`handoffs status` prints overall readiness and the next action first, then daemon, managed Codex, ledger, and per-provider summaries, followed by pending attention and `outcome_unknown` deliveries. Stable states include healthy, empty, starting, connecting, degraded, incompatible, revoked, needs-attention, and outcome-unknown. TTY output is concise and redacted; `--json` exposes stable fields and error codes without prompts, grants, full paths, commands, file content, or Codex output. Diagnostics link each blocking state to one recovery command and preview every support-bundle field before export.

### Sequencing

U0 is a blocking host-contract gate. Only after it passes does U1 freeze protocol and threat boundaries. U2 establishes the build, state machines, and ledger. U3 adds local trust and secret storage. U4 and U5 can then implement provider and Codex sides independently. U6 joins them with the exact project catalog. U7 makes delivery durable end to end. U8 packages the working system. U9 proves provider portability and prepares the public release.

### Risks and External Dependencies

- **Codex contract churn:** Managed-daemon, attention, and project-catalog behavior can change. U0 pins a supported matrix, and compatibility checks fail closed before provider work is claimed.
- **Incomplete project source:** Thread history is not the Desktop saved-project catalog. Explicit user enrollment covers first handoffs; public claims remain limited to known and enrolled task roots.
- **Ambiguous external commit:** App Server creation and SQLite cannot share a transaction. `outcome_unknown` prevents a blind duplicate and requires local reconciliation.
- **Local attacker:** Same-user IPC alone is insufficient for sensitive decisions. Signed bundles, one-time nonces, exact-origin display, and LocalAuthentication bind user presence.
- **Release credentials:** Signed distribution depends on a WorldBrain Apple Developer account, Developer ID certificate, notary credentials, and protected macOS runners. U8 cannot declare release verification complete until an owner provisions and tests these outside untrusted pull-request workflows.
- **Provider reliability:** Automatic replay requires providers to retain outstanding work until confirmation. U1 makes this an explicit conformance admission requirement rather than silently weakening guarantees.

## Implementation Units

| Unit | Title | Key files | Depends on |
|---|---|---|---|
| U0 | Prove the Codex host contract | `Spikes/CodexHostContract/`, `docs/compatibility.md` | — |
| U1 | Freeze protocol v1 and threat model | `protocol/v1/`, `docs/protocol.md` | U0 |
| U2 | Establish Swift core and ledger | `Package.swift`, `Sources/DeliveryLedger/` | U0, U1 |
| U3 | Implement local provider authorization | `Sources/HandoffsSecurity/`, provider CLI | U0, U2 |
| U4 | Implement provider sessions | `Sources/ProviderConnections/` | U1-U3 |
| U5 | Implement Codex adapter | `Sources/CodexAdapter/` | U0, U2 |
| U6 | Add exact project discovery | `Sources/ProjectCatalog/` | U0, U3, U5 |
| U7 | Orchestrate replay-safe delivery | `Sources/HandoffsDaemon/` | U3-U6 |
| U8 | Package and operate macOS helper | `packaging/macos/` | U7 |
| U9 | Publish provider conformance | `Conformance/`, `docs/provider-guide.md` | U1, U4, U7, U8 |

### U0. Prove the supported Codex host contract

**Goal:** Falsify load-bearing Codex assumptions before protocol or host implementation investment.

**Requirements:** R2, R6-R11, R15.

**Files:** `Spikes/CodexHostContract/`, `docs/compatibility.md`, `docs/decisions/codex-host-contract.md`.

**Dependencies:** None.

**Approach:** Time-box a disposable client against a pinned production Codex CLI. Use `codex app-server daemon bootstrap/start/version` and the managed control socket or `codex app-server proxy`. Prove initialization, paginated task-root discovery, exact `cwd` thread creation, task visibility in Codex Desktop, durable thread IDs, turn creation, lifecycle/status reconciliation after client restart, every supported attention request, local responses, interruption reporting, and Codex authentication reuse. Measure the gap between thread-derived roots and Desktop saved projects and validate explicit root enrollment as the supported first-handoff path. Record exact supported versions and go/no-go evidence; do not carry spike code into production modules.

**Test Scenarios:** Create a task in a known root and an explicitly enrolled root; restart the client during a turn and attention request; disconnect provider connectivity; upgrade/downgrade within the candidate Codex matrix; exercise command, file, permission, tool-input, and MCP elicitation requests; confirm unsupported versions fail closed.

**Verification:** A decision record proves the supported contract and identifies no undocumented dependency. If task visibility, stable IDs, managed-daemon reconnect, safe attention handling, or explicit-root task creation fails, stop the implementation and revise the Product Contract before U1 begins.

### U1. Freeze protocol v1 and threat model

**Goal:** Make provider and host behavior independently implementable before daemon code depends on it.

**Requirements:** R1, R3-R7, R9-R13, R15.

**Files:** `protocol/v1/*.schema.json`, `protocol/v1/examples/`, `docs/protocol.md`, `docs/threat-model.md`, `docs/compatibility.md`.

**Dependencies:** U0.

**Approach:** Define version negotiation, provider-origin-bound signed registration bundles, capabilities, project grants, project-list requests/responses, wake/sync/claim/lease messages, handoff payloads, lifecycle updates, typed attention states, confirmations, errors, cursors, limits, and redaction rules. Specify provider request ID and delivery ID uniqueness. Require bearer grants in the WSS `Authorization` handshake header, prohibit query/URL placement and cross-origin redirects, and bind grants to the approved provider and endpoint. Document the durable-replay provider admission requirement, trust boundaries, abuse cases, safe defaults, rotation/revocation, and evolution rules. Mark full local paths as sensitive protocol fields.

**Test Scenarios:** Validate every example against its schema; reject unknown required-version messages, oversized prompts, missing idempotency keys, unauthorized capabilities, invalid transitions, and remote policy overrides; verify older v1 optional fields remain compatible.

**Verification:** Schema fixture suite, state-transition validation, and one minimal fixture harness complete negotiation, discovery, claim, task-created, terminal, and confirmation exchanges.

### U2. Establish Swift package, core state machines, and ledger

**Goal:** Create the implementation foundation and make delivery state crash-safe before external I/O is added.

**Requirements:** R1, R9, R10, R12, R13.

**Files:** `Package.swift`, `Makefile`, `.github/workflows/ci.yml`, `Sources/HandoffsProtocol/`, `Sources/HandoffsCore/`, `Sources/DeliveryLedger/`, `Tests/HandoffsProtocolTests/`, `Tests/DeliveryLedgerTests/`.

**Dependencies:** U0, U1.

**Approach:** Create macOS 13+ Swift targets with strict concurrency. Generate or hand-maintain Codable protocol types with fixture parity. Build provider connection and delivery state machines. Add SQLite migrations, transactions, unique `(provider_id, provider_request_id)` constraints, leases, task mappings, transition history, outcome-unknown reconciliation, confirmation tracking, retention, and crash-injection seams. Establish the Makefile and pull-request CI gates here; later units extend them as they add targets.

**Test Scenarios:** Concurrent duplicate claims produce one delivery; a crash before issuing `thread/start` permits retry; a crash after issuing it without committing a mapping enters `outcome_unknown`; a crash after mapping reuses the same thread; illegal state regressions fail; provider data cannot cross namespace boundaries; migrations work from every released schema version.

**Verification:** `swift test` passes under Thread Sanitizer in CI and ledger recovery tests prove AE3 without an App Server dependency.

### U3. Implement local provider authorization and secret storage

**Goal:** Let provider clients register safely without making Handoffs an OAuth broker.

**Requirements:** R3-R5, R12-R14.

**Files:** `Sources/HandoffsSecurity/`, `Sources/HandoffsDaemon/LocalControlServer.swift`, `Sources/HandoffsCLI/Commands/Provider/`, `Sources/HandoffsCLI/Presentation/ConsentView.swift`, `Tests/HandoffsSecurityTests/`.

**Dependencies:** U0, U2.

**Approach:** Add `.handoffs-provider` bundle import, a same-user Unix control socket for native clients, peer credential checks, pending registration records, short-lived one-time nonces, provider-origin-bound signature validation, and independent `providers approve`/`reject` commands. Sensitive decisions display the exact endpoint, capabilities, and all-projects or explicit allowlist grant and require macOS LocalAuthentication. Add Keychain-backed opaque grants, rotation, revocation, and secret-safe CLI/file input with secure temporary-bundle deletion. Keep non-secret provider metadata and authorization decisions in SQLite. Never accept registration or approval over the provider WSS channel.

**Test Scenarios:** Cover approve-all, strict-subset, deny, cancel, expiry, validation failure, and success output. Reject cross-user peers, same-user self-approval, replayed nonces, invalid manifests, unapproved capabilities/projects, plaintext production endpoints, endpoint mutation without re-consent, and revoked providers; verify grants never enter SQLite, CLI arguments, process listings, or diagnostics and sensitive actions fail without successful LocalAuthentication.

**Verification:** Keychain integration tests and local IPC adversarial tests pass on a clean macOS account; manual inspection confirms the provider performs its own authentication.

### U4. Implement outbound provider sessions and durable synchronization

**Goal:** Maintain multiple reliable provider connections without trusting WebSocket delivery as the queue.

**Requirements:** R3, R4, R8-R10, R12, R13, R15.

**Files:** `Sources/ProviderConnections/`, `Sources/HandoffsDaemon/ProviderSupervisor.swift`, `Tests/ProviderConnectionsTests/`, `Tests/Fixtures/FakeProvider/`.

**Dependencies:** U1, U2, U3.

**Approach:** Implement WSS negotiation with the grant only in the redacted `Authorization` handshake header, exact-origin validation, no cross-origin redirects, keepalive, cursor synchronization, bounded pagination, atomic claim/lease, jittered reconnect, backpressure, rate limits, rotation/revocation, and graceful shutdown. Treat wake events as synchronization triggers. Persist cursor progress only with the corresponding ledger transaction. Isolate all state and budgets per provider and enforce bounded global and per-provider concurrency without adding workspace scheduling policy.

**Test Scenarios:** Recover from lost, duplicated, reordered, and malformed frames; reject query-string grants, redirects, origin changes, and revoked grants; inspect handshake diagnostics for credential leakage; reconnect during claim and acknowledgement; paginate more than 100 items; handle expired grants; enforce worker limits; prove one noisy provider cannot starve another.

**Verification:** Deterministic fake-provider tests and a 24-hour reconnect soak complete with no lost or duplicated delivery records and bounded resource growth.

### U5. Implement the Codex App Server adapter

**Goal:** Create and observe Codex tasks through supported interfaces while retaining user approval control.

**Requirements:** R8, R10, R11, R13, R15.

**Files:** `Sources/CodexAdapter/`, `Sources/HandoffsCLI/Commands/Doctor.swift`, `Sources/HandoffsCLI/Commands/Attention/`, `Tests/CodexAdapterTests/`, `Tests/Fixtures/FakeAppServer/`.

**Dependencies:** U0, U2.

**Approach:** Canonicalize the Codex executable without symlinks, verify ownership and parent-directory permissions, record its version and designated code-signing requirement, and require re-consent if identity or path changes. Bootstrap and connect to Codex's managed App Server daemon through its user-private control socket or official proxy, initialize each connection, correlate JSON-RPC requests, paginate thread reads, create threads with exact `cwd`, start turns, and reconcile lifecycle after reconnect. Translate command, file, permission, tool-input, MCP elicitation, interruption, and failure events into the typed attention/lifecycle model. Add bounded timeouts but no duplicate process supervisor. Keep full attention payloads in memory, persist only redacted metadata with a short TTL, and fail closed on helper loss; never answer them from provider input or pass provider-supplied policy overrides.

**Test Scenarios:** Handle concurrent responses, all supported server-request kinds, Handoffs reconnects, managed App Server restarts, initialize failures, task-creation timeouts, long-running turns, attention timeouts, interruptions, and CLI version incompatibility. Reject symlink swaps, writable-parent substitution, unsigned identity changes, and unsupported Codex builds. Confirm a created task persists and appears in Codex, a Handoffs restart reconnects without terminating the managed turn, and no full attention payload reaches SQLite, WAL, logs, support bundles, or uninstall remnants.

**Verification:** Fake-server contract tests pass, followed by a pinned real-Codex smoke matrix on supported macOS and Codex versions.

### U6. Add exact Codex project discovery

**Goal:** Let providers select a supported project reference without moving routing judgment into the helper.

**Requirements:** R6, R7, R13, R15.

**Files:** `Sources/ProjectCatalog/`, `Sources/CodexAdapter/CodexThreadRootCatalog.swift`, `Tests/ProjectCatalogTests/`, `docs/compatibility.md`.

**Dependencies:** U0, U3, U5.

**Approach:** Define a narrow `ProjectCatalogSource` contract used immediately by App Server thread roots, explicit enrolled roots, and deterministic fake sources. Page through both active and archived `thread/list` results without a source-kind filter, combine them with user-presence-authorized enrolled roots, canonicalize and deduplicate existing `cwd` roots before returning them, and identify each catalog source and completeness. Filter results through the provider's all-projects or explicit allowlist grant. On handoff, refresh the filtered catalog and compare the provider-supplied reference byte-for-byte against the returned values without canonicalizing or transforming that supplied value. Do not search the filesystem, parse Codex databases, infer aliases, or fall back to another root.

**Test Scenarios:** Cover symlinks, deleted roots, case behavior, active and archived pagination, source kinds, duplicate task roots, no-task saved projects, all-projects and explicit allowlists, authorization expansion, revoked permissions, stale references, and path-disclosure redaction. AE2, AE6, and AE7 must pass.

**Verification:** Catalog contract tests demonstrate exact pass-through. A compatibility test confirms the method uses only documented App Server requests and clearly reports v1 incompleteness.

### U7. Orchestrate replay-safe task creation and lifecycle reporting

**Goal:** Join provider, catalog, ledger, and Codex components into a recoverable delivery pipeline.

**Requirements:** R7-R13.

**Files:** `Sources/HandoffsDaemon/DeliveryCoordinator.swift`, `Sources/HandoffsDaemon/RecoveryCoordinator.swift`, `Tests/HandoffsDaemonTests/`.

**Dependencies:** U3, U4, U5, U6.

**Approach:** Implement the ordered sequence: claim; validate capability and project grant; reserve delivery; request thread creation; commit the thread mapping; enqueue a replayable task-created update; start one turn without waiting for provider availability; monitor; enqueue monotonic states; confirm terminal delivery. On recovery, choose behavior from the persisted boundary and reconcile through the managed App Server rather than in-memory state. If thread creation may have happened without a committed mapping, enter `outcome_unknown` and do not retry automatically. Local user interruption is reported; provider-triggered cancellation is deferred.

**Test Scenarios:** Inject a crash between every side effect and ledger commit; replay provider messages; lose provider acknowledgements while local execution continues; reconnect to the managed App Server; pause on attention; report local interruption; process providers and projects within bounded global and per-provider concurrency. AE1-AE5 must pass.

**Verification:** End-to-end fault-injection suite demonstrates at most one started turn per provider request, fail-closed ambiguous creation, and a complete monotonic audit trail.

### U8. Package, operate, and uninstall the macOS helper

**Goal:** Make the helper safe to install, diagnose, upgrade, and remove on a normal Mac.

**Requirements:** R2, R13-R15.

**Files:** `Sources/HandoffsCLI/Commands/Install.swift`, `Sources/HandoffsCLI/Commands/Status.swift`, `Sources/HandoffsCLI/Commands/Uninstall.swift`, `Sources/HandoffsCLI/Commands/Attention/`, `Sources/HandoffsCLI/Commands/Deliveries/Reconcile.swift`, `Sources/HandoffsCLI/Presentation/`, `packaging/macos/`, `.github/workflows/release.yml`, `docs/operations.md`.

**Dependencies:** U7.

**Approach:** Build universal binaries, install the Handoffs user LaunchAgent, bootstrap the Codex-managed daemon without taking ownership of its installation, use launchd-managed lifecycle and private socket configuration, resolve and revalidate the Codex executable identity, and implement the Local Interaction Contracts. Add typed attention and outcome-unknown reconciliation commands with LocalAuthentication and notification handoff, actionable TTY/JSON status, structured redacted logs and support-bundle preview, atomic upgrade and rollback, and explicit uninstall retention choices. Add signing, notarization, checksums, SBOM, and provenance to release automation.

**Test Scenarios:** Fresh interactive and non-interactive install; zero, one, and multiple Codex candidates; login restart; killed daemon; restricted LaunchAgent environment; every attention queue state; valid/invalid/deferred/abandoned reconciliation; TTY and JSON status matrices; upgrade with active deliveries; rollback; provider revocation; partial install failure; uninstall refusal with active work; confirmed detachment; and retained or purged ledger choices.

**Verification:** Clean macOS 13 and current macOS VMs pass install/upgrade/uninstall scripts; `plutil`, `launchctl`, `codesign`, notarization, checksum, and SBOM checks pass.

### U9. Publish provider conformance kit and Memex reference integration

**Goal:** Prove the protocol is usable by services other than its first provider and prepare the public launch.

**Requirements:** R1, R4-R6, R8-R10, R12, R15.

**Files:** `Conformance/`, `Examples/provider/`, `README.md`, `SECURITY.md`, `CONTRIBUTING.md`, `docs/provider-guide.md`, `docs/memex-integration.md`, `docs/compatibility.md`, `CHANGELOG.md`.

**Dependencies:** U1, U4, U7, U8.

**Approach:** Publish a provider simulator, golden fixtures, conformance runner, durable-replay admission guidance, provider-owned OAuth example boundaries, and a Memex mapping document. Keep the synthetic provider for deterministic tests, then require a separately authored second provider implementation built only from published artifacts and record its integration friction. Document semantic versioning, deprecation windows, support policy, and release readiness. Review the README, security policy, and contribution guide against shipped behavior and the final private-reporting workflow.

**Test Scenarios:** A provider implemented only from public docs completes pairing, discovery, delivery, replay recovery, approval notification, revocation, and version-negotiation flows; deliberately non-conformant providers receive stable errors.

**Verification:** Two independent provider implementations pass the same conformance suite; README, security, contribution, provider, and compatibility documentation links and claims match the release; and no public artifact contains WorldBrain credentials or private Memex implementation details.

## Verification Contract

Implementation should standardize these repository-level gates behind `make` targets while keeping the underlying commands visible:

- `swift build --build-tests` for compile and strict-concurrency validation.
- `swift test --parallel` for unit, contract, state-machine, and fault-injection tests.
- `swift test --sanitize=thread` for concurrency-sensitive targets on the supported CI runner.
- `swift format lint --recursive Sources Tests Package.swift` for source formatting.
- `plutil -lint packaging/macos/*.plist` for LaunchAgent manifests.
- `make protocol-validate` for JSON Schema examples and compatibility fixtures.
- `make conformance` for the fake provider and public provider runner.
- `make integration-codex` for the pinned real-App-Server smoke matrix on macOS.
- `make package-verify` for universal architecture, codesign, notarization ticket, checksums, SBOM, and provenance.

CI must run deterministic gates on pull requests. Real Codex, launchd lifecycle, signing, notarization, and long soak checks run on protected macOS workflows with secrets unavailable to untrusted pull requests.

Release is blocked by any duplicate-turn fault-injection failure, secret/path leakage finding, unsupported App Server dependency, automatic approval behavior, protocol fixture incompatibility, failed clean-machine install, or missing private vulnerability-reporting path.

## Definition of Done

- All R1-R15 requirements trace to a completed unit and passing acceptance evidence.
- Protocol v1 schemas, examples, lifecycle semantics, capability model, limits, compatibility policy, and threat model are public.
- A signed macOS 13+ LaunchAgent maintains multiple provider sessions and restarts at login without root runtime privileges.
- Provider grants are stored only in Keychain; provider registration and any expansion of endpoint, capabilities, or project grants require independent user-presence authorization.
- Project discovery returns exact supported Codex task roots; handoffs accept only a fresh exact reference and perform no inference.
- Durable synchronization and ledger recovery create no duplicate started turns; the ambiguous task-creation boundary fails closed as `outcome_unknown` and is never retried blindly.
- Codex command, file, permission, tool-input, and MCP elicitation requests plus interruptions, failures, and terminal results are surfaced accurately; attention decisions are accepted only through a user-presence-authenticated local surface and never from providers.
- Install, status, diagnostics, revocation, upgrade, and uninstall flows pass on clean supported macOS versions.
- Memex and a separately authored provider implementation built only from public artifacts pass the public conformance suite; the in-repo synthetic provider does not count as independent evidence.
- README, security policy, contribution guide, provider guide, operations guide, compatibility matrix, and changelog match shipped behavior.
- Release artifacts are signed, notarized, checksummed, accompanied by an SBOM and provenance, and reproducible from the tagged source within documented constraints.
- No abandoned spike, fallback implementation, secret, prompt fixture, private path, or dead compatibility branch remains in the release diff.

## Appendix

### Known limitation: saved projects without tasks

Codex App Server currently documents `thread/list` with `cwd` but not a dedicated saved-project-list method. Protocol v1 therefore reports catalog sources as `codex.thread-roots` and `handoffs.enrolled-root` with completeness `known-and-enrolled-task-roots`; it does not claim full saved-project parity. A future dedicated adapter can expand the list without changing provider project-selection ownership or permitting name matching.

### Research Notes

- Apple recommends `launchd` for per-user background processes and requires managed processes not to fork into their own daemon lifecycle.
- Apple Keychain provides encrypted small-secret storage and accessibility controls appropriate for background operation.
- Codex App Server requires an initialize handshake and supports thread creation, turn creation, persisted thread listing, runtime status, event streaming, approvals, stdio, authenticated WebSocket, and Unix-socket transports. Handoffs uses Codex's managed daemon and control socket/proxy rather than operating an additional network listener or App Server supervisor.
- The existing Memex bridge correctly uses WebSocket notifications as wake signals followed by durable catch-up, but its project matching, in-memory deduplication, unbounded concurrency, and plugin-owned lifetime must not carry into Handoffs.
