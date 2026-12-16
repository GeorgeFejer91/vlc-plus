# vlc-plus agent control plane

**Standing forward compatibility rule.** Ledger authors the settings once.
The same exported JSON and assets must work in **both Experiment Runner and
VLC+**. For every change affecting a setting, default, asset or its meaning,
apply the [two-runner gate](VERIFICATION.md#two-runner-gate), even if the
schema version stays the same.

Read this file first. It is a router, not the complete project manual.

## Purpose

`for-ai/` separates AI orchestration from product output. Store durable project
context, skill routing, decisions, verification rules, and agent workflows
here. Keep product source, shipped assets, end-user documentation, and final
deliverables outside this directory.

## Authority order

1. System, developer, and current user instructions.
2. Applicable law, safety, privacy, and external contracts.
3. This repository's verified source, tests, schemas, and configuration.
4. Current canonical documents in `for-ai/`.
5. Historical decisions and external references.

If authorities disagree, stop and surface the conflict. Do not silently choose
the easiest interpretation.

## Read by task

| Need | Read |
| --- | --- |
| Scope, goals, boundaries, architecture, current state | [`PROJECT.md`](./PROJECT.md) |
| Which installed skills apply and in what order | [`SKILLS.md`](./SKILLS.md) |
| Routine Git, file, packaging, and launch work | [SAIA task routing](SKILLS.md#saia-task-routing) |
| Acceptance criteria, commands, gates, evidence limits | [`VERIFICATION.md`](./VERIFICATION.md) |
| Session loop, updates, Git publication, handoff | [`WORKFLOW.md`](./WORKFLOW.md) |
| Planner/Runner JSON, schema ownership and compatibility work | [`PLANNER-INTEGRATION.md`](./PLANNER-INTEGRATION.md) |
| Native build, patch or installer work | [`../docs/stock-vlc-integration.md`](../docs/stock-vlc-integration.md), [`../vlc-qt/README.md`](../vlc-qt/README.md) |
| Embedded Recorder, browser controller or joint source build | [`../recorder/README.md`](../recorder/README.md), `PROJECT.md`, `VERIFICATION.md`; Rust/Tauri and Pretext skill routes apply |
| Why a durable choice was made or superseded | [`DECISIONS.md`](./DECISIONS.md) |

Do not read every file by default. Read this router, then only what the current
task touches.

## Session loop

Resume the durable project goal and active checklist first. Use the shared
baseline in `SKILLS.md`; GSD owns active phase state when present. Before ending,
leave evidence, blockers, and a concrete next action in that same state owner.

1. Resolve the repository root and inspect Git status before changing anything.
2. State the requested observable outcome and select the task-owned documents,
   skills, and verification gates.
3. Inspect the existing owner before adding code, files, dependencies, or
   abstractions.
4. Make the smallest complete change and preserve unrelated work.
5. Run focused checks, then proportionate integration and publication gates.
6. Update the narrowest canonical control-plane file when a durable fact
   changed.
7. Report evidence, limitations, commit/remote state, and any blocker.

## New-project state

Created: 2026-11-04
Repository: https://github.com/GeorgeFejer91/vlc-plus
Visibility at initialization: private

The product is the native VLC Qt player and Rust bridge; see `PROJECT.md`.
