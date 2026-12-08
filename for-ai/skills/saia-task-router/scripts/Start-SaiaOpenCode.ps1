[CmdletBinding(DefaultParameterSetName = 'Worker')]
param(
    [Parameter(Mandatory)]
    [string]$Directory,

    [Parameter(Mandatory, ParameterSetName = 'Worker')]
    [ValidateNotNullOrEmpty()]
    [string]$Prompt,

    [Parameter(Mandatory, ParameterSetName = 'Interactive')]
    [switch]$Interactive,

    [ValidateSet('qwen3-coder-next', 'qwen3-30b-a3b-instruct-2507', 'deepseek-v4.1-flash-1017')]
    [string]$Model = 'qwen3-coder-next',

    [Parameter(ParameterSetName = 'Worker')]
    [switch]$AllowEdits,

    [Parameter(ParameterSetName = 'Worker')]
    [string[]]$AllowCommand = @(),

    [Parameter(ParameterSetName = 'Worker')]
    [switch]$Json
)

$ErrorActionPreference = 'Stop'
$opencode = Get-Command opencode.ps1 -CommandType ExternalScript -ErrorAction SilentlyContinue
if (!$opencode) { $opencode = Get-Command opencode -CommandType Application }
$project = Get-Item -LiteralPath $Directory
if ($project -isnot [IO.DirectoryInfo]) {
    throw 'Directory must be a filesystem directory.'
}

$auth = & (Join-Path $PSScriptRoot 'Get-WorkerCredential.ps1') -Provider SAIA
$configuration = Get-Content -LiteralPath (Join-Path $PSScriptRoot '../assets/opencode-saia.json') -Raw |
    ConvertFrom-Json -AsHashtable
$configuration.enabled_providers = @('saia')
$configuration.small_model = 'saia/qwen3-30b-a3b-instruct-2507'
$configuration.share = 'disabled'

if (!$Interactive) {
    $shell = [ordered]@{ '*' = 'deny' }
    foreach ($command in $AllowCommand) {
        if ([string]::IsNullOrWhiteSpace($command) -or $command -match '[*?]') {
            throw 'Provide each permitted shell command literally.'
        }
        $shell[$command] = 'allow'
    }
    $configuration.agent = @{
        'saia-worker' = @{
            mode = 'primary'
            steps = 16
            permission = [ordered]@{
                '*' = 'deny'
                read = 'allow'
                glob = 'allow'
                grep = 'allow'
                external_directory = 'deny'
                edit = if ($AllowEdits) { 'allow' } else { 'deny' }
                bash = $shell
            }
        }
    }
}

$previousKey = $env:SAIA_API_KEY
$previousConfig = $env:OPENCODE_CONFIG_CONTENT
try {
    $env:SAIA_API_KEY = $auth.Credential.GetNetworkCredential().Password
    $env:OPENCODE_CONFIG_CONTENT = $configuration | ConvertTo-Json -Depth 8 -Compress
    $OutputEncoding = [Text.UTF8Encoding]::new($false)
    if ($Interactive) {
        & $opencode.Source --pure --model "saia/$Model" $project.FullName
    } else {
        $format = if ($Json) { 'json' } else { 'default' }
        $Prompt | & $opencode.Source run --pure --dir $project.FullName --model "saia/$Model" --agent saia-worker --format $format
    }
    if ($LASTEXITCODE -ne 0) {
        throw "OpenCode exited with code $LASTEXITCODE."
    }
} finally {
    $env:SAIA_API_KEY = $previousKey
    $env:OPENCODE_CONFIG_CONTENT = $previousConfig
}
