# Testing CrateClerk

## Install path (this machine)

`F:\Battle.net\World of Warcraft\_forever_\Interface\AddOns\CrateClerk`

Deploy from the repo with:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\scripts\deploy-forever.ps1
```

Disable other crate hand-in addons (for example RubiCrates) while testing, so two hand-in scripts are not both running.

## In-game (WoW: Forever)

1. `/reload` — no Lua errors. `/clerk` opens and closes the window. `/crateclerk` does the same.
2. `/clerk help` — lists best, source, reward, check, scan, debug, tsmdebug, and tsmbox.
3. Crates, Writs, and Receipts — a Skip tick drops that row from the costs. **Clear skips** clears the open tab only. Type in the filter above the table (placeholder `Filter by name or related items`); matching is live and case-insensitive. Plan and buy has no filter. Ready/skip math still counts filtered-out rows.
4. Writs — a row that is short, ready, or turned in today is tinted. Alt-click marks it turned in today, or undoes that. `/clerk check` marks writs turned in today.
5. Writs footer — `Ready: +N rep` matches ready, non-skipped writs. The footer is hidden on Crates and Receipts. Skipping a ready writ lowers N.
6. With TSM Shopping open, Shift-click a row — the search box fills. Chat does not get the shopping list. Auctionator is not searched.
7. `/clerk tsmdebug` with Shopping open — at least one candidate EditBox is listed.
8. Options — the scale slider resizes the main window. The slider itself stays still.
9. Plan and buy — Build list for Favor/rep. With TSM: Search in TSM. Without TSM: Buy opens the confirm window (AH must be open). Buy ready writs / +dupes.
10. Native mode (no TSM/Auctionator) — center warning until first AH scan; footer AH scan left of Clear skips; recommendation bottom-right; both scan buttons grey when AH is closed.
