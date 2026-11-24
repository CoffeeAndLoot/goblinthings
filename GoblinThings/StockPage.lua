local _, ns = ...

-- The Stock tab's body (spec 2026-11-23-stock-design.md and its table amendment): under its one
-- switch, a search box and a table of every recorded item that matches (icon, Name, Type,
-- Held by, Total) with a scroll bar. Draws and decides nothing: core.StockRows(text) gives the
-- rows (Stock.Search). Plain frames in the game's own look. Fit, Clamp, ScrollMax and Columns
-- are pure; the rest makes frames only when called.
local StockPage = {}
ns.StockPage = StockPage

StockPage.SECTION = "Stock"
StockPage.LAYOUT = { SEARCH_H = 24, ITEM = 20, ICON = 16, HEAD = 22, NOTE = 22, GAP = 8, SIDE = 14,
    BAR = 10, NAME_W = 230, TYPE_W = 120, TOTAL_W = 50 }
local L = StockPage.LAYOUT

-- Whole rows that fit `height` px of list.
function StockPage.Fit(height)
    return math.max(0, math.floor(height / L.ITEM))
end

-- The first row shown: from the top to the last full page.
function StockPage.Clamp(offset, total, shown)
    return math.max(0, math.min(offset, total - shown))
end

-- How far the list scrolls: 0 when every row fits.
function StockPage.ScrollMax(total, shown)
    return math.max(0, total - shown)
end

-- Each column's left x inside a list `width` px wide, the scroll bar kept clear at the right.
function StockPage.Columns(width)
    local name = L.ICON + 10
    local typeX = name + L.NAME_W
    return { name = name, type = typeX, held = typeX + L.TYPE_W, total = width - L.BAR - 6 - L.TOTAL_W }
end

local box, empty, bar
local rows = {}     -- the row frames, top to bottom
local found = {}    -- the last search's rows
local offset = 0
local refreshing = false  -- the bar moved by draw is not the player dragging it

