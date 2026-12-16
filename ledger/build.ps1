[CmdletBinding()]
param(
    [string]$RunnerRepository,
    [switch]$DebugBuild
)

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$build = Join-Path $root 'build\ledger'
$arguments = @()
if ($RunnerRepository) { $arguments += @('--repository', (Resolve-Path -LiteralPath $RunnerRepository).Path) }
& python (Join-Path $PSScriptRoot 'prepare.py') @arguments
if ($LASTEXITCODE) { throw 'Pinned experiment sources could not be prepared.' }
& node --test (Join-Path $PSScriptRoot 'video.test.mjs')
if ($LASTEXITCODE) { throw 'VLC occurrence checks failed.' }
Push-Location (Join-Path $build 'source')
try {
    & pnpm install --frozen-lockfile
    if ($LASTEXITCODE) { throw 'Experiment frontend dependencies failed.' }
    & node --test test/research-planner-questionnaire-manifest.test.js test/research-runner-master.test.js
    if ($LASTEXITCODE) { throw 'Recipe correspondence checks failed.' }
    $profile = if ($DebugBuild) { 'debug' } else { 'release' }
    $options = @()
    if (!$DebugBuild) { $options += '--release' }
    & node scripts/build-runner-desktop.js @options
    if ($LASTEXITCODE) { throw 'VLC experiment playback build failed.' }
    Copy-Item -LiteralPath "native\target\$profile\affect-runner.exe" -Destination (Join-Path $build 'vlc-experiment.exe') -Force
} finally {
    Pop-Location
}
