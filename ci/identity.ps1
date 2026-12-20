# Run only on the temporary, patched Windows build checkout, before compiling.
param([Parameter(Mandatory)][string]$EngineRoot)
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true
$assets = (Resolve-Path -LiteralPath "$PSScriptRoot/../assets").Path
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
    $icons = @{'vera_icon.png'=256; 'title_bar_logo.png'=22; 'title_bar_logo@2x.png'=44}
    foreach ($name in $icons.Keys) {
        Copy-Item -LiteralPath "$assets/dual-$($icons[$name]).png" -Destination "src/app/$name"
        git add -- "src/app/$name"
    }
    Copy-Item -LiteralPath "$assets/dual.ico" -Destination '.github/release/windows/MOICON.ico'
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
