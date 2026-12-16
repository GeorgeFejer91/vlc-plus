# Planner and runner integration

## Standing forward compatibility requirement

Experiment Planner Ledger owns authoring. One save produces one
`affect-research-planner-recipe` master and its referenced assets. **Experiment
Runner and VLC+ are both runners.** Both must execute the researcher's settings
from those exact bytes. This requirement applies to every new or changed
setting, default, schema, asset rule and runtime interpretation. Apply the
[two-runner gate](VERIFICATION.md#two-runner-gate) every time, including
changes made only in another repository or without a schema bump.

The user selects participant, language path and saved variant for a session.
No separate VLC preset, hand-edited JSON, converter or manual reconstruction
of the study is part of this workflow. Preserve the source and hash-bound
assets. Preserve old schema meanings. An older reader must reject an unknown
requirement before playback or acquisition. Record the missing capability and
keep the requirement open until **both** runners implement it.

## Owners and verification

| Owner | Execution requirements for both runners |
| --- | --- |
| P1 | Study identity and verified location, content, length, duration and geometry |
| P2 | Authored language traversal, questionnaire files, wording, route, validation and responses |
| P3 | Selected variant, repeated occurrences, exact video and interval order, marker identity |
| P4 | Authored desktop geometry, placement, fit and calibration constraints |
| P5 | Feedback presentation, mapping switches, fixed values, binding, grid and response timing |
| P6 | Respect the selected target. Desktop cannot substitute for XR |
| P7 | Strict schema, version and integrity, playback and acquisition policy, output and LSL settings |

Consult the current [Ledger](https://github.com/GeorgeFejer91/experiment-planner-ledger)
and [Experiment Runner](https://github.com/GeorgeFejer91/experiment-runner)
compatibility maps, actual P7 writer, JS/Rust readers and native worker.
Pin the source and fixture identities for each check. When changing the
Runner pin, review and refresh the patches, check the locked dependencies and
repeat the cross-project test. Never take a passing test in an old snapshot as
proof that the current Ledger export runs in both targets.

## VLC+ implementation

The Windows experiment mode uses the pinned Runner source with a VLC media
adapter. See [formats and build notes](../docs/experiment-formats.md). The
native protocol owns occurrence transitions, inputs, neutral resets, sampling,
evidence and partial outcomes. WebView projections supply questionnaires and
feedback. LibVLC plays verified local videos. Keep ordinary Qt preferences,
the standalone Rust bridge streams and Recorder sessions separate. The
historical `vlc-flubber-appearance/v1` example and VLC feedback snapshots
exercise standalone settings only.

Check actual playback, pause/resume, repeated clips, failure, questionnaire
submission, timestamps, requested rates, CSV/TSV, LSL and independent XDF
against the exact artifacts. Shared source and equal plans alone cannot
establish installed or scientific equivalence. XR and resumption of partial
attempts remain unsupported. Keep the overall goal open until observed
evidence covers both targets.
