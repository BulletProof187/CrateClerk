# Changelog

## Unreleased

### Internal / tooling
- Internal: version label in the window footer (muted bottom-right on the main window). Forever: `GetAddOnMetadata` global is missing — use `C_AddOns.GetAddOnMetadata` (pcall) with `ns.ADDON_VERSION` fallback kept in sync with TOC by `scripts/verify.ps1`. Not for CurseForge patch notes.

## 1.1.1

Released 2026-12-09.

### Features
- Addon list / AddOns UI icon via TOC `## IconTexture: Interface\AddOns\CrateClerk\media\Logo` pointing at new `CrateClerk/media/Logo.tga` (no extension in the path; Blizzard resolves `.tga`).
- Round minimap toggle button (`Boot.lua` `CreateMinimapButton` / `PlaceMinimapButton`): `CrateClerkMinimapButton` on `Minimap`, 32×32, strata `MEDIUM`, frame level above the minimap; logo texture masked with `TempPortraitAlphaMask` when `SetMask` exists; `MiniMap-TrackingBorder` ring overlay; zoom-button highlight; left-click calls `ns.Toggle()`; left-drag repositions on a circle (`radius = Minimap width/2 + 5`) via `OnUpdate` + `atan2`, persisting angle in `CrateClerkDB.minimapAngle` (default `220`); drag end sets `suppressClick` so the release does not toggle; created on `PLAYER_LOGIN`.

### Bug fixes
- **Stamp receipt** targeted the held empty crate with the lowest **Crates-tab** Each (`HeldCrateEach` fill payout math). It now uses Receipts-tab `ScoreReceipt` Each — `(empty + CheapestFavor×RECEIPT_FAVOR − RECEIPT_COIN) / RECEIPT_REP` — via `CheapestHeldCrate` (`Core.lua`), still limited to bags/reagent (`PlayerBagList`), excluding Receipts skips. Ascending Each with `OrderRows`-style `nameKey` ties (`ReceiptEachBefore`); first bag/slot kept on a self-tie. Tooltip: “best Receipts-tab Each.” Removed the Crates-fill helper.

### Internal / tooling
- `scripts/verify.ps1` required media list includes `media\Logo.tga`.

## 1.1.0

### Features
- Real itemID / questID keys for writs, skips, done marks, learned quests, tips, and scores (`Catalog.lua` `ns.WritKey` / `ns.writByItemID`; `Quests.lua`, `Core.lua`, `Window.lua`).
- Hardcoded verified Craftsman's Writ itemIDs for Leatherworking and Tailoring (formerly nil `staticID`s, including Wizardweave `264152`) in `Catalog.lua`.
- Crate auto hand-in by verified questIDs in `Handin.lua` (`91899`–`91902`, `91904`–`91907`, plus **Crate Return `93862`** for item **`262917` Notarized Shipping Container** after Stamp receipt); unknown matching crate quests learned into `CrateClerkDB.crateQuestIDs`; **Shipping Label `98247`/`98248` and writ turn-ins stay manual**.
- Plan tab **Get from bank** (`Planner.lua`): button left of Search all in TSM / Buy; sequential bank→bag withdraw (classic container APIs first, else `C_Container`) with lock waits; stops on `ERR_INV_FULL`, bank closed, or combat; summary when finished; mid-run plan refresh and full window refresh on settle; disabled with open-bank tooltip when the bank is closed.
- Centered **Get items from the bank** label spanning Buy / Estimate / Listed when a line is covered only from the bank.
- Background writ quest learning at login and on accept (`LearnWritQuestRange`, `OnQuestAccepted`); user range-scan slash removed.
- `/clerk scan` marks writs turned in today (former `/clerk check`). Old `/clerk scan <from> <to>` removed.
- Plan and buy: after an AH price check, a warning icon left of the inventory options divider when the scan rebuilt the list more than once, still shows short lots, or any line’s Listed total is ≥25% over Estimate (`Planner.lua`, `media/WarningSign.tga`). Tooltip tip: enter smaller favor/rep goals for more predictable shopping (keeps “availablility” spelling).

### Changes
- **Buy items for writs** includes any owned writ item in bags (even if already turned in today), not only `status == "ready"` (`Planner.lua` `BuyReadyWrits`).
- TSM shopping list resolves live item names at the fill boundary and skips unresolved `item:ID` labels (`Search.lua`).
- Writ/crate UI names via `ItemLabel` with load requests (`Core.lua`, `Window.lua`).
- Help, `TESTING.md`, and `scripts/verify.ps1`: command list is `scan` only (no `check`).
- Clearer UI wording (`Window.lua`, `Planner.lua`, `NativeScan.lua`):
  - Status `Book: TSM …` / `Book: Auctionator scan` → `Price source: TSM …` / `Price source: Auctionator scan`
  - Options note `…is the price book while TSM is off.` → `…is the price source while TSM is off.`
  - Plan note `Using saved price book.` → `Using saved price source.`
  - Chat `…are not the price book.` → `…are not the price source.`
  - Buy items for writs tooltip `List materials for every…` → `Show materials for every…`
  - Plan note (Auctionator/native only; omitted under TSM): `Open the AH and press the button again for live price check.`
  - Unified Shift/Ctrl-click tooltips (see below).
