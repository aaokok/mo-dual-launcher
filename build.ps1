param(
    [Parameter(Mandatory)][string]$Engine,
    [string]$VeraProject = "$PSScriptRoot\..\vera20k-MO"
)
$ErrorActionPreference = 'Stop'
$vera = (Resolve-Path -LiteralPath $VeraProject).Path
$build = "$PSScriptRoot\release\dual"
$stage = "$build/files-$([guid]::NewGuid().ToString('N'))"
$zip = "$build/payload.zip"
$setup = "$build/MO336-Dual-Setup.exe"
$csc = "$env:WINDIR\Microsoft.NET\Framework64\v4.0.30319\csc.exe"
function Compile-Program($name, $out, $extra) {
    & $csc /nologo /codepage:65001 /optimize+ /platform:x64 /target:winexe "/out:$out" "/win32icon:$PSScriptRoot\assets\dual.ico" /r:System.IO.Compression.dll /r:Microsoft.CSharp.dll "$PSScriptRoot\Common.cs" "$PSScriptRoot\$name.cs" @extra
    if ($LASTEXITCODE) { throw "Compiler failed: $name" }
}
try {
    New-Item -ItemType Directory -Path "$stage\Rust\tools" -Force | Out-Null
    Copy-Item -LiteralPath $Engine -Destination "$stage\Rust\vera20k.exe"
    Copy-Item -LiteralPath "$PSScriptRoot\config.toml","$vera\LICENSE-GPL","$vera\LICENSES","$vera\LEGAL.md","$PSScriptRoot\NOTICE.txt" -Destination "$stage\Rust" -Recurse
    Copy-Item -LiteralPath "$PSScriptRoot\LICENSE" -Destination $stage
    Copy-Item -LiteralPath "$PSScriptRoot\使用说明.txt" -Destination $stage
    $dash = "$vera\tools\telemetry-dashboard"
    New-Item -ItemType Directory "$stage\Rust\tools\telemetry-dashboard" | Out-Null
    Copy-Item -Path "$dash\*.js","$dash\*.css","$dash\*.html","$dash\vendor" -Destination "$stage\Rust\tools\telemetry-dashboard" -Recurse
    Compile-Program Start "$stage\MOStart.exe"
    Compile-Program Bridge "$stage\Rust\MOBridge.exe"
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    if (Test-Path -LiteralPath $zip) { Remove-Item -LiteralPath $zip }
    [IO.Compression.ZipFile]::CreateFromDirectory($stage, $zip, 'Optimal', $false)
    Compile-Program Setup $setup @("/resource:$zip,payload")
} finally {
    if ((Test-Path -LiteralPath $stage) -and (Split-Path -Leaf $stage) -match '^files-[0-9a-f]{32}$' -and
        (Split-Path -Parent ([IO.Path]::GetFullPath($stage))) -eq [IO.Path]::GetFullPath($build)) {
        Remove-Item -LiteralPath $stage -Recurse
    }
}
Get-FileHash -LiteralPath $setup | Format-List
