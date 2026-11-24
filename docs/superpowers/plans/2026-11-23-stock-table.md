# Stock Table Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** The Stock tab's list becomes a table: 16 px icons, Name / Type / Held by / Total columns under
a header bar, search matching name or type, and a vertical scroll bar.

**Architecture:** `Stock.Search` takes an optional `typeOf(itemID)` lookup so the pure module decides
matching and fills each row's `type`; `API.ItemType` is that lookup, handed in by `Core.StockRows`.
`Look.Slider` learns a vertical orientation for the scroll bar. `StockPage` redraws as one-line rows
placed by a pure `StockPage.Columns(width)`.

**Tech Stack:** Lua 5.1, WoW Forever 1.60.1, tests through `lupa`.

**Spec:** `docs/superpowers/specs/2026-11-23-stock-design.md`, its last amendment ("the Stock tab as a table").

## Global Constraints

- `API.lua` alone calls game APIs, through `attempt()` / `call()`; `Stock` and `StockPage`'s `Fit`,
  `Clamp`, `Columns` stay pure.
- No Blizzard templates or art; colours only from `Look.COLOUR`.
- Commit after each task (`Area: plain sentence`, `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`); no push.
- Whole suite every run (CLAUDE.md's lupa command); luacheck and lua-language-server at zero warnings.
- Lua only, no new files: `/reload` is enough in game.

## Review Focus

- An item the game gives no type for: its Type cell is blank, the row still lists, search by name
  still finds it. Pinned in Task 1.
- Fewer rows than fit: the scroll bar hides and the wheel does nothing. Pinned in Task 2 (`Clamp`,
  and `StockPage.ScrollMax` is 0).
- Search text typed while scrolled far down: the list returns to the top. Existing behaviour
  (`OnTextChanged` resets the offset); the scroll bar's value must follow it.
- A very long holder list: cut to one line, never wrapping into the next row. `SetWordWrap(false)`
  on the cell (Look.Text does) and a right anchor.
- Dragging the scroll bar while `Refresh` sets its value: no feedback loop. A `refreshing` guard,
  as `Window.lua` does for its sliders.

---

### Task 1: Type in the search

**Files:**
- Modify: `GoblinThings/Stock.lua` (`Stock.Search`)
- Modify: `GoblinThings/API.lua` (`API.ItemType`, beside `API.StockBags`)
- Modify: `GoblinThings/Core.lua` (`Core.StockRows` passes `API.ItemType`)
- Test: `test/test_stock.lua`, `test/test_api_stock.lua`

**Interfaces:**
- Produces: `Stock.Search(stock, text, typeOf) -> rows`, each row gains `type` (string, `""` when
  `typeOf` is nil or answers nothing); a row matches when its name **or** type holds `text`.
  `API.ItemType(itemID) -> string|nil`: `GetItemInfoInstant`'s subtype (3rd return), else its type
  (2nd) when the subtype is blank; nil when neither is a non-empty string or the call is missing.

- [ ] **Step 1: Failing tests.** In `test_stock.lua`'s Search block, with
  `local function typeOf(id) return ({ [2318] = "Leather", [765] = "Herb" })[id] end`:
  `Search(searchable(), "herb", typeOf)` gives one row, Peacebloom, `type == "Herb"`;
  `Search(searchable(), "", typeOf)[1].type == "Leather"`; `Search(searchable(), "")[1].type == ""`;
  an item `typeOf` answers nil for still lists and `Search(s, "leath", function() end)` still finds
  Light Leather. In `test_api_stock.lua`: `ItemType(2318)` is `"Leather"` when the stand-in
  `GetItemInfoInstant` returns `2318, "Tradeskill", "Leather"`; `"Tradeskill"` when the subtype is
  `""`; nil when both are blank or `C_Item` is missing.
- [ ] **Step 2: Run the suite; the new tests fail.**
- [ ] **Step 3: Implement** `Stock.Search`'s `typeOf`, `API.ItemType`, and `Core.StockRows(text)`
  returning `Stock.Search(db().stock, text, API.ItemType)`.
- [ ] **Step 4: Suite, luacheck, lua-language-server: green, zero warnings.**
- [ ] **Step 5: Commit** `Stock: search matches an item's type, and rows carry it`.

---

### Task 2: The table and its scroll bar

**Files:**
- Modify: `GoblinThings/Look.lua` (`Look.Slider` takes an 8th `vertical` argument)
- Modify: `GoblinThings/StockPage.lua`
- Test: `test/test_stockpage.lua`

**Interfaces:**
- Consumes: rows with `type` (Task 1).
- Produces:
  - `Look.Slider(parent, width, height, min, max, step, onChange, vertical)`: when `vertical`, the
    orientation is `"VERTICAL"`, the 2 px track runs top to bottom down the middle, the thumb is
    `width` wide and 24 px tall. Horizontal callers are unchanged.
  - `StockPage.LAYOUT = { SEARCH_H = 24, ITEM = 20, ICON = 16, HEAD = 22, NOTE = 22, GAP = 8, SIDE = 14,
    BAR = 10, NAME_W = 230, TYPE_W = 120, TOTAL_W = 50 }`.
  - `StockPage.Columns(width) -> { name, type, held, total }`: the left x of each column inside a
    list `width` px wide (the scroll bar's `BAR` + 6 px taken off the right first). Icon at 2, name at
    `ICON + 10`, type at `name + NAME_W`, held at `type + TYPE_W`, total at `width - BAR - 6 - TOTAL_W`.
  - `StockPage.ScrollMax(total, shown) -> n`: `max(0, total - shown)`.
  - Rows: one line each, icon, name (white), type (dim), held by (dim, one line, right-anchored to
    the total column), total (gold, right-justified). A header bar (`Look.COLOUR.header`, `line`
    outline) above the rows with **Name**, **Type**, **Held by**, **Total** in gold at the same x's.
    The scroll bar (vertical `Look.Slider`, `BAR` wide) spans the rows at the list's right; its range
    is `0..ScrollMax`, its value the offset (set under a `refreshing` guard), hidden when
    `ScrollMax == 0`; dragging sets the offset and redraws. Wheel behaviour stays.

- [ ] **Step 1: Failing tests** in `test_stockpage.lua`: `ITEM == 20`; `Fit(20 * 17) == 17`,
  `Fit(20 * 17 + 19) == 17`; `Columns(860)` gives `name == 26`, `type == 256`, `held == 376`,
  `total == 794`; `ScrollMax(30, 17) == 13`, `ScrollMax(5, 17) == 0`. (Replace the old 38-px Fit cases.)
- [ ] **Step 2: Run the suite; the new tests fail.**
- [ ] **Step 3: Implement** `Look.Slider`'s vertical option and the table in `StockPage.lua`
  (`Build` lays out the header bar under the search box, the rows under it, `Fit` of the height left
  above the note; `Refresh` / `draw` fill the cells, the scroll bar's range and value).
- [ ] **Step 4: Suite, luacheck, lua-language-server: green, zero warnings.**
- [ ] **Step 5: Commit** `StockPage: the list as a table with a type column and a scroll bar`.

---

### Task 3: Checklist and README

**Files:** `docs/manual-test-checklist.md`, `README.md`, `CLAUDE.md`

- [ ] **Step 1:** In the checklist's Stock section, replace the Stock-tab line's look (icon, white
  name, gold total, dim holders under it) with the table: header bar with Name / Type / Held by /
  Total, 16 px icons, one line a row, a Type such as Leather or Herb, "herb" listing every herb, a
  scroll bar that drags and follows the wheel and hides when all fit. README's Stock paragraph:
  the search matches a name or a type. CLAUDE.md item 12: the table, `API.ItemType`, the vertical
  `Look.Slider`.
- [ ] **Step 2: Suite and linters green; commit** `Docs: the Stock table in the checklist, README and CLAUDE.md`.
  Tell the owner: `/reload` is enough.
