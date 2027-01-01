# Run only on the temporary, patched Windows build checkout, before compiling.
param([Parameter(Mandatory)][string]$EngineRoot)
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true
$assets = (Resolve-Path -LiteralPath "$PSScriptRoot/../assets").Path
Push-Location -LiteralPath $EngineRoot
try {
    $expected = 'src/app/initialize.rs','src/app/presentation/sidebar_surface.rs',
        'src/app/telemetry_capture.rs','src/bin/telemetry-serve.rs','src/sim/telemetry.rs'
    $files = @(git diff --cached --name-only)
    if ($files.Count -ne $expected.Count -or (Compare-Object $expected $files -CaseSensitive) -or (git diff --name-only)) {
        throw 'Expected the temporary checkout with the three patches staged.'
    }

    # Match a single Rust field, then allow only the reviewed, case-sensitive values.
    # Change the captured value only; do not rewrite identical text elsewhere.
    function Convert-Field([string]$text, [string]$field, [string]$pattern, [string[]]$known, [string[]]$branded) {
        $found = [regex]::Matches($text, $pattern)
        if ($found.Count -eq 1) {
            $value = $found[0].Groups[1]
            $i = [array]::IndexOf($known, $value.Value)
            if ($i -ge 0) {
                $out = if ($branded.Count -eq 1) { $branded[0] } else { $branded[$i] }
                return $text.Remove($value.Index, $value.Length).Insert($value.Index, $out)
            }
        }
        throw "Missing, ambiguous or unreviewed upstream identity: $field. Review before packaging."
    }

    $appPath = (Resolve-Path -LiteralPath 'src/app/mod.rs').Path
    $app = [IO.File]::ReadAllText($appPath)
    # apply.ps1 and the CI checkout use LF. Keep the old Phobos branch on old
    # engines and the one shared constant on newer engines (window + gate).
    $legacy = @'
if crate::rules::PHOBOS_ENABLED {
    "VERA20K [Phobos]"
} else {
    "VERA20K"
}
'@
    $legacyDual = $legacy.Replace('VERA20K [Phobos]', 'MO Dual [Phobos] (unofficial)').Replace('"VERA20K"', '"MO Dual (unofficial)"')
    $app = Convert-Field $app 'WINDOW_TITLE' '(?m)^pub const WINDOW_TITLE: &str = ([^;]+);$' `
        @($legacy, '"Mental Omega (vera20k)"') @($legacyDual, '"MO Dual (unofficial)"')
    $app = Convert-Field $app 'BUILD_STAMP' '(?m)^pub\(crate\) const BUILD_STAMP: &str = concat!\("([^"]*)", env!\("CARGO_PKG_VERSION"\)\);$' `
        'VERA20K ' 'MO Dual (modified) '

    $buildPath = (Resolve-Path -LiteralPath 'build.rs').Path
    $build = [IO.File]::ReadAllText($buildPath)
    foreach ($field in 'ProductName','FileDescription') {
        $dual = if ($field -ceq 'ProductName') { 'MO Dual' } else { 'MO Dual - unofficial modified build' }
        $build = Convert-Field $build $field ('(?m)^ +\.set\("' + $field + '", "([^"]+)"\)$') @('VERA20k','VERA20K') $dual
    }
    $upstream = 'github.com/YuriPlanet/vera20k'
    $downstream = 'github.com/aaokok/mo-dual-launcher'
    $build = Convert-Field $build 'source fallback' '(?m)^ +"(github\.com/[^"]+)"\.to_owned\(\)$' $upstream $downstream
    $build = Convert-Field $build 'commit source' '(?m)^ +format!\("(github\.com/[^"]+)/tree/\{commit\}"\)$' $upstream $downstream

    # Validate both source files before staging either.
    [IO.File]::WriteAllText($appPath, $app)
    [IO.File]::WriteAllText($buildPath, $build)
    git add -- src/app/mod.rs build.rs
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