local function draw()
    offset = StockPage.Clamp(offset, #found, #rows)
    for i, r in ipairs(rows) do
        local item = found[offset + i]
        r.itemID = item and item.itemID
        if item then
            r.icon:SetTexture(item.icon)
            r.name:SetText(item.name)
            r.kind:SetText(item.type)
            r.held:SetText(item.holders)
            r.total:SetText(tostring(item.total))
        end
        r:SetShown(item ~= nil)
    end
    local most = StockPage.ScrollMax(#found, #rows)
    refreshing = true
    bar:SetMinMaxValues(0, math.max(most, 1))
    bar:SetValue(offset)
    refreshing = false
    bar:SetShown(most > 0)
    empty:SetShown(#found == 0)
    empty:SetText(box:GetText() == "" and "Nothing counted yet." or "Nothing matches.")
end

local function scroll(_, delta)
    offset = offset - delta
    draw()
end

-- A one-line cell from x, `width` wide (truncated by the game), or right-justified.
local function cell(parent, x, width, colour, right)
    local Look = ns.Look
    local t = Look.Text(parent, Look.WORDS, 12, colour)
    t:SetPoint("LEFT", parent, "LEFT", x, 0)
    t:SetWidth(width)
    if right then
        t:SetJustifyH("RIGHT")
    end
    return t
end

local function row(page, y, c)
    local Look = ns.Look
    local r = CreateFrame("Button", nil, page)
    r:SetHeight(L.ITEM)
    r:SetPoint("TOPLEFT", page, "TOPLEFT", L.SIDE, y)
    r:SetPoint("TOPRIGHT", page, "TOPRIGHT", -(L.SIDE + L.BAR + 6), y)
    Look.Texture(r, "HIGHLIGHT", Look.COLOUR.gold, 0.08):SetAllPoints(r)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(L.ICON, L.ICON)
    r.icon:SetPoint("LEFT", r, "LEFT", 2, 0)
    r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.name = cell(r, c.name, L.NAME_W - 8, "text")
    r.kind = cell(r, c.type, L.TYPE_W - 8, "dim")
    r.held = cell(r, c.held, c.total - c.held - 10, "dim")
    r.total = cell(r, c.total, L.TOTAL_W, "gold", true)
    r:EnableMouseWheel(true)
    r:SetScript("OnMouseWheel", scroll)
    r:SetScript("OnEnter", function(self)
        if self.itemID then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetItemByID(self.itemID)
            GameTooltip:Show()
        end
    end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return r
end

-- The gold column names on a header bar, at the rows' x's.
local function header(page, y, c)
    local Look = ns.Look
    local head = CreateFrame("Frame", nil, page)
    head:SetHeight(L.HEAD)
    head:SetPoint("TOPLEFT", page, "TOPLEFT", L.SIDE, y)
    head:SetPoint("TOPRIGHT", page, "TOPRIGHT", -L.SIDE, y)
    Look.Texture(head, "BACKGROUND", Look.COLOUR.header):SetAllPoints(head)
    Look.Outline(head, Look.COLOUR.line)
    cell(head, c.name, L.NAME_W - 8, "gold"):SetText("Name")
    cell(head, c.type, L.TYPE_W - 8, "gold"):SetText("Type")
    cell(head, c.held, c.total - c.held - 10, "gold"):SetText("Held by")
    cell(head, c.total, L.TOTAL_W, "gold", true):SetText("Total")
end

local function searchBox(core, page, y)
    local Look = ns.Look
    box = CreateFrame("EditBox", nil, page)
    box:SetHeight(L.SEARCH_H)
    box:SetPoint("TOPLEFT", page, "TOPLEFT", L.SIDE, y)
    box:SetPoint("TOPRIGHT", page, "TOPRIGHT", -L.SIDE, y)
    box:SetAutoFocus(false)
    box:SetFont(Look.WORDS, 12, "")
    box:SetTextColor(Look.RGB("text"))
    box:SetTextInsets(8, 8, 0, 0)
    Look.Texture(box, "BACKGROUND", Look.COLOUR.well):SetAllPoints(box)
    Look.Outline(box, Look.COLOUR.line)
    local placeholder = Look.Text(box, Look.WORDS, 12, "dim")
    placeholder:SetPoint("LEFT", box, "LEFT", 8, 0)
    placeholder:SetText("Search names or types")
    box:SetScript("OnEscapePressed", box.ClearFocus)
    box:SetScript("OnEnterPressed", box.ClearFocus)
    box:SetScript("OnTextChanged", function(self)
        placeholder:SetShown(self:GetText() == "")
        offset = 0
        StockPage.Refresh(core)
    end)
end

-- Under the page's rows, `top` px down: the search box, the table to the page's foot, the hint.
-- The list is as wide as the window's page less its sides (Window.WIDTH and its PAD).
function StockPage.Build(core, page, top)
    local Look, W = ns.Look, ns.Window
    local c = StockPage.Columns(W.WIDTH - 2 * W.LAYOUT.PAD - 2 * L.SIDE)
    searchBox(core, page, top - L.GAP)
    local headTop = top - L.GAP - L.SEARCH_H - L.GAP
    header(page, headTop, c)
    local listTop = headTop - L.HEAD - 2
    local count = StockPage.Fit(page:GetHeight() + listTop - L.NOTE)
    for i = 1, count do
        rows[i] = row(page, listTop - (i - 1) * L.ITEM, c)
    end
    page:EnableMouseWheel(true)
    page:SetScript("OnMouseWheel", scroll)

    bar = Look.Slider(page, L.BAR, math.max(count, 1) * L.ITEM, 0, 1, 1, function(value)
        if not refreshing then
            offset = math.floor(value + 0.5)
            draw()
        end
    end, true)
    bar:SetPoint("TOPRIGHT", page, "TOPRIGHT", -L.SIDE, listTop)
    bar:EnableMouseWheel(true)  -- the bar takes the mouse, so the wheel over it is its own
    bar:SetScript("OnMouseWheel", scroll)

    empty = Look.Text(page, Look.WORDS, 12, "dim")
    empty:SetPoint("TOPLEFT", page, "TOPLEFT", L.SIDE + 4, listTop - 4)
    local hint = Look.Text(page, Look.WORDS, 10, "dim")
    hint:SetPoint("BOTTOMLEFT", page, "BOTTOMLEFT", L.SIDE + 4, 8)
    hint:SetText("Open each character's bank once to count it.")
end

-- Searches again with the box's text and redraws from the same place.
function StockPage.Refresh(core)
    if not box then
        return
    end
    found = core.StockRows(box:GetText())
    draw()
end

return StockPage
