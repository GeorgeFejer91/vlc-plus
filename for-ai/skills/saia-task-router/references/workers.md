# Worker commands

Run these from PowerShell 7. Set `$scripts` to the `scripts` directory next to the installed `saia-task-router/SKILL.md`. The direct helpers need access to the approved network endpoints and the local credential store. Use the current agent if those are unavailable under the active sandbox.

## Text and code

```powershell
& (Join-Path $scripts 'Invoke-Saia.ps1') -Prompt $brief
& (Join-Path $scripts 'Invoke-Saia.ps1') -Model qwen3-coder-next -Prompt $codeBrief
& (Join-Path $scripts 'Invoke-Saia.ps1') -PromptFile $approvedUtf8Brief
& (Join-Path $scripts 'Invoke-Saia.ps1') -Model deepseek-v4.1-flash-1017 -MaxTokens 4096 -Prompt $reasoningBrief
```

Qwen defaults to a 384-token completion budget. Scale it with the requested output. DeepSeek can use 2,048–4,096 completion tokens including reasoning. `-Verbose` reports SAIA usage. `-PromptFile` sends the UTF-8 contents to SAIA through the helper, which lets Codex verify a compact result without reading the full brief into its own context.

When a local checker already exists, run the handoff and verification in one shell tool call. Pass the result to the checker as data and keep its output to a short acceptance report.

```powershell
$ErrorActionPreference = 'Stop'
& (Join-Path $scripts 'Invoke-Saia.ps1') -PromptFile $approvedUtf8Brief -MaxTokens $budget -Verbose |
    Set-Content -LiteralPath $resultPath -Encoding utf8
python $verifierPath $resultPath
if ($LASTEXITCODE -ne 0) { throw 'The result did not pass local verification.' }
```

## Optional OpenRouter decision

```powershell
& (Join-Path $scripts 'Invoke-SaiaRouted.ps1') -TaskSummary 'Draft unit tests for a supplied parser snippet.' -PromptFile $approvedUtf8Brief
```

Send a short sanitized description as `-TaskSummary`. Either `-Prompt` or `-PromptFile` supplies the actual SAIA brief. OpenRouter receives only the summary. The result includes the model, decision cost, and answer. `defer` skips generation. Use `-DecisionOnly` in place of the prompt to inspect the route. If access or the free classifier is unavailable, use the main routing table.

## Repository worker and child threads

```powershell
& (Join-Path $scripts 'Start-SaiaOpenCode.ps1') -Directory $approvedProject -Prompt $repoBrief
```

Install OpenCode separately. The helper loads its bundled provider configuration for the session. The worker starts with reads. Supply `-AllowEdits` for an authorized isolated edit and `-AllowCommand 'python -m unittest -v'` for an exact authorized test command. Review the real diff. `-Interactive` opens the OpenCode terminal interface for a project.

Native Codex children inherit the parent's provider. An existing Codex parent or child can call the helpers, and OpenCode owns its own worker session. Use a separately configured SAIA Codex profile for a whole-task SAIA session. Verify a full child-result round trip before relying on native all-SAIA threading. An installed CLI 0.154.0 test reached HTTP 400 when SAIA received an `agent_message` history item.

## Credentials

Supply `SAIA_API_KEY` and optional `OPENROUTER_API_KEY` through the process environment using your local secret store. On Windows the helpers also recognize the current-user DPAPI-protected credentials in `%LOCALAPPDATA%\Codex`. To import from a key file on Windows, pass `-KeyFile` with a synthetic test prompt to `Invoke-Saia.ps1`, or with `-DecisionOnly` and a synthetic summary to `Invoke-SaiaRouted.ps1`. Each helper saves the protected key after a valid response. Keep the original key file outside the repository.
