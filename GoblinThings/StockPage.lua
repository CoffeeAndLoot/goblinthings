local _, ns = ...

-- The Stock tab's body (spec 2026-11-23-stock-design.md): under its one switch, a search box
-- and a list of every recorded item that matches, its total and who holds it. Draws and
-- decides nothing: core.StockRows(text) gives the rows (Stock.Search). Plain frames in the
-- game's own look. Fit and Clamp are pure; the rest makes frames only when called.
local StockPage = {}
ns.StockPage = StockPage

StockPage.SECTION = "Stock"
StockPage.LAYOUT = { SEARCH_H = 24, ITEM = 38, ICON = 26, NOTE = 22, GAP = 8, SIDE = 14 }
local L = StockPage.LAYOUT

-- Whole rows that fit `height` px of list.
function StockPage.Fit(height)
    return math.max(0, math.floor(height / L.ITEM))
end

-- The first row shown: from the top to the last full page.
function StockPage.Clamp(offset, total, shown)
    return math.max(0, math.min(offset, total - shown))
end

local box, empty, hint
local rows = {}     -- the row frames, top to bottom
local found = {}    -- the last search's rows
local offset = 0

local function draw()
    offset = StockPage.Clamp(offset, #found, #rows)
    for i, r in ipairs(rows) do
        local item = found[offset + i]
        r.itemID = item and item.itemID
        if item then
            r.icon:SetTexture(item.icon)
            r.name:SetText(item.name)
            r.total:SetText(tostring(item.total))
            r.holders:SetText(item.holders)
        end
        r:SetShown(item ~= nil)
    end
    empty:SetShown(#found == 0)
    empty:SetText(box:GetText() == "" and "Nothing counted yet." or "Nothing matches.")
end

local function scroll(_, delta)
    offset = offset - delta
    draw()
end

local function row(page, y)
    local Look = ns.Look
    local r = CreateFrame("Button", nil, page)
    r:SetHeight(L.ITEM)
    r:SetPoint("TOPLEFT", page, "TOPLEFT", L.SIDE, y)
    r:SetPoint("TOPRIGHT", page, "TOPRIGHT", -L.SIDE, y)
    Look.Texture(r, "HIGHLIGHT", Look.COLOUR.gold, 0.08):SetAllPoints(r)
    r.icon = r:CreateTexture(nil, "ARTWORK")
    r.icon:SetSize(L.ICON, L.ICON)
    r.icon:SetPoint("LEFT", r, "LEFT", 2, 0)
    r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    r.total = Look.Text(r, Look.WORDS, 13, "gold")
    r.total:SetJustifyH("RIGHT")
    r.total:SetPoint("TOPRIGHT", r, "TOPRIGHT", -6, -4)
    r.name = Look.Text(r, Look.WORDS, 13, "text")
    r.name:SetPoint("TOPLEFT", r.icon, "TOPRIGHT", 10, 2)
    r.name:SetPoint("RIGHT", r.total, "LEFT", -10, 0)
    r.holders = Look.Text(r, Look.WORDS, 10, "dim")
    r.holders:SetPoint("BOTTOMLEFT", r.icon, "BOTTOMRIGHT", 10, -2)
    r.holders:SetPoint("RIGHT", r, "RIGHT", -6, 0)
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

-- Under the page's rows, `top` px down: the search box, the list to the page's foot, the hint.
function StockPage.Build(core, page, top)
    local Look = ns.Look
    box = CreateFrame("EditBox", nil, page)
    box:SetHeight(L.SEARCH_H)
    box:SetPoint("TOPLEFT", page, "TOPLEFT", L.SIDE, top - L.GAP)
    box:SetPoint("TOPRIGHT", page, "TOPRIGHT", -L.SIDE, top - L.GAP)
    box:SetAutoFocus(false)
    box:SetFont(Look.WORDS, 12, "")
    box:SetTextColor(Look.RGB("text"))
    box:SetTextInsets(8, 8, 0, 0)
    Look.Texture(box, "BACKGROUND", Look.COLOUR.well):SetAllPoints(box)
    Look.Outline(box, Look.COLOUR.line)
    local placeholder = Look.Text(box, Look.WORDS, 12, "dim")
    placeholder:SetPoint("LEFT", box, "LEFT", 8, 0)
    placeholder:SetText("Search")
    box:SetScript("OnEscapePressed", box.ClearFocus)
    box:SetScript("OnEnterPressed", box.ClearFocus)
    box:SetScript("OnTextChanged", function(self)
        placeholder:SetShown(self:GetText() == "")
        offset = 0
        StockPage.Refresh(core)
    end)

    local listTop = top - L.GAP - L.SEARCH_H - L.GAP
    local count = StockPage.Fit(page:GetHeight() + listTop - L.NOTE)
    for i = 1, count do
        rows[i] = row(page, listTop - (i - 1) * L.ITEM)
    end
    page:EnableMouseWheel(true)
    page:SetScript("OnMouseWheel", scroll)

    empty = Look.Text(page, Look.WORDS, 12, "dim")
    empty:SetPoint("TOPLEFT", page, "TOPLEFT", L.SIDE + 4, listTop - 8)
    hint = Look.Text(page, Look.WORDS, 10, "dim")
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
