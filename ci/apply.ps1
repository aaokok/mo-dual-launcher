# Apply only to a fresh checkout. If a patch fails, the original tree stays intact.
param([Parameter(Mandatory)][string]$EngineRoot)
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true
$patches = '001-hud-telemetry.patch','002-telemetry-stability.patch','003-launcher-display.patch' |
    ForEach-Object { (Resolve-Path -LiteralPath "$PSScriptRoot/../patches/$_").Path }
Push-Location -LiteralPath $EngineRoot
try {
    if (git status --porcelain --untracked-files=normal) { throw 'Expected a clean VERA20K checkout.' }
    if ($LASTEXITCODE) { throw 'git status failed' }
    # Verify the complete series in a disposable index first. Both 001 and 002 edit telemetry_capture.rs.
    $index = Join-Path ([IO.Path]::GetTempPath()) ("mo-index-" + [guid]::NewGuid().ToString('N'))
    $old = $env:GIT_INDEX_FILE
    try {
        $env:GIT_INDEX_FILE = $index
        git read-tree HEAD
        foreach ($file in $patches) {
            Write-Host "Checking $(Split-Path $file -Leaf)"
            git apply --cached --whitespace=error $file
            if ($LASTEXITCODE) { throw "Patch conflict: $file" }
        }
        $expected = git write-tree
    } finally {
        $env:GIT_INDEX_FILE = $old
        if (Test-Path -LiteralPath $index) { Remove-Item -LiteralPath $index }
    }
    foreach ($file in $patches) {
        git apply --index --whitespace=error $file
        if ($LASTEXITCODE) { throw "Cannot apply $file" }
    }
    git diff --cached --check
    if ($LASTEXITCODE -or (git write-tree) -ne $expected) { throw 'Patched tree verification failed' }
    Write-Host "Patched tree: $expected"
} finally { Pop-Location }
