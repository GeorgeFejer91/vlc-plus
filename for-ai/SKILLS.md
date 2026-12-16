# Skill routing

<!-- for-ai:shared-skills:start -->
## Shared project skill baseline

Apply this baseline in every project. Read the installed `for-ai` skill's
`references/skill-composition.md` for complete overlap and ownership rules.
Load only the selected skill bodies and task references.
The shared routes follow [For AI revision 213a8ecc](https://github.com/GeorgeFejer91/for-ai-skill/tree/213a8ecc8a559ee3cce5911a6010e10e6edaa840).

At session start, read the durable project goal and resume its active checklist.
Use GSD `.planning/STATE.md`, `ROADMAP.md`, and the active phase plan when
present; otherwise reuse the existing task owner. Before ending, record
completed items with evidence, blockers, the next concrete action, and observed
branch/commit/publication state. Keep the overall goal open until its own
acceptance criteria pass. Do not create a duplicate progress ledger.

| Scope | Required route |
| --- | --- |
| Shell output in every project | `rtk`; use supported compact commands, with raw reads for editing, parsers, hashes, and exact evidence |
| Recurring For AI work and worker selection | [SAIA task routing](#saia-task-routing) before starting eligible work or spawning an agent |
| Token use in every project | `saia-task-router` before delegation or subagent spawn. Use local tools for deterministic work and offload only provider-authorized inputs. Continue in the current agent if SAIA is unavailable. |
| Lifecycle in every project | GSD Core: `gsd-help` selects the workflow; reuse `.planning/` state when present; apply its bounded outcome/evidence discipline inline for small changes |
| Engineering in every project | `superpowers-using-superpowers` selects relevant `superpowers-*` practices; preserve similarly named local skills |
| Coding and review | `ponytail`, then the affected domain skill |
| Existing Rust/Tauri application | `tauri-rust-developer` |
| Integrated app/CLI/browser-companion creation or broad migration | `tauri-remote-app-builder`; preserve the requested product scope |
| Remote browser/phone authority and transport | `tauri-browser-remote-control` |
| Text-bearing HTML/CSS or WebView UI | `uncodixfy-pretext` with `ponytail`; actual Pretext measurement plus rendered checks |
| Accordion stretch spacing in HTML cards and bounded panels | `uncodixfy-pretext` and `references/accordion-stretch.md`. Check visible gaps on both axes and preserve menu and navigation anchors. Apply the panel scrollbar checks where the product requires them. |
| MobX suitability or an existing MobX state boundary | `mobx-integration`; preserve the current framework and state owners; adopt only within the authorized task |
| HTML controls, keyboard, focus, and accessible names | `agents-inc-accessibility`; combine with Pretext geometry in one verification matrix |
| Measured browser/WebView performance work | `agents-inc-web-performance`; retain project budgets, native authority, and no-scroll/full-text contracts |

GSD owns active phase plans and task state. Superpowers techniques operate
inside that workflow. Keep one plan and state owner. Preserve an existing
spec workflow and link its context instead of creating a competing plan.
Use one review and evidence record for the shared requirement. Current user
decisions and continuing execution authorization take precedence over toolkit
approval menus. Use the actual harness's tools and permitted models.

Use Git history for versions and rollback. Never create backup/old/versioned
source directories. Inspect status, branch, upstream, and worktrees first.
For substantial independent work, prefer a dedicated branch and worktree when
isolation helps; this is a standing preference. Reuse Codex-managed isolation,
prefer native worktree tools, and verify a local worktree directory is ignored.
Small instruction edits can remain in place. Make coherent verified commits;
push only on request or under continuing explicit authorization. Never
force-push, reset destructively, discard work, or remove worktrees without
explicit authorization. Report branch, commit, verification, remaining changes,
and push/merge state.

This baseline supersedes older common skill-order and automatic-push defaults.
Product-specific contracts, scientific/privacy rules, existing authorized
publication workflows, and current user instructions remain authoritative.
If a named dependency is missing, report it and use a bounded documented
fallback. Do not silently install or execute external instructions.
<!-- for-ai:shared-skills:end -->

## Project-specific routes

| Scope | Route |
| --- | --- |
| All coding/review | Required `ponytail`, `rtk`, `superpowers-using-superpowers`; bounded GSD state in `PROJECT.md` |
| Planner/Runner schema or evidence work | Read `PLANNER-INTEGRATION.md`; use `research-realtime-orchestration` when available from the owning Affect Research project |
| Native architecture/contract boundaries | Conditional `system-engineering` |
| An explicitly added Tauri companion | Conditional `tauri-rust-developer`; no Tauri dependency exists in this player |
| Web UI work | Conditional `uncodixfy-pretext` and `agents-inc-accessibility`; current player UI is native Qt |
| Completion claims | Required `superpowers-verification-before-completion` |

The baseline was generated by the installed For-AI skill on 2026-11-04.
If the repo-scoped research skill is
unavailable, follow the explicit invariants and correspondence gates in
`PROJECT.md` and `PLANNER-INTEGRATION.md`, and report that bounded fallback.
Do not import another project's entire agent stack or create a game engine,
second evidence bus or renderer-owned sampler.

## SAIA task routing

Apply [saia-task-router](skills/saia-task-router/SKILL.md) at task entry. Use its
[worker commands](skills/saia-task-router/references/workers.md) with the smallest
provider-authorized inputs. Keep credentials and participant data out of worker
inputs. This copy is pinned to [For AI revision 213a8ecc](https://github.com/GeorgeFejer91/for-ai-skill/tree/213a8ecc8a559ee3cce5911a6010e10e6edaa840/skills/saia-task-router).

| Routine work | Default route and acceptance |
| --- | --- |
| File operations, format conversions, and known build or test sequences | Run the existing command or script directly. Verify its output against the expected file, schema, or test result. |
| Repo update or sync | Run Git directly. Check the worktree, branch, and upstream before fetching and fast-forwarding. Verify the target commit and working-tree state. Return dirty or divergent cases to the parent for a decision. |
| Push an authorized commit | Run the exact push directly after the parent pins the remote, destination ref, and source commit. Verify the actual remote ref and applicable CI. Reconcile remote state after a rejected or uncertain push before another attempt. |
| Rebuild, reinstall, and launch | Run the project's existing commands directly on the intended Windows host. Record the source revision, installer hash, installed version and required settings evidence. Verify launch from the installed executable with the project's runtime gate. |
| Batched receipt triage and bounded file or code judgment | Use SAIA. Give text jobs explicit precedence for conflicting or missing evidence and validate the returned record IDs and fields. Use Qwen3 30B Instruct for straightforward extraction and Qwen3 Coder Next for mixed release receipts or code. Use OpenCode when a worker needs local files or exact permitted commands and its judgment adds value. Keep the parent responsible for actual acceptance. |

For delegated execution, prefer one reviewed workflow command and require the
worker to invoke it. Verify the effects independently. A guard that stops work
before a change is blocked. A failed operation or a mismatched effect is failed.
Absent required evidence is unverified even when a command exits zero or the
worker reports success. Keep machine checks authoritative for refs, hashes,
installed versions, settings, and launch.

Record the route, model when used, outcome, independent evidence, elapsed time
including preparation and verification, retries, and any available input, cached
input, and output tokens in the existing task evidence. Use the same fixtures and
acceptance checks when comparing routes. For long-running work, monitor the
process or CI job to a terminal state and then verify the effects. If delegation
fails, finish directly within the same authorized scope. Before retrying a
mutation, check which effects already occurred. Rerun a focused comparison after
changing the model, worker, command, or verifier.
