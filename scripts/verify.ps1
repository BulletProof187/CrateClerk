# Static checks for CrateClerk (local quality; not a publish gate).
$ErrorActionPreference = "Stop"
$root = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
$addon = Join-Path $root "CrateClerk"
$failures = @()

function Fail([string]$msg) { $script:failures += $msg; Write-Host "FAIL: $msg" -ForegroundColor Red }
function Ok([string]$msg) { Write-Host "OK:   $msg" -ForegroundColor Green }

$tocPath = Join-Path $addon "CrateClerk.toc"
$required = @(
    "CrateClerk.toc", "Catalog.lua", "RecipeCatalog.lua", "Core.lua", "Quests.lua", "Search.lua",
    "NativeScan.lua", "Tips.lua", "Splash.lua", "Window.lua", "Handin.lua",
    "Planner.lua", "Recipes.lua", "Boot.lua", "Readme.txt", "media\Border.tga",
    "media\HiredWarn.tga", "media\Logo.tga"
)

foreach ($name in $required) {
    $path = Join-Path $addon $name
    if (-not (Test-Path $path)) { Fail "Missing file: $name" } else { Ok "Present $name" }
}

if (-not (Test-Path $tocPath)) {
    Write-Host "`n$($failures.Count) check(s) failed." -ForegroundColor Red
    exit 1
}

$toc = Get-Content -Raw $tocPath
if ($toc -notmatch '(?m)^## Interface:\s*16001\s*$') { Fail "TOC Interface must be 16001" } else { Ok "Interface 16001" }
if ($toc -match '(?m)^## Dependencies:\s*RubiCrates\s*$') { Fail "TOC must not depend on RubiCrates" } else { Ok "No RubiCrates dependency" }
if ($toc -notmatch '(?m)^## SavedVariables:\s*CrateClerkDB\s*$') { Fail "TOC SavedVariables must be CrateClerkDB" } else { Ok "SavedVariables CrateClerkDB" }
if ($toc -notmatch 'TradeSkillMaster') { Fail "TOC must list TradeSkillMaster as optional" } else { Ok "OptionalDeps includes TradeSkillMaster" }
if ($toc -notmatch 'Auctionator') { Fail "TOC must list Auctionator as optional" } else { Ok "OptionalDeps includes Auctionator" }

if ($toc -match '(?m)^## Version:\s*(\S+)\s*$') {
    $tocVersion = $Matches[1]
    Ok "TOC Version $tocVersion"
    $corePath = Join-Path $addon "Core.lua"
    $core = Get-Content -Raw $corePath
    if ($core -match '(?m)ns\.ADDON_VERSION\s*=\s*"([^"]+)"') {
        $luaVersion = $Matches[1]
        if ($luaVersion -eq $tocVersion) {
            Ok "ns.ADDON_VERSION matches TOC ($luaVersion)"
        } else {
            Fail "ns.ADDON_VERSION ($luaVersion) must match TOC ## Version ($tocVersion)"
        }
    } else {
        Fail "Core.lua missing ns.ADDON_VERSION string"
    }
} else {
    Fail "TOC missing ## Version"
}

$luaFiles = Get-ChildItem $addon -Filter *.lua
foreach ($lf in $luaFiles) {
    $prevEap = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    try {
        $parseOut = & npx --yes luaparse $lf.FullName 2>&1 | Out-String
        $parseExit = $LASTEXITCODE
    } finally {
        $ErrorActionPreference = $prevEap
    }
    if ($parseExit -ne 0) {
        Fail "Lua parse $($lf.Name): $parseOut"
    } else {
        Ok "Lua parse $($lf.Name)"
    }
}

$splashPath = Join-Path $addon "Splash.lua"
$splashRaw = Get-Content -Raw $splashPath
if ($splashRaw -match '(?s)local function LayoutSplashFooter\(.*?\)\s*.*?LayoutBody\(panel\)') {
    $layoutBodyIdx = $splashRaw.IndexOf('local function LayoutBody(')
    $layoutFooterIdx = $splashRaw.IndexOf('local function LayoutSplashFooter(')
    if ($layoutBodyIdx -lt 0 -or $layoutFooterIdx -lt 0 -or $layoutBodyIdx -gt $layoutFooterIdx) {
        Fail "Splash.lua: LayoutBody must be declared before LayoutSplashFooter (Lua 5.1 local scope)"
    } else {
        Ok "Splash.lua LayoutBody before LayoutSplashFooter"
    }
}

$lua = ($luaFiles | ForEach-Object { Get-Content -Raw $_.FullName }) -join "`n"
if ($lua -match 'RubiCratesNS') { Fail "Lua must not read RubiCratesNS" } else { Ok "No RubiCratesNS" }
if ($lua -match 'RubiCratesDB') { Fail "Lua must not write RubiCratesDB" } else { Ok "No RubiCratesDB" }
if ($lua -notmatch 'CrateClerkDB') { Fail "Lua must reference CrateClerkDB" } else { Ok "Uses CrateClerkDB" }
if ($lua -notmatch 'SLASH_CRATECLERK1\s*=\s*"/clerk"') { Fail "Missing /clerk" } else { Ok "/clerk registered" }
if ($lua -notmatch 'SLASH_CRATECLERK2\s*=\s*"/crateclerk"') { Fail "Missing /crateclerk" } else { Ok "/crateclerk registered" }

foreach ($cmd in @("best", "source", "reward", "scan", "news", "debug", "tsmdebug", "tsmbox", "diplomat")) {
    if ($lua -notmatch [regex]::Escape($cmd)) { Fail "Command path missing: $cmd" } else { Ok "Command path: $cmd" }
}

foreach ($feature in @(
    "Clear skips",
    "IsSkipped",
    "Ready: +",
    "RunShopping",
    "Fill crate",
    "Stamp receipt"
)) {
    if ($lua -notmatch [regex]::Escape($feature)) { Fail "Feature marker missing: $feature" } else { Ok "Feature marker: $feature" }
}

$corePath = Join-Path $addon "Core.lua"
$coreRaw = Get-Content -Raw $corePath
$slotMatch = [regex]::Match($coreRaw, '(?m)^local function SlotItem\(')
$walkMatch = [regex]::Match($coreRaw, '(?m)^local function CountInContainers\(')
if (-not $slotMatch.Success -or -not $walkMatch.Success) {
    Fail "Core.lua missing SlotItem or CountInContainers"
} elseif ($walkMatch.Index -lt $slotMatch.Index) {
    Fail "Core.lua CountInContainers is declared before SlotItem (breaks container walk at load)"
} else {
    Ok "Core.lua SlotItem before CountInContainers"
}

if ($failures.Count -gt 0) {
    Write-Host "`n$($failures.Count) check(s) failed." -ForegroundColor Red
    exit 1
}
Write-Host "`nAll verify checks passed." -ForegroundColor Green
exit 0
