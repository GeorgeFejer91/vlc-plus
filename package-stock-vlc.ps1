param(
    [Parameter(Mandatory = $true)]
    [ValidateScript({ Test-Path -LiteralPath $_ -PathType Leaf })]
    [string]$QtPluginPath,
    [Parameter(Mandatory = $true)]
    [ValidateScript({ Test-Path -LiteralPath $_ -PathType Leaf })]
    [string]$LauncherExePath,
    [Parameter(Mandatory = $true)]
    [ValidateScript({ Test-Path -LiteralPath $_ -PathType Leaf })]
    [string]$BridgeDllPath,
    [Parameter(Mandatory = $true)]
    [ValidateScript({ Test-Path -LiteralPath $_ -PathType Container })]
    [string]$MinGwBin
)

$ErrorActionPreference = 'Stop'
$project = $PSScriptRoot
$build = Join-Path $project 'build'
$downloads = Join-Path $build 'downloads'
$stage = Join-Path $build 'stock-vlc-package\stage'
$source = Join-Path $project 'vlc-qt'
$archive = Join-Path $downloads 'vlc-3.0.20-win64.zip'
$archiveHash = '75D946B166476191DF3D93783F7683B7A1A5176AAD105E1CD46D940C049F7CDC'

if (-not (Test-Path -LiteralPath $source -PathType Container)) {
    throw 'The tracked VLC Qt integration source is missing.'
}

