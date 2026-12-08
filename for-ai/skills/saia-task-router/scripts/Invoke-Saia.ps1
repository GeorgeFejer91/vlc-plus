[CmdletBinding(DefaultParameterSetName = 'Inline')]
param(
    [Parameter(Mandatory, ParameterSetName = 'Inline')]
    [ValidateNotNullOrEmpty()]
    [string]$Prompt,

    [Parameter(Mandatory, ParameterSetName = 'File')]
    [string]$PromptFile,

    [ValidateRange(1, 4096)]
    [int]$MaxTokens = 384,

    [ValidateSet('qwen3-30b-a3b-instruct-2507', 'qwen3-coder-next', 'deepseek-v4.1-flash-1017')]
    [string]$Model = 'qwen3-30b-a3b-instruct-2507',

    [ValidateNotNullOrEmpty()]
    [string]$KeyFile
)

$ErrorActionPreference = 'Stop'
if ($PSCmdlet.ParameterSetName -eq 'File') {
    $Prompt = Get-Content -LiteralPath $PromptFile -Raw -Encoding UTF8
}
if ([string]::IsNullOrWhiteSpace($Prompt)) { throw 'The SAIA brief is empty.' }

$auth = & (Join-Path $PSScriptRoot 'Get-WorkerCredential.ps1') -Provider SAIA -KeyFile $KeyFile
$body = @{
    model = $Model
    messages = @(@{ role = 'user'; content = $Prompt })
    max_tokens = $MaxTokens
} | ConvertTo-Json -Depth 4 -Compress

try {
    $response = Invoke-RestMethod `
        -Uri 'https://chat-ai.academiccloud.de/v1/chat/completions' `
        -Method Post `
        -Headers @{ Authorization = 'Bearer ' + $auth.Credential.GetNetworkCredential().Password } `
        -ContentType 'application/json; charset=utf-8' `
        -Body ([Text.Encoding]::UTF8.GetBytes($body)) `
        -TimeoutSec 40 -MaximumRedirection 0 -Verbose:$false
} catch {
    $status = $_.Exception.Response.StatusCode
    if ($status) {
        throw "SAIA request failed (HTTP $([int]$status))."
    }
    throw 'Could not connect to the SAIA endpoint.'
}

$choice = $response.choices | Select-Object -First 1
$answer = $choice.message.content
if ([string]::IsNullOrWhiteSpace($answer) -or $choice.finish_reason -ne 'stop') {
    throw 'SAIA did not return a complete text answer. Check the task and output token limit.'
}

if ($PSBoundParameters.ContainsKey('KeyFile')) {
    New-Item -ItemType Directory -Path (Split-Path $auth.KeyPath -Parent) -Force | Out-Null
    ConvertFrom-SecureString -SecureString $auth.Credential.Password | Set-Content -LiteralPath $auth.KeyPath -NoNewline
}

Write-Verbose "SAIA $Model used $($response.usage.prompt_tokens) input and $($response.usage.completion_tokens) output tokens."
$answer.Trim()
