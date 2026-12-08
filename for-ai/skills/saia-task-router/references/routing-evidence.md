# Routing references and checks

- [Codex Model Routing](https://github.com/peterjohannmedina/codex-model-routing) informed when to keep existing context and when a bounded handoff justifies preparation and verification.
- [Codex Subagent Router](https://github.com/guilhem/codex-subagent-router) informed respecting explicit choices, selecting only among configured routes, and deferring uncertain decisions. Native Codex provider inheritance remains in effect.
- [NVIDIA NeMo Switchyard](https://github.com/NVIDIA-NeMo/Switchyard) informed reassessing the route from observed tool and task outcomes as work progresses.
- [RouteLLM](https://github.com/lm-sys/RouteLLM) informed comparing candidate policies on representative tasks with the same acceptance checks.

Validate diverse tasks with synthetic or authorized briefs. Include deterministic local conversion, text classification with label precedence, bounded test drafting, a read-only repository inspection, deferred high-impact work, a blocked credential store, and a failed acceptance check. Compare with direct execution on the same task. An OpenRouter decision at zero cost or a successful SAIA call establishes that route's runtime behavior. Measured savings require including parent and child input, output, cached input, verification, and retries across successful tasks.

A small November 2026 benchmark used fresh Codex CLI sessions with GPT-5.6 Sol at low effort. Each arm received the same synthetic briefs and checks. Qwen3 30B Instruct passed a 75-ticket classification and an eight-item action extraction. Across those two accepted tasks, the single-call handoff and verification used 91,924 total Codex tokens versus 218,344 for direct execution. Uncached Codex input plus output was 10,900 versus 25,832. With the verifier in a separate tool call, offloading used 38,164 uncached input plus output tokens. Cache hits and tool paths varied across runs. The totals describe these executions and do not establish subscription savings.

Qwen3 Coder Next missed required edge-case coverage in both attempts on a short parser-test task. The direct run met all eight checks. Check coverage and include the cost of fixes or taking over when assessing whether to offload similar tasks.
