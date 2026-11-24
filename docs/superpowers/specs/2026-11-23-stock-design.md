# Stock: every character's goods, on the tooltip and in a Stock tab

2026-11-23. The owner's ask, in their words: "keep an inventory of all of the totals of items that
we have ... and count of who has what ... when I hover over like, light leather in my inventory, if
other characters on my account ... opened up the bank ... it gets stored ... when I mouse over an
item, I can see it. And then I can also search inside there to see the totals."

## Intent

A goblin crafting on one character wants to know what the rest of the account is sitting on:
how much Light Leather, Peacebloom or Raw Brilliant Smallfish is in each alt's bags and bank,
without logging over to look. Two ways in: hovering an item shows who holds how many, and a new
**Stock** tab in the Goblin window searches everything recorded.

## Goals

- Every character the owner logs into records what its bags hold, kept current as they change.
- Opening a banker records that character's bank; the record is kept until the bank is opened again.
- An item tooltip (bags, bank, chat links, vendor, auction, the crafting window: anywhere the game
  draws an item tooltip on `GameTooltip` or `ItemRefTooltip`) gains lines naming each holder and
  their count, and a total when more than one place holds it.
- The Stock tab: a search box and a scrolling list of every recorded item that matches, with its
  total and who holds it.

## Non-goals

- **Gear.** Weapons and armour are never recorded (the owner: fine either way, so the cheaper one,
  skip it at the read). Nothing is drawn on a gear tooltip because nothing is stored for it.
- The mailbox, the guild bank, the auction house, equipped items and the keyring are not counted.
- No gold totals, no other account, no sharing between players.
- No sort, filter or category choices in the Stock tab beyond the search text (YAGNI).

## Anti-goals

- A wrong count presented as current. A bank never opened shows no bank line, never a zero; a bank
  last opened a while ago still shows its last count (the owner's own description: it is a record
  of what was there when opened).
- A slow tooltip or a hitch on every bag change. The record is read when bags change and looked up
  by item ID on hover; no scanning on hover.
