# Testing CrateClerk

## Install path (this machine)

`F:\Battle.net\World of Warcraft\_forever_\Interface\AddOns\CrateClerk`

Deploy from the repo with:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\deploy-forever.ps1
```

Disable other crate hand-in addons (for example RubiCrates) while testing, so two hand-in scripts are not both running.

**Auto hand-in (Options on):** sealed Waylaid crate quests and Crate Return (Notarized Shipping Container after Stamp receipt) only. Hold Shift to pause. Shipping Label and Craftsman's Writs are never auto-handed-in.

## In-game (WoW: Forever)

1. `/reload` — no Lua errors. `/clerk` opens and closes the window. `/crateclerk` does the same. Round minimap button (logo + tracking border): left-click toggles the window; drag repositions around the minimap and survives `/reload`.
2. `/clerk help` — lists best, source, reward, scan, debug, tsmdebug, and tsmbox.
3. Crates, Writs, and Receipts — a Skip tick drops that row from the costs. **Clear skips** clears the open tab only. Type in the filter above the table (placeholder `Filter by name or related items`); matching is live and case-insensitive. Plan and buy has no filter. Ready/skip math still counts filtered-out rows.
4. Writs — a row that is short, ready, or turned in today is tinted. Alt-click marks it turned in today, or undoes that. `/clerk scan` marks writs turned in today.
5. Writs footer — `Ready: +N rep` matches ready, non-skipped writs. The footer is hidden on Crates and Receipts. Skipping a ready writ lowers N.
6. Receipts **Stamp receipt** / Crates **Fill crate**: enable and click with the empty crate in backpack, a normal bag, **or the reagent bag** (secure target uses that bag/slot). Stamp tooltip: “Stamps the held empty crate with the best Receipts-tab Each.” With several empty crates held, open Receipts sorted by **Each** ascending: Stamp must aim at the best-ranked held (In bags column above zero), non-skipped row — same `ScoreReceipt` Each / `nameKey` ties as the tab — not the Crates-tab Each winner. Hover Stamp and confirm the named crate matches that row before clicking.
7. Shift/Ctrl-click rows:
   - **Auctionator / native:** Shift = writ/crate (AH search if open, else chat link). Ctrl = related item (materials / cheapest fill / receipt). Plan Shift only.
   - **TSM:** Shift = Shopping for writ/crate + related (or link primary in chat if chat is focused). Ctrl = link related item in chat only. Plan Shift = Shopping for that line item (or link in chat if focused); no Ctrl tip.
   - Plan **Search all in TSM** still fills TSM Shopping for the whole buy list.
8. `/clerk tsmdebug` with Shopping open — at least one candidate EditBox is listed.
9. Options — the scale slider resizes the main window. The slider itself stays still.
10. Plan and buy — Build list for Favor/rep. With TSM: Search in TSM. Without TSM: Buy opens the confirm window (AH must be open). Buy ready writs / +dupes. After a live AH check, a yellow warning icon left of Ignore bags / bank / Restock when the scan rebuilt more than once, still short, or Listed ≥25% over Estimate; tooltip keeps the “availablility” spelling and tips “Enter smaller favor/rep goals for more predictable shopping”; icon hides when the plan clears/rebuilds cleanly.
11. Native mode (no TSM/Auctionator) — center warning until first AH scan; footer AH scan left of Clear skips; recommendation bottom-right; both scan buttons grey when AH is closed.
12. Main window footer — bottom-right muted version label shows `v1.1.1` (from TOC `## Version`) without overlapping the footer buttons.
