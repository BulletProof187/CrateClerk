# CrateClerk

Supply desk for **WoW: Forever** (Interface `16001`). Ranks Waylaid Crate fills, Craftsman's Writs, and Forged Delivery Receipts, and keeps a **Plan and buy** list for the auction house.

Open with `/clerk` or `/crateclerk`.

## Prices

1. **TradeSkillMaster** when loaded  
2. Else **Auctionator**’s latest scan  
3. Else a **CrateClerk AH scan** saved in `CrateClerkDB` (TSM or Auctionator recommended)

## Features

- Tabs: Crates, Writs, Receipts, Plan and buy  
- Live filter on Crates / Writs / Receipts  
- Skip ticks and Clear skips  
- Shift/Ctrl-click rows → AH/chat under Auctionator/native; under TSM, Shift fills Shopping (primary + related) or links primary in chat, Ctrl links related in chat; Plan Shift only; **Search all in TSM** for the full buy list  

- Fill crate and Stamp receipt; optional crate hand-in  
- Plan and buy toward Favor or reputation goals  

License: **MIT**. Optional: TradeSkillMaster, Auctionator.

Addon folder for the client: `CrateClerk/`.

## Releasing

Versioning is `x.y.z` (**z** = bug fix, **y** = minor/features, **x** = major). See `.cursor/rules/version-naming.mdc`.

Notes are split: `CHANGELOG.md` (and the GitHub Release) always list every bug fix and may stay technical. CurseForge `docs/curseforge/CHANGELOG-x.y.z.txt` is plain end-user language (no IDs, APIs, SavedVariables, or file/function names); on **x/y** it shortens fixes to one line `Various bug fixes` when any exist (omit if none); **z** lists each fix on CurseForge too, still in plain language.

1. Bump `## Version` in `CrateClerk/CrateClerk.toc` **and** bump `ns.ADDON_VERSION` in `CrateClerk/Core.lua` to the same string (`scripts/verify.ps1` fails if they differ). The footer version is internal — do not mention it in CurseForge notes.
2. Update `CHANGELOG.md` (full notes) and add `docs/curseforge/CHANGELOG-x.y.z.txt` (CF style above).
3. Commit and push to `main`.
4. Tag and push: `git tag vX.Y.Z && git push origin vX.Y.Z`.
5. GitHub Actions (`.github/workflows/release.yml`) zips `CrateClerk/`, uploads to CurseForge project `1856969` with the CF changelog file, and creates a GitHub Release whose body is the matching `CHANGELOG.md` section.

Requires the repo secret `CF_API_KEY`. Leave CurseForge **Automatic Packaging** on **No automatic packaging**.