- Blizzard art or templates in the Stock tab (CLAUDE.md, the game's own look).

## Constraints (verified in Forever's source, 1.60.1.70291; none seen in game yet)

- `GoblinThingsDB` is account-wide (`## SavedVariables`), so every character on the account reads
  and writes the same record. Nothing extra is needed for alts to see each other.
- Bags: `Enum.BagIndex` Backpack 0, Bag_1..Bag_4 1..4, ReagentBag 5 (`BagIndexConstantsDocumentation`).
  `API.BagItems` already reads 0..4; Stock reads 0..5 (a missing bag answers no slots).
- `C_Container.GetContainerItemInfo` gives `itemID`, `stackCount`, `itemName`, `quality`,
  `iconFileID` and `hyperlink` straight from the slot, so name and icon need no item cache.
- `C_Item.GetItemInfoInstant(itemID)` answers `classID` at once; `Enum.ItemClass` Weapon 2, Armor 4
  are the gear classes.
- The bank is the modern tabbed one (`Blizzard_UIPanels_Game/Camelot/BankFrame.lua`):
  `C_Bank.FetchPurchasedBankTabData(Enum.BankType.Character)` gives each bought tab's `ID`, a bag
  ID from `Enum.BagIndex.CharacterBankTab_1` (6) on. Its contents are readable only while the bank
  is open: `BANKFRAME_OPENED`, `BANKFRAME_CLOSED`, `PLAYERBANKSLOTS_CHANGED`, `BANK_TABS_CHANGED`
  (`BankDocumentation`).
- The same code has an **account bank** (`Enum.BankType.Account`, `AccountBankTab_1` = 15 on, and
  `C_Bank.CanViewBank`). Whether Forever sells account tabs is not known; read it when the game
  says it can be viewed and has bought tabs, otherwise do nothing.
- Tooltips: `TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, fn)`; Blizzard's
  own PTR reporter uses it and limits itself to `GameTooltip` and `ItemRefTooltip`, as Stock will.
- `API.lua` is the only file calling game APIs, each through `attempt()`; the logic is a pure module
  that `test/run.lua` loads.

## Approaches considered

1. **A Stock tab in the Goblin window** (chosen by the owner). A search box over a list, in the
   window people already open. Its cost: the window's first typing box and first page that is not
   a list of switches.
2. Its own small window from `/gt stock` or the minimap button. More room, but a second window to
   place, style and remember.
3. Chat only, `/gt find leather`. Cheapest, clunkiest, no browsing.

The record itself had one sensible shape (a snapshot per character per place, re-read when it
changes), so no alternative was put to the owner there. Looking up only the current character
with `C_Item.GetItemCount` cannot see other characters, so it cannot answer the ask.

## The design

### The record (`GoblinThingsDB.stock`)

```lua
stock = {
    chars = {
        ["<realm>"] = {
            ["<name>"] = { bags = { [itemID] = count }, bank = { [itemID] = count } | nil },
        },
    },
    account = { [itemID] = count } | nil,  -- the account bank, only once seen
    items = { [itemID] = { name = "Light Leather", icon = fileID, quality = 1 } },
}
```

- `bank` is nil until that character opens a bank: "never seen", not "empty".
- `items` keeps each item's name, icon and quality from the slot it was read in, so search and the
  list work for items the client has not cached this session. An item no longer held by anyone is
  dropped from `items` when the record is rewritten (builder's call when: on each write or at login).
- `Options.Init` keeps `stock` and drops any part of it that is not the right shape.

### Reading (`API` reads, `Core` routes, the pure `Stock` module decides)

- `API.StockBags()` / `API.StockBank()` / `API.StockAccountBank()`: one raw entry per occupied slot,
  `{ itemID, count, name, icon, quality, classID }`, read as above. Each returns nil when the game
  gives no answer (an unknown answer means do nothing, so the old record stays).
- `Stock.Count(entries)` → `{ [itemID] = count }` and the item facts, skipping classID 2 and 4.
- `Core`: at `PLAYER_ENTERING_WORLD` and every `BAG_UPDATE_DELAYED`, rewrite this character's
  `bags`. While the bank is open (between `BANKFRAME_OPENED` and `BANKFRAME_CLOSED`), the same
  events plus `PLAYERBANKSLOTS_CHANGED` and `BANK_TABS_CHANGED` also rewrite `bank` (and `account`).
  Each behind `guard()`. Recording is always on: it costs little and the search needs it.
- Character key: `UnitName("player")` under `GetRealmName()`, both through `API`.

### The tooltip

- `API.HookItemTooltip(fn)` adds the post-call once; `fn(tooltip, itemID)` only for `GameTooltip`
  and `ItemRefTooltip`. The item ID comes from the tooltip data (`data.id`), or the tooltip's
  `GetItem()` link when that is missing.
- `Stock.Lines(stock, itemID, me)` → the lines, nothing when no one holds it. One line per holder,
  largest first:
  ```
  Grimbolt         20  (bags 12, bank 8)
  Fizzwick (Other Realm)   6
  Account bank     30
  Total            56
  ```
  Bags and bank are split only when a holder has both. "Total" only with two or more lines. A
  character on another realm carries its realm in brackets. Colours from `Look.COLOUR` (gold name
  column, white figures); the builder picks which.
- Behind one switch on the Stock tab: **Item counts on tooltips** (`stockTooltips`, check, default
  on). Off draws nothing; the record still fills.

### The Stock tab

The eleventh section in `Features.LIST`, holding the one `stockTooltips` row. Under that row the
page draws its own content (the window's first section with more than rows; how the window hands a
section a custom body is the builder's call, kept as small as the Flyout row was):

```
[x] Item counts on tooltips
[ search...                      ]
 [icon] Light Leather                          56
        Grimbolt 20 · Fizzwick 6 · Account bank 30
 [icon] Peacebloom                             14
        Grimbolt 14
 ...                                     (mouse wheel scrolls)
 Open each character's bank once to count it.      <- the tab's dim note
```

- The search box is a plain `EditBox` frame in the window's look; typing filters at once,
  case-insensitive, plain substring of the name. Empty shows everything. Escape clears focus.
- `Stock.Search(stock, text)` → rows `{ itemID, name, icon, quality, total, holders }`, sorted by
  name. The page shows as many rows as fit the page height (every page is as tall as the tallest)
  and the mouse wheel scrolls.
- Name in its quality colour is a Blizzard colour table, which `Look.COLOUR` rules out: the name is
  plain white unless the builder finds `Look.COLOUR` already holds quality colours.
- Hovering a row shows the item's own tooltip (`GameTooltip:SetItemByID`), which then carries the
  holder lines too.
- The window grows from 843 to fit eleven tabs at the same 82 px (`Window.WIDTH`), so no tab name is
  cut.

### Forgetting a character

A deleted or renamed alt stays in the record. `/gt forget <name>` removes that character on this
realm (`<name>-<realm>` for another) and says what it removed; the current character cannot be
forgotten (it would refill at once). Typed only, no button.

## Left to the builder

- The colours of the tooltip lines and list rows, from `Look.COLOUR`.
- How the window hosts the Stock body under its row.
- When unused entries in `items` are pruned.
- Row height and how holders wrap when there are many.

## In-game checks (to add to `docs/manual-test-checklist.md`)

- Bags counted on login and after looting, moving and selling; gear never shows.
- Bank counted on opening it; changes while open are kept; closing keeps the last count.
- A second character's counts on the first's tooltip, after a full logout (SavedVariables are written
  at logout or `/reload`).
- Account bank line, if Forever has bought account tabs.
- The Stock tab: search, scroll, hover tooltip, empty search lists all, tooltip switch off.
- `/gt forget`.
- The tooltip lines in combat (whether the 12.x engine hands the hook a secret `data.id` there is
  unknown; the hook sits behind `guard()`).
- Whether the bank reads at `BANKFRAME_OPENED` or only after the first `PLAYERBANKSLOTS_CHANGED`
  (the design re-reads on both, so either works; the check says which).
- A new file in the TOC: full client restart.

## Builder check (2026-11-23)

A fresh reviewer read this with the repo and Blizzard's source and found nothing left to ask. It
confirmed that `FetchPurchasedBankTabData(Character)` lists the base bank as its first tab
(`Camelot/BankFrame.lua`), so reading every tab's `ID` covers the whole bank; that the Quests page
leaves the Stock list room for about eight rows; and that `forget` clashes with no flyout kind's
key under `/gt`. My call: the Stock tab goes last, after Flyout.

## Amendment (2026-11-23, after the final review)

- `PLAYERBANKSLOTS_CHANGED` is not heard: it fires once per slot, so a bank sort re-read the bank
  dozens of times, and the bank's tabs are bags 6 and up, so `BAG_UPDATE_DELAYED` already covers
  them. The bank is read at `BANKFRAME_OPENED`, `BANK_TABS_CHANGED` and `BAG_UPDATE_DELAYED` while open.
- The bank counts as closed after any loading screen, and a read where every tab answers no slots
  is no answer: a stale "open" can never wipe a saved bank to empty.
- A blank item name never replaces a saved one, and a saved icon that is not a file ID or path is dropped.

## Amendment (2026-11-23, first in-game look)

The first build recorded nothing: `GetRealmName()` answers blank on Forever (the owner's `/run`
printed "Coffee" alone) and a blank realm was read as no answer. Forever has one realm, and a
character is a first name and a surname unique across the region (`UnitName("player")`'s second
return is the surname). So the realm goes everywhere: the record is
`chars = { ["First Last"] = { bags, bank } }`, a holder is labelled by its full name, and
`/gt forget` takes the full name or a first name only one character has (two sharing it: "give the
full name"). The "(Realm)" labels and `<name>-<realm>` above are void.

## Amendment (2026-11-23, the Stock tab as a table; the owner's ask, approved)

The owner, having seen the tab working: "smaller icons, columns showing type and also a scroll bar".

**Approaches.** The type could be stored with each item when the bags are read, or looked up when
the list is drawn. Looked up (chosen): `C_Item.GetItemInfoInstant` answers at once with the item's
subtype, so nothing new is saved and items already recorded show their type straight away; stored
would leave bank items blank until each bank is visited again. The scroll bar could be Blizzard's
`FauxScrollFrame` or `ScrollBox` (templates, ruled out by the house look) or `Look.Slider` stood
upright (chosen: the window's own bronze track and gold thumb).

**The design.**
- One line per item: a 16 px icon, then columns **Name**, **Type**, **Held by**, **Total**, under a
  gold header row on a header bar (as the group headers on other tabs). About 20 px a row, so about
  17 rows show.
- **Type** is the item's subtype as the game names it (Herb, Leather, Cloth, Junk ...), from
  `API.ItemType(itemID)`; blank when the game says nothing.
- **Search** matches the name or the type, plain and in any case: "herb" lists every herb (my call).
- **Held by** is one line, cut with "…" when long; hovering the row shows the full tooltip.
- **A vertical scroll bar** at the list's right: drag its thumb or use the wheel anywhere on the
  list; hidden when everything fits.
- No sorting by column (not asked).
