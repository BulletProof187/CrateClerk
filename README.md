# CrateClerk

Supply desk for **WoW: Forever** (Interface `16001`). Ranks Waylaid Crate fills, Craftsman's Writs, and Forged Delivery Receipts, and keeps a **Plan and buy** list for the auction house.

Open with `/clerk` or `/crateclerk`.

## Prices

1. **TradeSkillMaster** when loaded  
2. Else **Auctionator**’s latest scan  
3. Else a **CrateClerk AH scan** saved in `CrateClerkDB` (TSM or Auctionator recommended)

## Features

- Tabs: Crates, Writs, Receipts, Plan and buy, Recipes  
- Live filter on Crates / Writs / Receipts; Writs **Show completed writs** (Craftsman's Writs are one-time)  
- Skip ticks and Clear skips  
- Shift/Ctrl-click rows → AH/chat under Auctionator/native; under TSM, Shift fills Shopping (primary + related) or links primary in chat, Ctrl links related in chat; Plan Shift only; **Search all in TSM** for the full buy list  
- Fill crate and Stamp receipt; optional crate hand-in  
- Plan and buy toward Favor or reputation goals (skips finished writs; one hand-in per unfinished title)  
- Item tips/tints for materials still needed by unfinished writs; `/clerk news` for significant-update notes  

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

## Credits

Optional integrations (listed in `## OptionalDeps`; CrateClerk runs without them):

- **TradeSkillMaster** by Sapu94 / TradeSkillMaster LLC — [CurseForge](https://www.curseforge.com/wow/addons/tradeskill-master), [tradeskillmaster.com](https://tradeskillmaster.com/). Used for custom-price lookups through TSM’s public API, and for filling the TSM Shopping search box (Plan **Search all in TSM**, and row Shift-click when TSM is the price source). Does not import or create TSM groups. The TSM name is a trademark of TradeSkillMaster LLC.
- **Auctionator** by plusmouse — [CurseForge](https://www.curseforge.com/wow/addons/auctionator), [plusmouse.com/auctionator](https://plusmouse.com/auctionator/). Used for auction prices from Auctionator’s latest scan through its public API when TSM is not loaded.

CrateClerk is not affiliated with or endorsed by TradeSkillMaster LLC, Sapu94, or plusmouse.

Built with AI assistance.
