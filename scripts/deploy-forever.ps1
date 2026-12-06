# Copy CrateClerk into the local WoW Forever AddOns folder.
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$src = Join-Path $root "CrateClerk"
$dst = "F:\Battle.net\World of Warcraft\_forever_\Interface\AddOns\CrateClerk"
if (-not (Test-Path $src)) { throw "Missing addon folder: $src" }
if (-not (Test-Path $dst)) { New-Item -ItemType Directory -Path $dst | Out-Null }
Copy-Item -Path (Join-Path $src "*") -Destination $dst -Recurse -Force
Write-Host "Deployed to $dst"
Get-ChildItem $dst -Recurse | Format-Table FullName, Length, LastWriteTime -AutoSize
