[CmdletBinding(DefaultParameterSetName = 'Inline')]
param(
    [Parameter(Mandatory)]
    [ValidateNotNullOrEmpty()]
    [ValidateLength(1, 768)]
    [string]$TaskSummary,

    [Parameter(Mandatory, ParameterSetName = 'Inline')]
    [ValidateNotNullOrEmpty()]
    [string]$Prompt,

    [Parameter(Mandatory, ParameterSetName = 'File')]
    [string]$PromptFile,

    [Parameter(Mandatory, ParameterSetName = 'Decision')]
    [switch]$DecisionOnly,

    [Parameter(ParameterSetName = 'Decision')]
    [ValidateNotNullOrEmpty()]
    [string]$KeyFile
)

$ErrorActionPreference = 'Stop'
$auth = & (Join-Path $PSScriptRoot 'Get-WorkerCredential.ps1') -Provider OpenRouter -KeyFile $KeyFile
$decider = 'perplexity/pplx-decider-flash-v1.3:free'
$body = @{
    model = $decider
    state = $TaskSummary
    provider = @{ allow_fallbacks = $false; max_price = @{ prompt = 0; completion = 0 } }
    questions = @{
        route = @{
            type = 'choice'
            instructions = 'Choose the cheapest sufficient route for the described task. Use defer when the task is ambiguous, requires live tools, or has high consequences.'
            criteria = @{
                text = 'Routine non-code text judgment such as classification, summarization, translation, rewriting, or extracting fields from supplied content.'
                code = 'A bounded coding task using a supplied snippet, such as writing tests, explaining a stack trace, or drafting a small patch. Verification is straightforward.'
                reasoning = 'A bounded, tool-free task that needs several dependent reasoning steps or explicit constraint checking. The answer is short and independently checkable.'
                defer = 'Private or unauthorized material, high-impact decisions, unclear requirements, repository access, live research, or work that needs tools.'
            }
        }
    }
} | ConvertTo-Json -Depth 8 -Compress

try {
    $decision = Invoke-RestMethod `
        -Uri 'https://openrouter.ai/api/alpha/decisions' -Method Post `
        -Headers @{ Authorization = 'Bearer ' + $auth.Credential.GetNetworkCredential().Password } `
        -ContentType 'application/json; charset=utf-8' -Body ([Text.Encoding]::UTF8.GetBytes($body)) `
        -TimeoutSec 15 -MaximumRedirection 0 -Verbose:$false
} catch {
    $status = $_.Exception.Response.StatusCode
    if ($status) { throw "OpenRouter routing failed (HTTP $([int]$status))." }
    throw 'Could not connect to the OpenRouter decision endpoint.'
}

$answer = $decision.answers.route
if ($answer.type -ne 'choice' -or $answer.choice -cnotin @('text', 'code', 'reasoning', 'defer') -or
    $null -eq $decision.usage.cost -or $decision.usage.cost -ne 0) {
    throw 'OpenRouter did not return a valid zero-cost route.'
}

if ($PSBoundParameters.ContainsKey('KeyFile')) {
    New-Item -ItemType Directory -Path (Split-Path $auth.KeyPath -Parent) -Force | Out-Null
    ConvertFrom-SecureString -SecureString $auth.Credential.Password | Set-Content -LiteralPath $auth.KeyPath -NoNewline
}

$probability = [double]$answer.probabilities.($answer.choice)
$route = if ($probability -ge 0.75 -and $probability -le 1.0) { $answer.choice } else { 'defer' }
$routes = @{
    text = @{ Model = 'qwen3-30b-a3b-instruct-2507'; MaxTokens = 384 }
    code = @{ Model = 'qwen3-coder-next'; MaxTokens = 1024 }
    reasoning = @{ Model = 'deepseek-v4.1-flash-1017'; MaxTokens = 4096 }
}
$options = $routes[$route]
$result = [pscustomobject]@{
    Route = $route
    Probability = $probability
    DecisionModel = $decision.model
    DecisionCost = $decision.usage.cost
    SaiaModel = $options.Model
    Answer = $null
}
if (!$DecisionOnly -and $options) {
    $helper = Join-Path $PSScriptRoot 'Invoke-Saia.ps1'
    if ($PSCmdlet.ParameterSetName -eq 'File') {
        $result.Answer = & $helper -PromptFile $PromptFile @options
    } else {
        $result.Answer = & $helper -Prompt $Prompt @options
    }
}
$result
