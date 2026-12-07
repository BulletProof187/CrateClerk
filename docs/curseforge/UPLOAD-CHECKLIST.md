# CurseForge upload checklist — CrateClerk 1.0.0

You create the project and upload in the CurseForge author dashboard. Paste Gate 2 copy as-is (do not “fix” typos).

## Project

| Field | Value |
|-------|--------|
| Name | **CrateClerk** (new project) |
| License | **MIT** |
| Game | World of Warcraft → Forever / **1.60.1** |
| Main category | **Auction & Economy** |
| Additional | **Quests & Leveling** (if offered) |
| Experimental | **Off** |
| Source | https://github.com/BulletProof187/CrateClerk |
| Issues | https://github.com/BulletProof187/CrateClerk/issues |

## Assets (local)

| Asset | Path |
|-------|------|
| Logo (400×400) | `C:\Users\Makar\dev\CrateClerk\docs\curseforge\logo.png` |
| Zip | `C:\Users\Makar\dev\CrateClerk\dist\CrateClerk-1.0.0.zip` |
| Changelog paste | `C:\Users\Makar\dev\CrateClerk\docs\curseforge\CHANGELOG-1.0.0.txt` |
| GitHub release | https://github.com/BulletProof187/CrateClerk/releases/tag/v1.0.0 |

## Summary (locked — paste exactly)

```
Evaluate the gold efficiency of Forever supply crates, Craftsman's Writs, and delivery receipts. Optimizes the buy list for TSM, Auctionator, or the native auction house for cheapest favor and rep.
```

## Description (locked — paste exactly)

```
CrateClerk helps you spend less gold and effort on Forever tade supply turn-ins.

It evaluates the best gold per favor or rep in Waylaid Crates, Craftsman's Writs, and Forged Delivery Receipts using the auction house price data.

/clerk or /crateclerk

Highly recommended other addons to unlock full fonctionality:
either TradeSkillMaster or Auctionator.

What you get
- Sortable tabs with Crates, Writs and Receipts including best value
- Skip rows you do not want to include in calculation
- Shift-click a row to send that shopping list into TSM Shopping
- Buttons to fill a crate or stamp a receipt from items in your bags
- A Plan and buy tab that builds an optimized shopping list toward a Favor or reputation goal
- Under TSM: search Shopping with exact items and quantities, and optionally restock from bank and guildbank
- Under Auctionator or the native auction house: a Buy window with on-hand counts and a live outlay, buying one line at a time
- Buy missing items for owned writs, with an option to include duplicate writ copies for next days hand-ins

License: MIT
```

## File upload (1.0.0 — manual, done)

1. Upload `CrateClerk-1.0.0.zip` (root folder must be `CrateClerk/` only).
2. Game version: Forever **1.60.1** / Interface **16001**.
3. Release type: **Release**.
4. Paste changelog from `CHANGELOG-1.0.0.txt`.
5. Add screenshots you take in-game.

## Later releases (GitHub Actions)

Automatic Packaging on CurseForge stays **No automatic packaging**. Uploads go through the API via `.github/workflows/release.yml`.

1. Bump TOC `## Version` (`z` bug fix / `y` minor / `x` major).
2. Add `docs/curseforge/CHANGELOG-x.y.z.txt` and update `CHANGELOG.md`.
3. Commit + push `main`, then `git tag vX.Y.Z && git push origin vX.Y.Z`.
4. Confirm the Actions run and a new file on https://www.curseforge.com/wow/addons/crateclerk.
