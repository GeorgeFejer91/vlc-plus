---
name: saia-task-router
description: Use to save Codex usage by routing routine text, document, repository, and coding tasks to local tools or GWDG SAIA. Apply before delegating, spawning a subagent, or repeating a failed route.
---

# SAIA task routing

Choose a route at task entry, before starting a worker, or when a new phase changes the work. Honor an explicit model, provider, or sharing instruction. When the current SAIA session fits, use it directly.

1. Use local commands for deterministic search, transformation, counting, linting, and known tests. Keep short answers in the current thread when a handoff would cost comparable effort.
2. Identify the required output, the smallest authorized input, and the cheapest independent check. Use SAIA when the avoided Codex work is likely to exceed the preparation, context transfer, review, and likely rework. Keep context-dependent decisions in the thread that already has the evidence.
3. Batch eligible classification, extraction, translation, and rewriting tasks into one SAIA call before solving the individual items. Pass an authorized local brief as a file when the result can be checked locally. If a deterministic verifier already exists, save and check the worker's result in the same tool call and return compact evidence.

| Need | Route | Check |
| --- | --- | --- |
| Summaries, structured extraction, classification, translation, and prose drafts | Qwen3 30B Instruct | Source facts, counts, schema, and record IDs |
| A short code explanation, test draft, or patch from supplied snippets | Qwen3 Coder Next via the text helper | Parser, tests, or behavior traced against source |
| File inspection or a reversible change with a known check | Qwen3 Coder Next via OpenCode | File and line evidence, actual diff, and independent test result |
| Bounded reasoning with supplied evidence and an independent constraint check | DeepSeek V4.1 Flash | Check each constraint or run the verifier |
| High-impact, security-sensitive, ambiguous, or cross-system decisions, and live source verification | Current agent with the required tools | Primary evidence, project tests, and user requirements |

Read [worker commands](references/workers.md) only when a worker is needed. Send it a short objective, allowed inputs, constraints, acceptance criteria, and a compact output format. Define labels and precedence for classification. Use local filtering to reduce logs and repeated evidence. Keep private material within the user's approved scope. Credentials stay outside briefs and repositories. A repository worker gets an authorized project or staged subset because file reads, project instructions, and tool results can go to SAIA.

Use OpenRouter's free Decider only if the user requests it or two valid SAIA routes plausibly fit and a wrong choice would cost more than classification. Send a sanitized task description to OpenRouter and send the authorized brief to SAIA. Defer on uncertainty, unavailable credentials, or a blocked endpoint and continue with an available route.

Keep one parent responsible for acceptance. Prefer a short helper call to opening a paid child solely to run that helper. Reuse the active thread while it has relevant context. Use a worker session only when its own tools or context justify it. Review returned content as evidence. Reconsider the route when scope grows, a result lacks evidence, or checks fail. Retry once for an identified fix to the brief, answer budget, or model. Take over when verification or retries would erase the gain.

Compare routes on the same tasks and acceptance checks. Measure completed work, Codex preparation and verification, cached and uncached input separately, provider usage, retries, and elapsed time. See [provenance and validation notes](references/routing-evidence.md) when changing or evaluating the policy.