- Unified row Shift/Ctrl-click across Crates, Writs, Receipts, and Plan (`Window.lua`, `Planner.lua`, `Search.lua`):
  - Auctionator / native: Shift = primary (writ / crate / Plan line); Ctrl = related (materials / cheapest fill / receipt). Focused chat → link; else AH open → Forever insert-link / search; else open chat.
  - TSM: Shift = Shopping for primary + related (`ShoppingNames`), or link primary in chat if chat is focused; Ctrl = link related in chat only (`LinkItemInChat`). Plan has Shift only (Shopping for that line, or chat link if focused); no Ctrl tip.
  - Plan **Search all in TSM** still fills Shopping for the whole buy list.

### Bug fixes
- Buy items for writs produced an empty plan when a second writ copy was held after today's turn-in (ready-only gate).
- Writ/crate labels could stay on fallbacks; `ItemLabel` now requests load; `GET_ITEM_INFO_RECEIVED` refreshes for catalog writ/crate IDs.
- Skip / done / learned keyed by title could desync once real IDs existed — now itemID-keyed (with migration).
- Full-window bag refresh no longer fights mid-run bank withdraw (`Boot.lua` respects `ns.BankMoveActive`).
- AH Shift/Ctrl search when the auction house is open: use Forever's `ChatEdit_InsertLink` feed first (not only `SendSearchQuery`), then the AH search box / query APIs; ignore non-chat focused edits.
- TSM row Shift/Ctrl restored: Shopping for writ/crate + related (chat-focused Shift links primary only); Ctrl links related in chat only.
- Stamp receipt (and Fill crate bag scans) ignored crates in the reagent bag: player bag walks stopped at `NUM_BAG_SLOTS` (0–4). Now include the reagent bag index (`NUM_REAGENTBAG_SLOTS` / `Enum.BagIndex.ReagentBag` / probe), dual-path guarded container reads, and bank-bag indexing that skips the reagent slot so secure stamp/fill targets the right bag/slot.
- Notarized Shipping Container hand-in (`Crate Return` / quest `93862`, item `262917`) could be skipped when gossip listed it as an incomplete active quest, or starved behind other crate gossip options. Auto hand-in now selects Crate Return even when not yet `isComplete`, prefers it when a notarized container is in bags, and Options wording names sealed crates and notarized containers.
- Stamp receipt picked by lowest empty-crate AH price (and treated missing prices as 0). It now picks the held crate with the lowest Crates-tab **Each** (same `PriceOf` / fill / payout math); ties break on lower empty price; unpriced Each only as fallback. Tooltip notes it stamps the best value crate.
- Get from bank threw `attempt to call a nil value` / then appeared to do nothing: `Status` was used before assignment, and a later `local function Status` shadowed the forward declare (left it nil). Assign `Status = function...`, route withdraw UI text through `SetStatus`, and pcall-wrap withdraw steps.
- Get from bank was slow and could say Still short after a successful pull: settle waits were inverted (waited for a clear cursor before placing), and the summary ran before bag counts updated. Wait for cursor held then clear, defer the summary, and judge Still short from bags only.

### Migration
- One-shot `MigrateIdKeys` on load (`Boot.lua`): maps legacy title keys in `skip.writs`, `done[*]`, and string `learned` values to writ itemIDs; sets `CrateClerkDB.idKeys = 1`.
- New SavedVariables table: `CrateClerkDB.crateQuestIDs`.

### Internal / tooling
- Version-notes rule: CurseForge may collapse x/y fixes to `Various bug fixes` in plain end-user language; `CHANGELOG.md` and GitHub keep full technical lists (`.cursor/rules/version-naming.mdc`, README, UPLOAD-CHECKLIST).
- `release.yml`: CurseForge metadata from `docs/curseforge/CHANGELOG-x.y.z.txt`; GitHub Release body from the matching `CHANGELOG.md` section.

## 1.0.0

- First release of the CrateClerk supply desk.
- Crates, Writs, Receipts, and Plan and buy tabs, with Skip ticks, Clear skips, and column sorting.
- Live name filter above Crates, Writs, and Receipts (`Filter by name or related items`).
- Active bottom tab uses a lighter face, gold label, and thicker gold underline.
- Plan and buy: scrollable steps, overflow scrollbars, AH-open price refresh, and bank stock in Have as N* / bags+bank*.
- Writ rows show short, ready, and turned-in-today. Alt-click marks a writ turned in today. The Writs footer shows `Ready: +N rep`.
- Shift-click fills the TSM Shopping search box. Prices use TSM first, then Auctionator, then a saved native AH scan.
- Fill crate and Stamp receipt buttons, crate hand-in, and Plan and buy (TSM Shopping / confirm Buy window).
- Buy ready writs (+dupes) for owned yellow writs. Native AH scan button when TSM and Auctionator are off.
- Options scale slider for the window. Saved variables: `CrateClerkDB`.
- Slash commands: `/clerk` (`/crateclerk`) — best, source, reward, scan, debug, tsmdebug, tsmbox.

