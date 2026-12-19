param([Parameter(Mandatory)][string]$EngineRoot, [Parameter(Mandatory)][string]$HudRoot)
$ErrorActionPreference = 'Stop'
$root = (Resolve-Path "$PSScriptRoot/..").Path
$engine = (Resolve-Path -LiteralPath $EngineRoot).Path
$hud = (Resolve-Path -LiteralPath $HudRoot).Path
$bundle = "$root/release/artifact"
New-Item -ItemType Directory -Path $bundle | Out-Null
Push-Location $engine
try {
    $exe = python -m tools.cargo_run --resolve vera20k --profile fast
    if ($LASTEXITCODE -or !$exe -or !(Test-Path -LiteralPath $exe)) { throw 'Missing verified Rust executable' }
    $tree = git write-tree
    if ($LASTEXITCODE) { throw 'No engine tree' }
    git archive --format=zip -1 --prefix=mo-dual-engine/ -o "$bundle/engine-source.zip" $tree -- . ':(exclude)docs/images' ':(exclude)art/branding' ':(exclude)integrations/launcher/public' ':(exclude)integrations/launcher/src-tauri/icons' ':(exclude).github/release/windows/test-game'
    if ($LASTEXITCODE) { throw 'Cannot archive engine sources' }
} finally { Pop-Location }
& "$root/build.ps1" -Engine $exe -VeraProject $engine -HudProject $hud -SkipBuild
$dir = "$root/release/dual"
$installer = 'MO336-Dual-Setup.exe'
$zip = [IO.Compression.ZipFile]::OpenRead("$dir/payload.zip")
try {
    $items = @{}
    foreach ($entry in $zip.Entries) {
        $name = $entry.FullName.Replace('\','/')
        if ($name -match '(^|/)(\.git|node_modules|logs)/|^HUD/data/|\.(mix|lnk|pfx|key)$|(^|/)(spawn(map)?\.ini|gamemd\.exe|dashboard-url\.txt)$') {
            throw "Unexpected payload file: $name"
        }
        $items[$name] = $entry
    }
    foreach ($name in @('MOStart.exe','Rust/MOBridge.exe','Rust/vera20k.exe','Rust/config.toml',
        'Rust/tools/telemetry-dashboard/index.html','Rust/LICENSE-GPL','HUD/MoHud.Desktop.exe',
        'HUD/MoHud.Memory.dll','HUD/WebView2Loader.dll','HUD/wwwroot/control/index.html',
        'HUD/wwwroot/overlay/index.html','HUD/assets/data/unit_catalog.json','HUD/assets/data/super_catalog.json')) {
        if (!$items.ContainsKey($name) -or !$items[$name].Length) { throw "Missing $name" }
    }
    $stream = $items['Rust/vera20k.exe'].Open()
    try {
        if ((Get-FileHash -InputStream $stream).Hash -ne (Get-FileHash -LiteralPath $exe).Hash) { throw 'Engine hash mismatch' }
    } finally { $stream.Dispose() }
} finally { $zip.Dispose() }
Copy-Item -LiteralPath "$dir/$installer","$root/使用说明.txt","$root/NOTICE.txt" -Destination $bundle
@{
    launcher = git -C $root rev-parse HEAD
    engine = git -C $engine rev-parse HEAD
    patched_tree = $tree
    hud = git -C $hud rev-parse HEAD
    rust = rustc --version
    engine_sha256 = (Get-FileHash -LiteralPath $exe).Hash
    patches = @(Get-ChildItem "$root/patches/*.patch" | Sort-Object Name | ForEach-Object {
        @{ name=$_.Name; sha256=(Get-FileHash $_.FullName).Hash }
    })
} | ConvertTo-Json -Depth 4 | Set-Content "$bundle/build.json" -Encoding utf8NoBOM
$lines = Get-ChildItem $bundle -File | Sort-Object Name | ForEach-Object { "$((Get-FileHash $_.FullName).Hash.ToLowerInvariant())  $($_.Name)" }
$lines | Set-Content "$bundle/SHA256SUMS.txt" -Encoding utf8NoBOM
$lines
