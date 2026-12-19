# Run only on the temporary, patched Windows build checkout, before compiling.
param([Parameter(Mandatory)][string]$EngineRoot, [Parameter(Mandatory)][string]$HudRoot)
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true
$icon = (Resolve-Path -LiteralPath "$HudRoot/assets/app/icon.png").Path
$ico = (Resolve-Path -LiteralPath "$HudRoot/assets/app/icon.ico").Path
Push-Location -LiteralPath $EngineRoot
try {
    $files = @(git diff --cached --name-only)
    if ($files.Count -ne 5 -or $files -notcontains 'src/app/telemetry_capture.rs' -or (git diff --name-only)) {
        throw 'Expected the temporary checkout with the three patches staged.'
    }
    function Set-BuildText([string]$path, [hashtable]$changes) {
        $full = (Resolve-Path -LiteralPath $path).Path
        $text = [IO.File]::ReadAllText($full)
        foreach ($key in $changes.Keys) {
            if (!$text.Contains($key)) { throw "Upstream identity changed in $path. Review before packaging." }
            $text = $text.Replace($key, $changes[$key])
        }
        [IO.File]::WriteAllText($full, $text)
        git add -- $path
    }
    Set-BuildText 'src/app/mod.rs' @{
        '"VERA20K [Phobos]"' = '"MO Dual [Phobos] (unofficial)"'
        '"VERA20K"' = '"MO Dual (unofficial)"'
        'concat!("VERA20K ",' = 'concat!("MO Dual (modified) ",'
    }
    Set-BuildText 'build.rs' @{
        '.set("ProductName", "VERA20k")' = '.set("ProductName", "MO Dual")'
        '.set("FileDescription", "VERA20k")' = '.set("FileDescription", "MO Dual - unofficial modified build")'
        'github.com/YuriPlanet/vera20k' = 'github.com/aaokok/mo-dual-launcher'
    }
    foreach ($name in 'vera_icon.png','title_bar_logo.png','title_bar_logo@2x.png') {
        Copy-Item -LiteralPath $icon -Destination "src/app/$name"
        git add -- "src/app/$name"
    }
    Copy-Item -LiteralPath $ico -Destination '.github/release/windows/MOICON.ico'
    git add -- .github/release/windows/MOICON.ico
    foreach ($name in 'index.html','i18n.ts','i18n.js','dashboard.ts','dashboard.js') {
        $path = (Resolve-Path "tools/telemetry-dashboard/$name").Path
        $text = [IO.File]::ReadAllText($path)
        [IO.File]::WriteAllText($path, ($text -creplace 'VERA20[Kk](?![A-Za-z0-9_])','MO Dual'))
        git add -- $path
    }
    Copy-Item -LiteralPath "$PSScriptRoot/../NOTICE.txt" -Destination 'MO-DUAL-NOTICE.txt'
    git add -f -- MO-DUAL-NOTICE.txt
    git diff --cached --check
    Write-Host "Build tree: $(git write-tree)"
} finally { Pop-Location }
