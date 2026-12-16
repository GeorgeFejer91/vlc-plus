# JSON interoperability

| Format | Producer / consumer | Current meaning |
| --- | --- | --- |
| `vlc-flubber-appearance/v1` | Planner export ↔ VLC+ native settings | Flubber colors, transparency, outline/halo, color anchors and six visual mappings |
| `vlc-feedback-settings/v4` | VLC+ settings export ↔ VLC+ settings import | v3 fields plus the target arrow hold duration and grid display style |
| `vlc-feedback-settings/v2`, `v3` | Earlier VLC+ exports → VLC+ settings import | Appearance plus panel, input, layout, grid and face settings; v3 also includes the tap step |
| `affect-research-planner-recipe` with explicit version | Ledger → Experiment Runner and VLC+ experiment mode | The same study JSON, including version 6 with policy v2 and feedback through P5 v4, plus verified external assets |
| `flubbercorder-experiment/v1` | Separate Flubbercorder console | Companion configuration; not a Planner master and not loaded as a full study by VLC+ |

## Run a Ledger experiment

1. In Ledger, save the final experiment JSON. Keep the referenced files under
   the project's `assets` folder. Use the same export in either runner.
2. In a Windows build with experiment mode, choose **Flubber → Open Ledger
   experiment…** and select that file. You can also launch
   `vlc-experiment.exe "C:\Study\experiment.json"` directly.
3. Choose a participant, saved variant and language path. Test the configured
   input in Session settings, then start the session. Review the color labels
   in Experiment details. The study's feedback and controls take precedence
   over normal VLC+ preferences.

The experiment runs in its own window. The desktop protocol handles forms,
timed intervals, feedback, input, sampling, output files, LSL and partial
attempts. VLC decodes each selected video using the verified local media grant.
The current playback contract specifies the complete clip from the beginning
at 1×, unmuted at unity volume, with pause allowed and seeking and looping
disabled. Study output uses the project's session directories. Ordinary
VLC+ snapshots, video-local CSV and the separate Recorder session are independent.

The source build targets desktop studies. It requires Windows x64, WebView2,
local project files and video that passes both the inherited WebView geometry
probe and VLC decoding. The VLC decoder uses software decoding. XR, invalid
integrity, missing assets and incompatible physical layouts block execution.
Earlier generations keep their versioned readers. This is experimental and
has not been qualified for physical timing or recovery of an interrupted study.

## Build and check

The Windows packaging build invokes `./ledger/build.ps1`. The experiment
build uses Python 3.12+, Node 24, pnpm, Git and MSVC Rust. It retrieves
Experiment Runner commit `9fb964a9343639da68d4362ab4d846eaeb64188f` and
applies the reviewed reader changes in `ledger/runner.patch` and the VLC
integration in `ledger/integration.patch`. For offline Git access specify
`-RunnerRepository <checkout>`. Dependency installation uses the frozen locks.
Place `build/ledger/vlc-experiment.exe` beside the matching VLC+ binaries
and plugins. The normal installer build does this during staging.

Run `node ledger/correspondence.mjs <Ledger-checkout> <Runner-checkout>`
after preparing the build. Set `VLC_LEDGER_FFMPEG` to an FFmpeg executable
to create a synthetic project with video. The optional third argument
is the compiled native `runner_master_plan` example. The comparison checks
exact recipe and plan correspondence. Participant playback, recording and
installed testing require separate evidence.

## Ordinary player settings

Use **Flubber → Settings…** to import/export appearance or player settings.
For startup, `--flubber-settings=<absolute JSON path>` loads supported settings;
see [the native guide](../vlc-qt/README.md) for overrides and RC commands.

[The example](../examples/planner-appearance.v1.json) is emitted by the original
Planner exporter at the source commit in [provenance](provenance.md). It
contains no participant, questionnaire, media path, input binding, sampling
rate, sequence or timing authority. Importing it is appearance compatibility.

Native readers reject duplicate/unknown keys and invalid values. Preserve the
current strict settings size limits and validate before replacing live settings.
See [the integration gate](../for-ai/PLANNER-INTEGRATION.md).
