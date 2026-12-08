param(
    [Parameter(Mandatory)]
    [ValidateSet('SAIA', 'OpenRouter')]
    [string]$Provider,

    [string]$KeyFile
)

$ErrorActionPreference = 'Stop'
$isSaia = $Provider -eq 'SAIA'
$variable = if ($isSaia) { 'SAIA_API_KEY' } else { 'OPENROUTER_API_KEY' }
$fileName = if ($isSaia) { 'saia-api-key.dpapi' } else { 'openrouter-api-key.dpapi' }
$keyPath = if ($IsWindows -and $env:LOCALAPPDATA) {
    Join-Path $env:LOCALAPPDATA "Codex/$fileName"
}

if ($KeyFile) {
    if (!$keyPath) { throw "Set $variable for this process. Key file import requires Windows." }
    $plainKey = (Get-Content -LiteralPath $KeyFile -Raw).Trim()
} else {
    $plainKey = [Environment]::GetEnvironmentVariable($variable)
}

if ($plainKey -or $KeyFile) {
    $pattern = if ($isSaia) { '^[A-Za-z0-9_.~+/=-]{16,}$' } else { '^sk-or-v1-[A-Za-z0-9_-]+$' }
    if ($plainKey -notmatch $pattern) { throw "Invalid $Provider API key format." }
    $secureKey = ConvertTo-SecureString -String $plainKey -AsPlainText -Force
} elseif ($keyPath -and (Test-Path -LiteralPath $keyPath -PathType Leaf)) {
    $secureKey = Get-Content -LiteralPath $keyPath -Raw | ConvertTo-SecureString
} else {
    throw "Missing credential. Set $variable for this process."
}

[pscustomobject]@{
    Credential = [pscredential]::new($Provider, $secureKey)
    KeyPath = $keyPath
}
