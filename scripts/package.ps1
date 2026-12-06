# Build CrateClerk-1.0.0.zip with root folder CrateClerk/ only.
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$addon = Join-Path $root "CrateClerk"
$dist = Join-Path $root "dist"
$zipName = "CrateClerk-1.0.0.zip"
$zipPath = Join-Path $dist $zipName
$stage = Join-Path $env:TEMP ("CrateClerk-pack-" + [guid]::NewGuid().ToString("N"))

if (-not (Test-Path $addon)) { throw "Missing addon folder: $addon" }

& (Join-Path $root "scripts\verify.ps1")
if ($LASTEXITCODE -ne 0) { throw "verify.ps1 failed" }

New-Item -ItemType Directory -Path $dist -Force | Out-Null
if (Test-Path $zipPath) { Remove-Item $zipPath -Force }
New-Item -ItemType Directory -Path $stage | Out-Null
try {
    Copy-Item -Path $addon -Destination (Join-Path $stage "CrateClerk") -Recurse -Force
    Compress-Archive -Path (Join-Path $stage "CrateClerk") -DestinationPath $zipPath -Force
} finally {
    Remove-Item $stage -Recurse -Force -ErrorAction SilentlyContinue
}

Add-Type -AssemblyName System.IO.Compression.FileSystem
$archive = [System.IO.Compression.ZipFile]::OpenRead($zipPath)
try {
    $entries = @($archive.Entries | ForEach-Object { $_.FullName.Replace("\", "/") })
} finally {
    $archive.Dispose()
}

$bad = $entries | Where-Object { $_ -notmatch '^CrateClerk(/|$)' }
if ($bad.Count -gt 0) {
    throw "Zip must contain only CrateClerk/ root. Bad entries: $($bad -join ', ')"
}
if (-not ($entries | Where-Object { $_ -eq "CrateClerk/CrateClerk.toc" -or $_ -eq "CrateClerk/CrateClerk.toc/" })) {
    # toc is a file
    if (-not ($entries | Where-Object { $_ -eq "CrateClerk/CrateClerk.toc" })) {
        throw "Zip missing CrateClerk/CrateClerk.toc"
    }
}

Write-Host "Built $zipPath ($([math]::Round((Get-Item $zipPath).Length / 1KB, 1)) KB)"
Write-Host "Root entries sample:"
$entries | Select-Object -First 15 | ForEach-Object { Write-Host "  $_" }
