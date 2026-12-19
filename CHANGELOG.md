# Changelog

## 2.2.0

### Features
- New **Recipes** tab (`Recipes.lua`, `RecipeCatalog.lua`) lists Merchant's Favor vendor recipes by profession. The table shows skill, recipe, level, slot, armor or weapon type, and Merchant's Favor price, grouped by required standing. Both factions' exclusive items stay on the list, marked **Alliance only** or **Horde only**. Filters narrow skill, name, level, slot, type, and Merchant's Favor price. **Clear filters** resets them. The footer shows **Total Merchant's Favor:** and the amount currently held.
- Plan Reputation and Profit: square checkboxes **Force owned writs** and **Ignore owned writs** (`CrateClerkDB.planForceOwnedWrits` / `planIgnoreOwnedWrits`, both default off, mutually exclusive) on the Include writs line. Reputation puts them in front of Include writs; Profit shows them alone. Force prefers unfinished owned writs until the Reputation aim is met. Ignore leaves those writs off and fills the aim or budget without them. Neither checked keeps the mode pick; owned writs appear only when that pick includes them. If either owned-writ box is on, **Include writs** stays on.
- Profit mode: checkbox **Don't top up** (`CrateClerkDB.planSkipMinorGains`, default off). When checked, the two extra budget-fill scans (`BUDGET_FILL_SCANS`) are skipped, so the list stays on the first scan.
- Options **Show rank** (`CrateClerkDB.tipRank`, default on) adds a competition rank on crate and writ tooltips. Crates rank by Per favor; writs rank by Cost per rep. Lowest cost is 1st. Skip-ticked rows stay out of the pool. The rank uses item-quality colors in six bands (`ns.RankSuffix` / `ns.WithRank`).
- On the Writs tab, an unfinished writ that is in the bank and not in bags is tinted purple. The legend adds **Writ in bank**. The bank walk is empty while the banker is closed, so open the bank to update this. Completed writs stay green.
- Owned counts walk bag and bank grids only (`CountInContainers`). Equipped bags, bank-tab bags, and worn writ gear stay out of Have, ledgers, and shopping. Bank stock walks character bank tabs 6–14 (`ns.BankBagList`). `/clerk slotted` lists equipped bags, bank bags, and worn writ catalog gear.
- Soulbound writ delivery stacks stay out of bag and bank walks, Writs Items, Plan Have, bag tints, and Restock pulls (`ns.ContainerSlotBound`, `SkipBoundDelivery`). A missing or secret `isBound` flag still counts the stack. Those copies cannot be handed in.
- Sealed writ **Expected value** keeps finished writs in the mean (`ns.SealedWritExpected`). A finished writ counts as the writ paper's auction price and 0 reputation. Unfinished writs still use ScoreWrit net and that rank's writ reputation. Skip-ticked writs stay out.
- After a Plan scan, a list that already has a writ paper or its material also gets the missing other side (`Planner.lua` `AddMissingCounterparts`). Finished and skipped writs stay out. Owned incomplete writs are pulled in after the scan only in Owned writs mode. Reputation and Profit Force add owned writs during Build list, and only until the aim or budget is met. Ignore leaves owned writs off even when a shared material is listed.

### Changes
- User-visible addon text says **AH** instead of auction house (UI, chat, tooltips, Readme). Historical CurseForge notes stay as shipped. The 2.1.0 in-game splash bullet now says AH.
- Options section headers use gold `GameFontNormal` color. Footer and Plan buttons keep the default 22px template fonts. The crate hand-in button is 22px tall.
- Plan keeps the 2.1 circular Favor / Reputation / Profit / Owned writs radios. Toolbar rows from the later layout stay.
- Recipes filters, columns, and footer were restyled after the tab landed (range fields, Slot/Type dropdowns with select all, held Favor on the bottom footer).
- News window tab **2.2.0** (`Splash.lua`). Bullets match `docs/curseforge/CHANGELOG-2.2.0.txt` and do not repeat the version. This is an x.y release, so the splash shows again when `splashHideUntil` is still `2.1`.

### Bug fixes
- `CountInContainers` is declared after `SlotItem` (`Core.lua`). Lua 5.1 treated the earlier walk as a nil global and bag counts failed at load. `verify.ps1` guards that order.
- `ns.CountItem` wraps the bag walk in `pcall` and no longer falls back to `GetItemCount`, which counts the equipped bag and worn gear.
- Sheet row refresh is wrapped so one bad row does not stop Crates, Writs, or Receipts (`Window.lua`).
- Plan mode radios no longer re-enter Sync while a mode change is applying (`Planner.lua` `syncing`).
- Plan list holder height uses the panel height so the last rows stay on screen.
- Plan Favor no longer adds writ papers or writ delivery items after the scan (`AddMissingCounterparts` skips `kind == "favor"`). Writs give no Favor; crate fillings can share itemIDs with writ deliveries.
- Plan Favor: if the chosen crate or its filling is missing from the AH or listed short, the remainder is filled with the next best crate and that crate's fillings (`FavorListed` / `FavorFillShort` / `AddFavor`).
- Plan **Ignore bank** now counts bank stock in Reputation and Profit room checks for every price book, matching Have / Buy (`Planner.lua` `Owned`).
- **Restock** now raises Search all in TSM quantities by the bank pull (`Search.lua` `PlanShoppingList`).
- **Force owned writs** stops adding owned writs once the Reputation aim is met, then fills any remainder the usual way.
- Checking **Force owned writs** or **Ignore owned writs** turns **Include writs** on, and Include writs cannot be cleared until both of those boxes are off.
- A Plan tint that colored writ rows purple when the writ was only in the bank was reverted. Purple stays on the Writs tab only.

