# Offline bisect notes for empty sheet tables (Dec 2026). Deploy each tip with deploy-forever.ps1; test in game.
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
Push-Location $root
$branches = @(
    @{ Name = "cursor/ah-abbreviation-5395"; Introduces = "AH text only; CountItem still GetItemCount" },
    @{ Name = "cursor/ignore-slotted-bags"; Introduces = "cef23da: container walk CountInContainers (was before SlotItem in file)" },
    @{ Name = "cursor/ui-gold-titles-footer-5395"; Introduces = "Options/splash title fonts; button template fonts" },
    @{ Name = "cursor/plan-toolbar-layout-c-5395"; Introduces = "Plan layout C segmented bar + list anchor tweaks" }
)
foreach ($b in $branches) {
    $sha = git rev-parse $b.Name 2>$null
    if (-not $sha) { Write-Host "MISSING branch $($b.Name)"; continue }
    Write-Host ("{0}  {1}  {2}" -f $sha.Substring(0, 7), $b.Name, $b.Introduces)
}
Pop-Location