New-Item -ItemType Directory -Force -Path $downloads | Out-Null
if (-not (Test-Path -LiteralPath $archive -PathType Leaf) -or
    (Get-Item -LiteralPath $archive).Length -ne 76999622) {
    & curl.exe --fail --location --retry 3 --continue-at - --silent --show-error `
        --output $archive `
        'https://download.videolan.org/pub/videolan/vlc/3.0.20/win64/vlc-3.0.20-win64.zip'
    if ($LASTEXITCODE -ne 0) { throw 'Pinned VLC archive download failed.' }
}
if ((Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash -ne $archiveHash) {
    throw 'Pinned VLC archive hash mismatch.'
}

Add-Type -AssemblyName System.IO.Compression.FileSystem
$stock = [IO.Compression.ZipFile]::OpenRead($archive)
try {
    $entry = $stock.GetEntry('vlc-3.0.20/plugins/gui/libqt_plugin.dll')
    if ($null -eq $entry) { throw 'Pinned VLC archive has an unexpected Qt layout.' }
    $stream = $entry.Open()
    try { $stockPluginHash = (Get-FileHash -InputStream $stream -Algorithm SHA256).Hash } finally { $stream.Dispose() }
    $entry = $stock.GetEntry('vlc-3.0.20/vlc.exe')
    if ($null -eq $entry) { throw 'Pinned VLC archive has no launcher.' }
    $stream = $entry.Open()
    try { $stockExeHash = (Get-FileHash -InputStream $stream -Algorithm SHA256).Hash } finally { $stream.Dispose() }
} finally { $stock.Dispose() }
if ($stockPluginHash -ne 'A0FC9A46EE42A8A98F5455E727E9C9006F0354454D8F6CF39FFD86053E5AD6A4' -or
    $stockExeHash -ne '6A72CC8649A63B017844C4C1F3885A250D1A982FFE5F1E58B6F1432FE9198E62') {
    throw 'Extracted VLC files do not match the pinned archive.'
}
$modifiedPluginHash = (Get-FileHash -LiteralPath $QtPluginPath -Algorithm SHA256).Hash
if ($modifiedPluginHash -eq $stockPluginHash) {
    throw 'The supplied Qt plugin is identical to stock VLC and has no Flubber integration.'
}
$modifiedExeHash = (Get-FileHash -LiteralPath $LauncherExePath -Algorithm SHA256).Hash
if ($modifiedExeHash -eq $stockExeHash) {
    throw 'The supplied VLC launcher is identical to stock and cannot preload Qt dependencies.'
}
$launcherImports = @(& (Join-Path $MinGwBin 'objdump.exe') -p $LauncherExePath | Select-String 'DLL Name: libvlc.dll')
if ($LASTEXITCODE -ne 0 -or $launcherImports.Count -eq 0) {
    throw 'The supplied launcher does not import libvlc.dll; use bin/.libs/vlc.exe, not the libtool wrapper.'
}

# The package retains the complete official VLC tree and uses a launcher built
# from its pinned Windows source to preload the dynamic Qt module dependencies.
$expectedStage = [IO.Path]::GetFullPath((Join-Path $project 'build\stock-vlc-package\stage'))
$stage = [IO.Path]::GetFullPath($stage)
$buildRoot = [IO.Path]::GetFullPath($build)
if ($stage -ne $expectedStage -or
    -not $stage.StartsWith($buildRoot + [IO.Path]::DirectorySeparatorChar,
                           [StringComparison]::OrdinalIgnoreCase)) {
    throw 'Package staging path escaped the side project.'
}
if (Test-Path -LiteralPath $stage) {
    Remove-Item -LiteralPath $stage -Recurse -Force
}
New-Item -ItemType Directory -Force -Path $stage | Out-Null
$stock = [IO.Compression.ZipFile]::OpenRead($archive)
try {
    $seen = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($entry in $stock.Entries) {
        if (-not $entry.FullName.StartsWith('vlc-3.0.20/', [StringComparison]::Ordinal)) { throw 'Unexpected archive root.' }
        $relative = $entry.FullName.Substring('vlc-3.0.20/'.Length)
        if (-not $relative) { continue }
        $destination = [IO.Path]::GetFullPath((Join-Path $stage $relative))
        if (-not $destination.StartsWith($stage + [IO.Path]::DirectorySeparatorChar, [StringComparison]::OrdinalIgnoreCase)) { throw 'Archive entry escaped staging.' }
        if (-not $seen.Add($relative)) { throw 'Duplicate archive entry.' }
        if (-not $entry.Name) {
            New-Item -ItemType Directory -Force -Path $destination | Out-Null
        } else {
            New-Item -ItemType Directory -Force -Path (Split-Path -Parent $destination) | Out-Null
            [IO.Compression.ZipFileExtensions]::ExtractToFile($entry, $destination, $false)
        }
    }
} finally { $stock.Dispose() }

$plugin = Join-Path $stage 'plugins\gui\libqt_plugin.dll'
Copy-Item -LiteralPath $QtPluginPath -Destination $plugin -Force
$launcher = Join-Path $stage 'vlc.exe'
Copy-Item -LiteralPath $LauncherExePath -Destination $launcher -Force
$bridge = Join-Path $stage 'flubber_bridge.dll'
Copy-Item -LiteralPath $BridgeDllPath -Destination $bridge -Force
$ledger = Join-Path $build 'ledger'
Copy-Item -LiteralPath (Join-Path $ledger 'vlc-experiment.exe') -Destination $stage

# VLC already supports an executable-local portable profile. Use it so VLC+
# never shares Qt settings with an ordinary VLC installation.
$portable = Join-Path $stage 'portable'
New-Item -ItemType Directory -Force -Path $portable | Out-Null
[IO.File]::WriteAllText((Join-Path $portable 'README.txt'),
    "VLC+ stores its own settings in this portable profile. Regular VLC settings are separate.`n",
    [Text.UTF8Encoding]::new($false))

# The MSYS2 Qt 5 build is dynamic. Deploy its Windows platform plugin and the
# exact transitive MinGW DLL imports used by the modified Qt module.
$objdump = Join-Path $MinGwBin 'objdump.exe'
$qwindows = Join-Path $MinGwBin '..\share\qt5\plugins\platforms\qwindows.dll'
$qoffscreen = Join-Path $MinGwBin '..\share\qt5\plugins\platforms\qoffscreen.dll'
$vistaStyle = Join-Path $MinGwBin '..\share\qt5\plugins\styles\qwindowsvistastyle.dll'
$svgIcon = Join-Path $MinGwBin '..\share\qt5\plugins\iconengines\qsvgicon.dll'
$svgImage = Join-Path $MinGwBin '..\share\qt5\plugins\imageformats\qsvg.dll'
if (-not (Test-Path -LiteralPath $objdump -PathType Leaf) -or
    -not (Test-Path -LiteralPath $qwindows -PathType Leaf) -or
    -not (Test-Path -LiteralPath $qoffscreen -PathType Leaf) -or
    -not (Test-Path -LiteralPath $vistaStyle -PathType Leaf) -or
    -not (Test-Path -LiteralPath $svgIcon -PathType Leaf) -or
    -not (Test-Path -LiteralPath $svgImage -PathType Leaf)) {
    throw 'MinGW objdump or Qt Windows/SVG plugins are missing.'
}
$platform = Join-Path $stage 'qt5\plugins\platforms\qwindows.dll'
$offscreen = Join-Path $stage 'qt5\plugins\platforms\qoffscreen.dll'
$style = Join-Path $stage 'qt5\plugins\styles\qwindowsvistastyle.dll'
$iconEngine = Join-Path $stage 'qt5\plugins\iconengines\qsvgicon.dll'
$imageFormat = Join-Path $stage 'qt5\plugins\imageformats\qsvg.dll'
foreach ($pair in @(@($qwindows, $platform), @($qoffscreen, $offscreen), @($vistaStyle, $style),
                   @($svgIcon, $iconEngine), @($svgImage, $imageFormat))) {
    New-Item -ItemType Directory -Force -Path (Split-Path -Parent $pair[1]) | Out-Null
    Copy-Item -LiteralPath $pair[0] -Destination $pair[1]
}
@('[Paths]', 'Plugins=qt5/plugins') |
    Set-Content -LiteralPath (Join-Path $stage 'qt.conf') -Encoding ascii
$queue = [Collections.Generic.Queue[string]]::new()
foreach ($binary in @($launcher, $plugin, $bridge, $platform, $offscreen, $style,
                     $iconEngine, $imageFormat)) { $queue.Enqueue($binary) }
$visited = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
$runtimeDlls = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
while ($queue.Count -gt 0) {
    $binary = $queue.Dequeue()
    if (-not $visited.Add($binary)) { continue }
    foreach ($line in (& $objdump -p $binary)) {
        if ($line -notmatch '^\s*DLL Name:\s*(\S+)') { continue }
        $dllName = $Matches[1]
        $bundled = Join-Path $stage $dllName
        $fromMinGw = Join-Path $MinGwBin $dllName
        if (Test-Path -LiteralPath $bundled -PathType Leaf) {
            $queue.Enqueue($bundled)
        } elseif (Test-Path -LiteralPath $fromMinGw -PathType Leaf) {
            Copy-Item -LiteralPath $fromMinGw -Destination $bundled
            $runtimeDlls.Add($dllName) | Out-Null
            $queue.Enqueue($bundled)
        }
    }
}

# VLC validates cache entries against installed file timestamps. Inno Setup
# writes new timestamps, so a staged cache is stale after installation.
$pluginCache = Join-Path $stage 'plugins\plugins.dat'
if (Test-Path -LiteralPath $pluginCache -PathType Leaf) {
    Remove-Item -LiteralPath $pluginCache -Force
}

$sourceDestination = Join-Path $stage 'source'
New-Item -ItemType Directory -Force -Path $sourceDestination | Out-Null
Copy-Item -LiteralPath (Join-Path $ledger 'runner-source.zip') -Destination $sourceDestination
$repository = (& git -C $project rev-parse --show-toplevel).Trim()
if ($LASTEXITCODE -ne 0) { throw 'Git repository unavailable for source packaging.' }
$sourceState = @(& git -C $repository status --porcelain)
if ($LASTEXITCODE -ne 0 -or $sourceState.Count -ne 0) {
    throw 'Commit the VLC Qt integration and package script before staging.'
}
$faceSource = Join-Path $project 'assets\face'
$faceDestination = Join-Path $stage 'assets\face'
$faceFiles = @('vlc-face-atlases.json', 'NOTICE.md', 'photo-atlas-packs-v1.json',
    'affect-face-atlas-v3.json', 'photo-reference-v3.png') +
    @(1..8 | ForEach-Object { 'photo-synthetic-{0:D2}.png' -f $_ })
$assetState = @(& git -C $repository status --porcelain -- 'assets/face')
if ($LASTEXITCODE -ne 0 -or $assetState.Count -ne 0) {
    throw 'Commit the face atlas assets before staging.'
}
New-Item -ItemType Directory -Force -Path $faceDestination | Out-Null
foreach ($name in $faceFiles) {
    $from = Join-Path $faceSource $name
    if (-not (Test-Path -LiteralPath $from -PathType Leaf)) { throw "Face asset missing: $name" }
    Copy-Item -LiteralPath $from -Destination (Join-Path $faceDestination $name)
}
$sampleDestination = Join-Path $stage 'examples\media'
New-Item -ItemType Directory -Force -Path $sampleDestination | Out-Null
foreach ($sample in @('dictator-3-study.mp4', 'NOTICE.md')) {
    Copy-Item -LiteralPath (Join-Path $project ('examples\media\' + $sample)) -Destination (Join-Path $sampleDestination $sample)
}
$sourceCommit = (& git -C $repository rev-parse HEAD).Trim()
$sourceArchive = Join-Path $sourceDestination 'vlc-plus-source.zip'
& git -C $repository archive --format=zip --output $sourceArchive HEAD
if ($LASTEXITCODE -ne 0) { throw 'Standalone source archive creation failed.' }
New-Item -ItemType Directory -Force -Path (Join-Path $stage 'licenses') | Out-Null
Copy-Item -LiteralPath (Join-Path $project 'LICENSE') `
    -Destination (Join-Path $stage 'licenses\VLC-PLUS-GPL-2.0.txt')
Copy-Item -Path (Join-Path $project 'licenses\*') -Destination (Join-Path $stage 'licenses')
Copy-Item -LiteralPath (Join-Path $ledger 'source\LICENSE') -Destination (Join-Path $stage 'licenses\Experiment-Runner.txt')
Copy-Item -LiteralPath (Join-Path $ledger 'source\experiment-runner\dist\surveyjs-notices.txt') -Destination (Join-Path $stage 'licenses')

$dependencyBinaries = @($qwindows, $qoffscreen, $vistaStyle, $svgIcon, $svgImage) +
    @($runtimeDlls | ForEach-Object { Join-Path $MinGwBin $_ })
$dependencyInput = Join-Path $build 'dependency-binaries.json'
[IO.File]::WriteAllText($dependencyInput, (ConvertTo-Json -InputObject @($dependencyBinaries) -Depth 2), [Text.UTF8Encoding]::new($false))
& python (Join-Path $project 'scripts\package-dependencies.py') --project $project --stage $stage --mingw $MinGwBin --binaries $dependencyInput
if ($LASTEXITCODE -ne 0) { throw 'Runtime dependency notices/source preservation failed.' }

$manifest = [ordered]@{
    schema = 'vlc-plus-package/v1'
    vlcVersion = '3.0.20'
    officialArchiveSha256 = $archiveHash
    stockExeSha256 = $stockExeHash
    stockQtPluginSha256 = $stockPluginHash
    sourceCommit = $sourceCommit
    files = [ordered]@{}
}
foreach ($name in @('vlc.exe', 'libvlc.dll', 'libvlccore.dll',
                   'plugins\gui\libqt_plugin.dll',
                   'flubber_bridge.dll', 'vlc-experiment.exe', 'qt.conf',
                   'qt5\plugins\platforms\qwindows.dll',
                   'qt5\plugins\platforms\qoffscreen.dll',
                   'qt5\plugins\styles\qwindowsvistastyle.dll',
                   'qt5\plugins\iconengines\qsvgicon.dll',
                   'qt5\plugins\imageformats\qsvg.dll',
                   'source\vlc-plus-source.zip',
                   'examples\media\dictator-3-study.mp4',
                   'examples\media\NOTICE.md',
                   'licenses\VLC-PLUS-GPL-2.0.txt',
                   'licenses\AFFECT-RESEARCH-BSD-3-Clause.txt') + @($runtimeDlls | Sort-Object) +
                   @($faceFiles | ForEach-Object { Join-Path 'assets\face' $_ })) {
    $path = Join-Path $stage $name
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
        throw "Expected package file is missing: $name"
    }
}
foreach ($file in Get-ChildItem -LiteralPath $stage -Recurse -File | Sort-Object FullName) {
    if ($file.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Linked package files are unsupported.' }
    $relative = $file.FullName.Substring($stage.Length + 1).Replace('\', '/')
    $manifest.files[$relative] = (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
}
[IO.File]::WriteAllText((Join-Path $stage 'manifest.json'),
    (($manifest | ConvertTo-Json -Depth 4) + "`n"), [Text.UTF8Encoding]::new($false))

Write-Output "Stock VLC Flubber candidate staged: $stage"