### Internal / tooling
- TOC loads `RecipeCatalog.lua` and `Recipes.lua`. `verify.ps1` requires those files and the SlotItem / CountInContainers order.
- `scripts/bisect-table-populate.ps1` helps bisect sheet table population.
- Version `2.2.0` in TOC `## Version` and `ns.ADDON_VERSION`.
- Tag `v2.2.0`: GitHub Release uses this section; CurseForge `docs/curseforge/CHANGELOG-2.2.0.txt` (`releaseType` `release`).

## 2.1.0

### Features
- Plan and Buy **Owned writs** is a fourth mode (`Planner.lua` radio, `CrateClerkDB.goalKind` = `"owned"`), not the old **Buy items for owned writs** button. It still builds materials for each unfinished owned writ once. The hover title matches. Readme uses the same name.
- After a scan finishes, a list that already has a writ paper, its material, or an owned incomplete writ also gets the missing other side (`Planner.lua` `AddMissingCounterparts`). Finished and skipped writs stay out.
- With the auction house closed, Plan and Buy shows **Estimate net profit** / **Estimate net loss** from the Estimate column (`Planner.lua` `EstimateNet`, coin minus each part's `line.unit`). RoI uses that same cost. A live scan with the auction house open still shows **Real net**. Real net and Listed now are not filled from saved prices while the auction house is closed.

### Changes
- The main window is the stock inset frame (`Window.lua` `BasicFrameTemplateWithInset`). Bottom tabs are `CharacterFrameTabButtonTemplate` (else `PanelTabButtonTemplate`), 108×32, tucked 2px under the frame, overlapping by 16px.
- Titles and column headers stay gold (`GameFontNormal` / `GameFontNormalSmall`). Footer buttons are 22px tall again.
- The Skip column header is blank on Crates, Writs, and Receipts. The version label sits on the status line at the bottom left (`v` plus TOC version) instead of a scaled label at the bottom right.
- Prices and counts use `NumberFontNormalRight` on the sheets and on Plan rows (`Window.lua`, `Planner.lua`).
- Profit and loss coloring stays on the gold, silver, and copper digits. Each g/s/c letter keeps its coin color, then the profit color opens again so a `|r` does not drop the tint (`Core.lua` `ns.Coins`).
- Plan modes (Favor, Reputation, Profit, Owned writs) sit on their own line. **Real net** is above **Estimate**. A buy price more than 25% above the row estimate prints `(above the estimate)` on its own line. Plan totals line up with the button row.
- **Everything profitable** is labeled **Profit**.
- The news window uses the same stock inset frame. Version tabs hang from the bottom (`Splash.lua`, 84×32, tuck 2px, overlap 16px). **Show minor patches** is in the footer, on the row with Close. **2.1.0** is the newest tab and, with **2.0.0**, stays visible without that checkbox. Older z tabs (2.0.3, 2.0.2, 2.0.1) still need it. Bullets match `docs/curseforge/CHANGELOG-2.1.0.txt` and do not repeat the version.

### Bug fixes
- `/clerk news` and the splash did nothing after footer relayout (`Splash.lua`): `LayoutSplashFooter` called `LayoutBody` before the local was declared (Lua 5.1 resolves that to a nil global). `LayoutBody` is defined above `LayoutSplashFooter`; `verify.ps1` guards declaration order.
- Saved native auction prices expire after one day (`NativeScan.lua` `NATIVE_PRICE_AGE`). `CrateClerkDB.nativePrices` stores `{ copper, at }`. An old bare number is rewritten from `nativeScanAt`. Expired prices are ignored, so a later scan can store a higher price. An item this scan did not see is left until its stamp is older than a day.
- The native full-scan cooldown starts when the replicate dump arrives (`REPLICATE_ITEM_LIST_UPDATE` sets `nativeReplicateAt`), not when the request is sent. A timeout or a failed call does not lock replicate for 15 minutes.

### Internal / tooling
- Removed unused `ns.NOTARIZED_LABEL`, `ns.DB`, `ns.WritQuestInLog`, `ns.TradeQuestID`, and `ns.IsHighValueWrit`. Bag sparkle still reads the saved sparkle settings. Dropped leftover Plan `steps` strings the 2.0.3 window already did not show. Dropped unused `nativeScanDone`.
- Version `2.1.0` in TOC `## Version` and `ns.ADDON_VERSION`.
- News window tab **2.1.0** (`Splash.lua`). This is an x.y release, so the splash shows again when `splashHideUntil` is still `2.0`.
- Tag `v2.1.0`: GitHub Release uses this section; CurseForge `docs/curseforge/CHANGELOG-2.1.0.txt` (`releaseType` `release`).


## 2.0.3

Released 2026-12-12.

### Features
- Writ hand-in coin is the typical pouch, not the "up to" cap (`Catalog.lua` `ns.WRIT_COIN`: Journeyman 6720 / 67s20c, Expert 19590 / 1g95s90c, Artisan 44175 / 4g41s75c). Every sheet, tip, and Plan net reads it through `ns.WritCoin(rank)` into `ScoreWrit`'s `row.coin`. Writ orders no longer store their own `coin` copy.
- Ranked sealed writs show **Expected value** on the item tooltip (`Tips.lua` `AddSealedWritExpectedTip`, same CrateClerk block and Show net reward gate as an opened writ's Net reward). Journeyman 262888, Expert 262889, Artisan 262890. Reputation is that rank's fixed writ rep (`ns.WRIT_REP` through `ns.RepOf`). Money is the mean `ScoreWrit` net (coin − writ − materials) of every non-skipped writ of that rank (`ns.SealedWritExpected`). A writ with no auction price for the writ or the material stays out of the mean. The line is `{rep} rep, approx. {money}` when that happens, and `{rep} rep {money}` when every counted writ is priced. These items are not writ orders: Plan and Buy do not list them.

### Changes
- Plan and Buy no longer shows the writ-by-writ steps list above Estimate (`Planner.lua` removed `stepsHold` / `stepsScroll` / `steps`). The item list extends into that space (`listHold` bottom at 96). Estimate, Rep, Real net profit, the auction-house status line, and `N stacks to buy.` stay.
- The Plan and Buy button **Buy items for writs** is **Buy items for owned writs**. The button is 200 wide and its outline box is 216 so the label fits. The hover title matches. What the button builds is unchanged.

### Bug fixes
- Sealed Artisan's Writ (262890) had no CrateClerk tooltip when Forever's item post-call left `data.id` empty. The hook now takes the item id from `tip:GetItem()`'s link (`item:%d+`), else `data.hyperlink` or `data.guid`, else the item name (`ns.SealedWritIDByName`, color codes, brackets, and a curly apostrophe stripped). A sealed writ is not treated as a Craftsman's Writ order even if a bag scan mapped the same id (`Window.lua` `OnItemTip` / `HookItemTips`).
- One writ that `ScoreWrit` cannot score (Artisan hits items the other ranks do not, for example Distilled Firewater) no longer drops the whole Expected value line. That writ is left out and the line is marked approximate (`pcall` in `ns.SealedWritExpected`).
- A long Artisan tooltip can refuse `AddDoubleLine` and add nothing. If the line count does not grow, the tip adds a single line `Expected value: ...` instead (`AddSealedWritExpectedTip`).
- Proceed scrolls the highlighted Plan row to the top of the list when it is off screen (`ScrollBuyLineIntoView`, rows are 16px). A row already fully visible is left where it is.
- A native item purchase credits only what that Plan line still needs. An auction stack of 2 or 3 no longer shows as `2/1` or `3/1` in the Buy column when the line needed one (`ConfirmPurchase` `credited`). A failed purchase rolls back that credited amount, not the raw stack size.

### Internal / tooling
- News window tab **2.0.3** (`Splash.lua`). Bullets match `docs/curseforge/CHANGELOG-2.0.3.txt` and do not repeat the version. The current version's tab stays visible without **Show minor patches**. Older z tabs (2.0.2, 2.0.1) still need that checkbox.
- Version `2.0.3` in TOC `## Version` and `ns.ADDON_VERSION`.
- CurseForge file `docs/curseforge/CHANGELOG-2.0.3.txt` is `releaseType` `release` (not alpha or beta). GitHub tag `v2.0.3` is not a pre-release. GitHub Release body is this `## 2.0.3` section.

## 2.0.2

Released 2026-12-12.

### Features
- Everything profitable with a Budget can run two follow-up auction scans after the first (`Planner.lua` `BUDGET_FILL_SCANS` = 3, `AppendProfitFill`, `FinishSurvey`). Each fill adds later profitable writs while Listed now stays within the original budget. The scan cap stays that budget × 1.20, not the leftover. A writ whose cost would pass the cap is skipped so a later cheaper writ can still fit (`running >= budget` stops the fill). Another scan is skipped when the gap versus the original budget is under 10% (`BudgetGapStopsFill`). Extra scans show `Attempting to reach the budget:...` with no header above that line.
- After a scan, Plan and Buy status shows `N stacks to buy.` (`StacksToBuy` / `PaintStacksBuyStatus`). Stack size is the item cap (`C_Item.GetItemMaxStackSizeByID`, else `GetItemInfo` / `C_Item.GetItemInfo` stack). A missing cap stays missing — the bank withdraw fallback of 20 is not used — and the count line is omitted until item data loads (`GET_ITEM_INFO_RECEIVED` / `ITEM_DATA_LOAD_RESULT` via `ScheduleStacksBuyRefresh`). Skipped lines and price-gap lines are not counted. The line sits above Lowest once the scan is finished, and above the commodity price note. Zero stacks says `List ready: you already have everything.`
- Plan and Buy rows show the item tooltip (`GameTooltip:SetItemByID`, else the item link), including CrateClerk tooltip lines (`Planner.lua` plan row `OnEnter`). Shift-click shopping / chat link is unchanged.
- News window (`Splash.lua`, `/clerk news`): checkbox **Show minor patches** (`CrateClerkDB.showMinorPatches`, default off) adds older z-patch tabs (2.0.1). The current version's tab stays visible without that checkbox. Heading stays **What's new**. Bullets match `docs/curseforge/CHANGELOG-2.0.2.txt` and do not repeat the version. The tab label is the version.

### Changes
- Main window bottom tabs are a fixed 108px (`Window.lua` `MAIN_TAB_W`) so "Plan and buy" stays inside the button.
- Plan status is a stack (`PaintStatus`): before the scan, `Open the AH. The scan starts when it opens.`; once the auction house opens and the scan starts, that line is replaced by `AH scan started.`; then the stacks line and Lowest, or the current scan line. The list and steps sit higher so those lines stay left of the buttons.
- Favor and Reputation keep separate aims (`planFavorAim`, `planRepAim`). Switching modes saves the number in the box. A mode with no saved aim stays blank. The first login copies the old shared `goal` into both when neither aim is set (`Boot.lua` `MigratePlanAims`).

### Bug fixes
- Budget fill no longer stops the whole pass when one writ would pass budget × 1.20. That writ is skipped and a later cheaper writ can still be added. The fill stops when Listed now is already at the original budget.
- Real net after a scan prefers the live ladder, then that row's saved unit, then the saved book (`RealNetUnit`). One item with no listing no longer blanks the Real net footer when the row already has a price. Listed now still uses the live ladder only. Auction house closed still leaves Real net and Listed now empty until the scan.
- Favor and Reputation no longer share one `goal` field, so editing one mode's aim no longer overwrites the other.

### Internal / tooling
- Version `2.0.2` in TOC `## Version` and `ns.ADDON_VERSION`.
- CurseForge file `docs/curseforge/CHANGELOG-2.0.2.txt` is `releaseType` `release` (not alpha or beta). GitHub tag `v2.0.2` is not a pre-release. GitHub Release body is this `## 2.0.2` section.

## 2.0.1

Released 2026-12-12.

### Features
- Plan and buy footer appends **RoI: N%** after Real net profit / Real net loss (`Planner.lua` `RoISuffix`). N is `realNetTotal / realNetCost × 100`, nearest whole percent (half away from zero). Omitted when the net or the subtracted cost is missing, or the cost is 0. `realNetCost` is the spent copper subtracted to produce Real net (`ns.ComputePlanRealNets`).

### Changes
- News splash (`Splash.lua`, `/clerk news`): left-edge version tabs, newest on top, only **2.0.1** and **2.0.0**. The tab label is the version. The heading is **What's new** and the bullets do not repeat the version number. Bullets match `docs/curseforge/CHANGELOG-2.0.1.txt` (CurseForge keeps the `2.0.1` heading). Tabs use the news window's 14px `Border.tga` slices, stay behind the window including the selected tab, and overlap that border. The selected tab is brighter with a gold version number.
- Main window bottom tabs (`Window.lua`): the same border slices, one shared size wide enough for "Plan and buy" and shorter than the old character tabs, drawn behind the frame, shown only while the window is open. The open tab is brighter with a gold label.

### Bug fixes
- Everything profitable **Build list** no longer treats Estimate as the spend cap. The first pass uses Estimate only to choose the opening rows and which later writs to query (`ProbeWrit`: a writ whose own cost is within budget×1.20 is scanned even when it does not fit the pre-scan Estimate). After the auction check, the list rebuilds on live prices (`livePricesOnly`) and keeps adding the next fully priced profitable writ while **Listed now** stays ≤ the stated budget (`PreviewListed`). A missing live price skips that writ and the fill continues. Blank budget is still no cap (`ns.PlanProfit`).
- A writ or its delivery item with no positive auction price is a display-only pair (`AddGapLine` / `CommitGapWrit`): the missing side is **Not found** and the priced side is **Excluded** (`priceGap`, `gap`). Those lines are not in `byID`, buy quantity is 0, and they are left out of Estimate, Listed now, Real net, the budget, the 20% buffer, and the Reputation goal / goal×1.20 scan. Applies to Everything profitable, Reputation, and **Buy items for writs**. Skipped writs are not shown as gaps. TSM Shopping still lists only `buy > 0` lines (`Search.lua` `PlanShoppingList`).
- Writ **Net reward** tips name the missing auction side when the money line cannot be priced (`Core.lua` `ScoreWrit` `ahGap` / `ahGapItem`, `ns.NetRewardText`). Sheet writ tips use `ahGap` (`no item found on AH`, `no writ found on AH`, or `neither writ or item found on AH`). Required-item tips use `ahGapItem` (the writ is the missing side unless both prices are missing) (`Window.lua`, `Tips.lua`).
- Plan **Real net** and **Listed now** no longer stand in saved book prices after a live scan, and no longer seed fake ladders when the auction house is closed. Pre-scan ranking still uses the saved book (`PlanUnit` / `SavedUnit`) so the first query list has rows. Once listings exist, money is the live ladder only (`LiveUnit`, `RealNetUnit`). Auction house closed leaves Real net and Listed now empty until Check price (`PricePlanList`).
- The auction check queries buy lines, Real-net lines, and probe items for writs that did not fit the Estimate list. Price-gap lines are not queried as buys (`StartSurvey`). An empty "everything is listed" note is not shown when the only leftovers are Not found / Excluded rows.
- Plan sheet rows grow past the old 30-row cap so a longer list, including Not found pairs, all show (`AddPlanRow`).
- While the auction check is running under TSM, **Search all in TSM** reads **Checking...** and stays disabled (`RefreshBuy`).
- **Buy items for writs** with nothing to buy and at least one unpriced writ says "Unpriced writs are left out of the totals." instead of "Writ materials already in bags."

### Internal / tooling
- Version `2.0.1` in TOC `## Version` and `ns.ADDON_VERSION`.
- `release.yml` CurseForge upload sends metadata as `application/json` (Python multipart) so the changelog text is not dropped. `releaseType` stays `release`. GitHub Release body is the `## 2.0.1` section (not a pre-release).

## 2.0.0

Released 2026-12-11.

### Breaking / major
- Craftsman's Writs are one-time now with rewards significantly improved - CrateClerk updated the values and tracks which writs you have completed. Forever Dec 8 2026 hotfix: removed daily-reset "turned in today" model (`Quests.lua`) — no `GetQuestResetTime` expiry, no Alt-click mark/undo, no `DropExpiredWrits` / `MarkWrit` persistence. Completion is `C_QuestLog.IsQuestFlaggedCompleted` on learned writ questIDs only. Legacy `CrateClerkDB.done` timestamp books are wiped once (`writOnce` migration); completion remains per character via the client's quest flags. `ns.WRIT_REP` Journeyman **175** / Expert **225** / Artisan **300** (was 75/125/200). Added `ns.WRIT_COIN` pouch caps 1g / 2g50s / 6g copper; Writs **Net profit** = coin − writ − materials; **Cost per rep** = (writ + materials − coin) / rep (`Catalog.lua`, `Core.lua` `ScoreWrit`, `Window.lua` `AddWritTip`).
- Plan/Buy: shopping list **excludes completed** writs; each uncompleted writ counted **once**. Removed Plan **+dupes** control and "once today" copy (`Planner.lua` `PlanRep` / `BuyReadyWrits`).
- You're Hired! / Special Deliveries stay out of writ learning, Writs list, and Plan/Buy (`ns.IGNORE_QUEST_TITLES`); completion is still checked for the corner warning.

### Features
- Writs tab checkbox **Show completed writs** (account setting `showCompletedWrits`) to the right of the filter; completed rows keep the green tint and are hidden unless checked (`Window.lua`, `Core.lua` `WritRows`). List-only — bag material green / `Completed:` tips use Options **Highlight items for completed writs** instead.
- Options **Show net reward** (`tipReward`, same key as former “Show the reward”): sheet tips use **Net reward** — Writs `{rep} rep` ± `row.sum` (coin − writ − materials); Crates `{favor} Favor` ± `−row.net` (coin − empty − fill); Receipts `{rep} rep` ± `−row.net` (coin − empty − receipt); signed `ns.Coins(..., asProfit)` via `ns.NetRewardText`; qty-only when prices missing. Crates also **Per favor**; Receipts also **Per rep**. Material tips (`Required for:` / `Completed:`) add the same Writs **Net reward** line under each listed writ when the option is on (`Core.lua`, `Window.lua`, `Tips.lua`).
- Options Item tooltips: grey hint `(Shift to show maths)` beside the category header; checkbox **Always show the maths** (SV `tipMath` unchanged). When off, holding Shift shows the Maths block on Writs/Crates/Receipts row tips and item tips; `MODIFIER_STATE_CHANGED` refreshes the open tip live. Shift-click shopping/link handlers unchanged (`Window.lua` `WantMaths` / `ShowRowTip`). Item highlights header gets the same-style grey hint `(Refer to Writs tab for legend)` (`Window.lua` `CreateOptions`).
- Options Item highlights: **Writ** bag/bank icons always use 4-state tint (`ns.WRIT_TINT_ALPHA` **0.38**: green completed > yellow req in bags > orange bank > red missing) independent of options. **Highlight related items in bags and bank for owned writs** (`tintBagBank`, default **on**, nil→on) yellows materials for owned/on-quest incomplete writs only. **Include items required for unowned incomplete writs** (`tipAnyIncompleteWrit`, default **off**) expands related-material yellow + Required for: tips to unowned incomplete; material yellow for unowned needs related highlights on. **Highlight items for completed writs** (`highlightCompletedWrits`, default **off**) greens completed-writ materials and shows material tip `Completed:` block; incomplete yellow still wins over completed green (`Tips.lua`, `Window.lua`, `Boot.lua`). Writs-tab row washes keep alpha **0.50**.
- Writ item tip (bags/bank): **Completed**, or `Missing the required item:` / bags / bank on its own line then the required delivery item on the next — Missing / bags / bank use `AddDoubleLine` (item link left, `ns.Coins(ns.PriceOf(itemID))` right, omitted when no price) — never reprints the writ/quest title (`AddWritOwnedTip`). Text clarifications and updated tooltips.
- Bag/bank/open-container writ icons (`ns.writByItemID`, complete or incomplete): **Ctrl-click** matches Writs-tab Ctrl — required material via `LinkItemInChat` (TSM) / `InsertItemLink` (else); replaces DressUp for writs only. **Shift-click** matches Writs-tab Shift only when `PriceBook` is TSM and TSM Shopping is open (`FindShoppingBox`): chat-focused → link writ, else `RunShopping` writ+materials; otherwise default Forever Shift (split/link). Plain/Alt unchanged. One OnClick wrap per button on the tint discovery path (`Tips.lua`).
- Splash after **x/y** releases (not patch `z`) with the same plain-language notes as CurseForge; checkbox **Don't show until next significant update** (`splashHideUntil`). `/clerk news` reopens anytime (`Splash.lua`).
- Legend / `/clerk scan` wording: **Completed** (not "turned in today").
- Warning icon when You're Hired! and Special Deliveries are still unfinished; hovering it explains each quest, its objective and rewards. Corner icon (`media/HiredWarn.tga`, top-right left of close) while either is incomplete (`IsQuestFlaggedCompleted` on Alliance `100360`/`100362`, Horde `100361`/`100363`). Special Deliveries tip red line names the best sealed-writ reward choice by lowest live average Writs-tab Cost per rep across incomplete writs of that rank (`Core.lua` `BestSealedWritChoice` / `SealedWritTipLabel`, choices Journeyman `262888` / Expert `262889` / Artisan `262890`) when the active price book is fresher than 2 days (Native `nativeScanAt`; Auctionator `GetAuctionAgeByItemID`; TSM has no public stamp so age is not gated). Else two-line fallback: normal “Your choice of a Sealed Journeyman, Expert, or Artisan Writ.” + red “Update the prices so the best value choice can be calculated.”

### Changes
- Crate cloth / Golden Power Core tiers verified against Dec 8 notes (Wool/Silk Journeyman, Mageweave Expert, Runecloth Artisan, Gold Power Core Journeyman Parts) — catalog already matched intended tiers; no ID changes.
- Help, `Readme.txt`, `TESTING.md`, README: daily-writ / Alt-click / +dupes language removed or updated.
- Cost columns: Crates **Per favor** (gold, no tip); Writs / Receipts **Cost per rep*** in warning orange with hover tips (Writs: less/better + negative = net profit; Receipts: based on lowest Crates Per favor / skip) (`Window.lua`).
- Writs **Net profit** = coin − writ − materials (profit-signed); **Cost per rep*** stays cost-signed (= −Net profit / rep). Tip Maths: `+ Coin` / `− Writ` / `− item` / `= Net profit` / `= Cost per rep (= −Net profit / rep)`. Best-row / Plan / sealed-writ / default last-column sort use Cost per rep only (`Core.lua` `ScoreWrit`, `Window.lua`, `Planner.lua`).
- Profit-signed money (`ns.Coins` `asProfit`): losses use mild red `|cffff7373` (~1, 0.45, 0.45) wrapping the whole amount, matching mild green `|cff6dff9a` gains — Net reward / `= Net profit` tips and the Writs **Net profit** column (`Core.lua`).
- Default sheet sort is the last column ascending on Crates / Writs / Receipts (**Per favor** / **Cost per rep***). Re-applied on tab show until a header is clicked that session (`Core.lua` `EnsureDefaultSort`).
- Options panel categories stacked vertically (Prices, Window, Item tooltips, **Item highlights**, **High value writs sparkly highlight**, Gameplay) with thin horizontal dividers; category hints sit grey to the right of the header and wrap within the panel width; tint controls live under Item highlights (`Window.lua` `CreateOptions`).
- Mutually exclusive choices use circular `UIRadioButtonTemplate` radios: Plan Favor / Reputation / Everything profitable; Options TSM Recent / Market; High value Top% / net modes. Independent toggles stay square checkboxes (`Planner.lua`, `Window.lua`).
- Options **Diplomat legacy talent rank** (digit 0–5) replaces Legacy +10% checkbox. First login per character seeds from `C_Traits` tree **1189** node **110314** `activeRank`; afterward the field is user-owned. Rep bonus = rank × 2% via `ns.RepOf` (`Core.lua`, `Window.lua`).
- Closing Legacy System UI (`LegacySystemFrame` OnHide; named close event unconfirmed on Forever) re-reads Diplomat; if the Options field differs, updates it and prints `Diplomat talent setting updated. New rank: N` (`Boot.lua`, `Core.lua`).
- Diplomat rank × 2% applies to all computed/shown writ and receipt rep via `ns.RepOf` (`ScoreWrit` / `ScoreReceipt`); You're Hired! / Special Deliveries corner-tip reward lines also use `RepOf` (`Window.lua`).
- You're Hired! / Special Deliveries warning is **77×77** in the content band above the sheet (top-right, clear of the close button); sheet top shifts down while it is shown; hidden on Plan and buy. Tooltip first line uses the same font as the body; Special Deliveries tip uses a chat-style sealed-writ item link (`Window.lua`).
- Plan and buy **Real net** column (profit-signed, mild green/red via `ns.Coins` `asProfit`): after prices are applied, writs use coin − writ − materials; crate fills use hand-in coin − empty − fill; receipt empties use receipt coin − empty. Footer sums that column as **Real net profit:** (sum ≥ 0; mild green when > 0) or **Real net loss:** (sum < 0; mild red). **Estimate** stays remaining shopping cost; before scan Real net profit shows an em dash (`Planner.lua`).
- Plan **Real net** (column, footer, Favor/Rep/Everything profitable ranking) price order via `ns.RealNetPriceOf` / live ladder: **live AH ladder → TSM Recent (`dbrecent`) → Auctionator scan → native saved scan** (first hit wins). Estimate stays on the active price book (`Planner.lua` `PlanUnit` / `RealNetUnit`).
- **Buy items for writs** builds the same writ outcomes as Build list (`CommitWrit` / `ScoreWrit`) so Real net column and footer use the same formula and price order (previously materials-only lines had no outcomes).
- Plan selection: Favor scans Per favor to **goal × 1.20**, then Real-net pick to goal. Rep joins writs+receipts by Cost per rep ascending (`ScoreWrit.each` / `ScoreReceipt.each`), scans to goal×1.20, then Real-net pick to the prompted goal (receipts are not leftover filler). 20% is scan buffer only. Plan writ pools (Rep, Everything profitable, Buy items for writs) use incomplete writs only via `WritDone` / `IncompleteWritRows`; `CommitWrit` refuses completed (`Planner.lua`).
- Plan **Everything profitable** (`goalKind`=`profit`): pool = every unfinished writ with Real net > 0, plus `ceil(n×1.20)−n` next-cheapest Cost-per-rep writs as scan buffer; re-rank by Real net; commit only profitable writs. None → “No profitable writs”. **Budget:** (money text via `ns.ParseMoney`, empty = no limit) replaces Aim; scan/evaluate while Estimate ≤ budget×1.20, buy only while Estimate ≤ stated budget (`Planner.lua` `PlanProfit`).
- Shared money input `ns.ParseMoney` / `ns.FormatMoneyInput` (TSM-style `Ng`/`Ns`/`Nc` plus gold/silver/copper words; bare digits = gold). Used by Plan Budget and Options high-value **With net profit of >=** field (`sparkleNetCopper`); Options hint `e.g. 30s…` removed (`Core.lua`, `Window.lua`).
- Plan footer shows **Rep: +N** whenever the list includes any writ/receipt reputation (`repTotal`); hidden when the plan has no rep — Favor, Reputation, and Everything profitable (`Planner.lua`).
- Default TSM price source is **DBRecent** (`dbrecent` via `TSM_API.GetCustomPriceValue`); Options **Recent value** / **Market value**; `FillDefaults` / `Fresh().priceSource` only fill when unset — a saved `priceSource` is not overwritten (`Boot.lua`, `Core.lua` `PriceOf`, `Window.lua`).
- Options **High value writs sparkly highlight**: **Enabled** (`sparkleEnabled`, default off); mutually exclusive **Top N% median** (`sparkleMode`=`top`, `sparkleTopPct` default **25**) vs **net profit ≥ g/s** (`sparkleMode`=`net`, `sparkleNetGold`/`sparkleNetSilver` default **0g 30s**, coin icons from MoneyFrame); edits numeric 2-char; inactive mode greys out; toggles call `RefreshItemTints` (`Boot.lua` FillDefaults, `Window.lua`).
- Bag/bank writ papers: when sparkle is on, high-value incomplete writs get the pet-autocast orbiting sparkle (ItemSockets UV, no golden corners) beside the 4-state tint. Qualification via `ns.IsHighValueWrit` — **top**: rank incomplete writs with known `ScoreWrit.sum` descending, keep `ceil(n*pct/100)` (min 1), include ties at cutoff; **net**: `sum >= gold*10000+silver*100`. Set rebuilt once per tint refresh; shine start/stop only on state change (`Tips.lua`).
- Writs-tab legend / row washes match bag writ tints: green completed; yellow/orange/red (item in bags / bank / missing) only when the writ itself is in bags (`ns.WRIT_TINT` in `Tips.lua`, `Window.lua`).
- Version `2.0.0` in TOC + `ns.ADDON_VERSION`.

### Bug fixes
- Bag/bank writ Ctrl/Shift hooks no longer `SetScript` over item-button `OnClick` / `OnModifiedClick` (that tainted `UseContainerItem` — Forever blocked CrateClerk when using a Hearthstone or other bag item). Post-`HookScript` only; DressUp from Ctrl on a writ is dismissed after the material link (`Tips.lua`).
- Auto hand-in now continues after each reward for **Crate Return** (notarized / stamped receipt containers) the same way sealed crate turn-ins already chained: shared gossip/greeting picker, short post-reward delay so bag counts and available-quest lists settle, plus `QUEST_FINISHED` / `QUEST_TURNED_IN` continue (`Handin.lua` `ScheduleContinue` / `ProcessGossip`). Prevents stopping after one receipt hand-in when more notarized containers remain.
- News/splash (`Splash.lua`, `/clerk news`): window is 20% larger (504×408), follows Options UI scale via `ns.ApplyScale` / `ns.splashFrame`, and puts patch notes in a scroll frame above the dismiss checkbox / Close row so text no longer overlaps the footer at any scale or note length.
- Bag/bank icon tints: `OVERLAY` wash (not `SetVertexColor`) so color stays visible after quality/context updates; materials yellow; writ icons green/yellow/orange/red by completion and required-item location; Writs-tab row status wash uses `ARTWORK` with a slightly stronger alpha (`Tips.lua`, `Window.lua`).
- Writs-tab row tip no longer shows “In the quest log, short the item”; short/missing state comes from `AddWritOwnedTip` only (`Window.lua`).
- Options **Show net reward** (was “Show the reward”; SV `tipReward` unchanged): Writ/Crate/Receipt tips show **Net reward** (profit-signed money; qty-only if prices missing) plus Crates **Per favor** / Receipts **Per rep** (`Window.lua`).
- **Show net reward** now applies to sheet row tips as well as item tips (`TipParts`); completed writ tips (sheet + bag/link) also show **Net reward** when the option is on (no longer skipped) (`Window.lua` `AddWritTip`).
- Writ tip maths line uses “Coin at hand-in” without “(up to)” (`Window.lua` `AddWritTip`).
- Writ owned tip: under Missing / bags / bank lines, show the required delivery item link/name (not the writ); completed writs show only **Completed** with no item line (`Tips.lua` `AddWritOwnedTip`).
- Bag/bank tint hooks no longer call `ItemButtonMixin:GetItemInfo()` (Forever throws `C_Item.GetItemLink(itemLocation)` on empty/invalid slots). That error looped under TSM’s `ScriptWrapper` (client attributed it to TSM) during `UpdateItemContextOverlay` / bag paints, including busy contexts like battlegrounds. Tint path now uses `GetItemID` / `itemID` / pcall `GetContainerItemID` only, a re-entrancy guard, drops the mid-`Matching` Overlay hook, and `RefreshItemTints` rebuilds the cache without `ContainerFrame_UpdateAll` (`Tips.lua`).
- Bag actions (craft / move / consume) no longer hitch: `BAG_UPDATE_DELAYED` is coalesced (~0.3s) before tint rebuild + window refresh; `QuestsForWrits` / `WritDone` are cached and invalidated on learn/turn-in/accept/remove; tint rebuild batches engagement with one quest map + owned-writ set (no per-writ quest-map rebuild); Plan bag counts debounce the same way. `/clerk perf` reports last bag/tint timings. Window refresh still skips when hidden so bag storms do not call TSM/Auctionator (`Boot.lua`, `Quests.lua`, `Tips.lua`, `Planner.lua`, `Core.lua`).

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

