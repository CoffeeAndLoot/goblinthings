local _, ns = ...

-- Every character's goods (spec 2026-11-23-stock-design.md): what each one's bags and bank
-- hold, and the account bank's, kept in GoblinThingsDB.stock for the whole account. Gear is
-- never recorded. A bank never opened is nil ("not seen"), never an empty table.
-- Pure: test/run.lua loads this file.
local Stock = {}
ns.Stock = Stock

Stock.GEAR = { [2] = true, [4] = true }  -- Enum.ItemClass Weapon and Armor
Stock.ACCOUNT = "Account bank"

local function isCount(n)
    return type(n) == "number" and n >= 1 and n == math.floor(n)
end

-- { [itemID] = count } with only number keys and whole positive counts; nil when not a table.
local function cleanCounts(t)
    if type(t) ~= "table" then
        return nil
    end
    for id, n in pairs(t) do
        if type(id) ~= "number" or not isCount(n) then
            t[id] = nil
        end
    end
    return t
end

-- The record with every part the right shape. Keeps the given table.
function Stock.Clean(stock)
    if type(stock) ~= "table" then
        stock = {}
    end
    local chars = type(stock.chars) == "table" and stock.chars or {}
    for realm, names in pairs(chars) do
        if type(realm) ~= "string" or type(names) ~= "table" then
            chars[realm] = nil
        else
            for name, char in pairs(names) do
                if type(name) ~= "string" or type(char) ~= "table" then
                    names[name] = nil
                else
                    char.bags = cleanCounts(char.bags) or {}
                    char.bank = cleanCounts(char.bank)
                end
            end
        end
    end
    stock.chars = chars
    stock.account = cleanCounts(stock.account)
    local items = type(stock.items) == "table" and stock.items or {}
    for id, item in pairs(items) do
        if type(id) ~= "number" or type(item) ~= "table" or type(item.name) ~= "string" or item.name == "" then
            items[id] = nil
        elseif type(item.icon) ~= "number" and type(item.icon) ~= "string" then
            item.icon = nil  -- SetTexture takes a file ID or a path, nothing else
        end
    end
    stock.items = items
    return stock
end

-- Slot entries { itemID, count, name, icon, quality, classID } -> counts, facts.
-- nil read, nil answer: the caller keeps what it had.
function Stock.Count(entries)
    if type(entries) ~= "table" then
        return nil, nil
    end
    local counts, facts = {}, {}
    for _, e in ipairs(entries) do
        local id = e.itemID
        if type(id) == "number" and isCount(e.count) and not Stock.GEAR[e.classID] then
            counts[id] = (counts[id] or 0) + e.count
            if type(e.name) == "string" and e.name ~= "" then  -- an uncached slot may name nothing
                facts[id] = { name = e.name, icon = e.icon, quality = e.quality }
            end
        end
    end
    return counts, facts
end

local function learn(stock, facts)
    for id, fact in pairs(facts or {}) do
        stock.items[id] = fact
    end
end

-- Replaces one place ("bags" or "bank") of one character whole.
function Stock.PutChar(stock, realm, name, place, counts, facts)
    if not counts then
        return
    end
    stock.chars[realm] = stock.chars[realm] or {}
    local char = stock.chars[realm][name] or { bags = {} }
    stock.chars[realm][name] = char
    char[place] = counts
    learn(stock, facts)
end

function Stock.PutAccount(stock, counts, facts)
    if not counts then
        return
    end
    stock.account = counts
    learn(stock, facts)
end

-- Drops the name, icon and quality of every item nobody holds.
function Stock.Prune(stock)
    local held = {}
    local function mark(counts)
        for id in pairs(counts or {}) do
            held[id] = true
        end
    end
    for _, names in pairs(stock.chars) do
        for _, char in pairs(names) do
            mark(char.bags)
            mark(char.bank)
        end
    end
    mark(stock.account)
    for id in pairs(stock.items) do
        if not held[id] then
            stock.items[id] = nil
        end
    end
end

local function label(name, realm, myRealm)
    if realm == myRealm then
        return name
    end
    return name .. " (" .. realm .. ")"
end

-- { { label, bags, bank, total } ... }: who holds itemID, largest first.
function Stock.Holders(stock, itemID, myRealm)
    local out = {}
    for realm, names in pairs(stock.chars) do
        for name, char in pairs(names) do
            local bags = char.bags[itemID] or 0
            local bank = char.bank and char.bank[itemID] or 0
            if bags + bank > 0 then
                out[#out + 1] = { label = label(name, realm, myRealm), bags = bags, bank = bank, total = bags + bank }
            end
        end
    end
    local account = stock.account and stock.account[itemID] or 0
    if account > 0 then
        out[#out + 1] = { label = Stock.ACCOUNT, bags = 0, bank = account, total = account }
    end
    table.sort(out, function(a, b)
        if a.total ~= b.total then
            return a.total > b.total
        end
        return a.label < b.label
    end)
    return out
end

-- The tooltip's { { left, right } ... }; a total only under two or more holders.
function Stock.Lines(stock, itemID, myRealm)
    local holders, lines, total = Stock.Holders(stock, itemID, myRealm), {}, 0
    for _, h in ipairs(holders) do
        local right = tostring(h.total)
        if h.bags > 0 and h.bank > 0 then
            right = string.format("%d (bags %d, bank %d)", h.total, h.bags, h.bank)
        end
        lines[#lines + 1] = { left = h.label, right = right }
        total = total + h.total
    end
    if #holders >= 2 then
        lines[#lines + 1] = { left = "Total", right = tostring(total) }
    end
    return lines
end

-- The Stock tab's rows: held items whose name holds text (plain, any case), by name.
function Stock.Search(stock, text, myRealm)
    local want = string.lower(type(text) == "string" and text or "")
    local rows = {}
    for id, item in pairs(stock.items) do
        local lower = string.lower(item.name)
        if want == "" or string.find(lower, want, 1, true) then
            local holders, parts, total = Stock.Holders(stock, id, myRealm), {}, 0
            for _, h in ipairs(holders) do
                parts[#parts + 1] = h.label .. " " .. h.total
                total = total + h.total
            end
            if total > 0 then
                rows[#rows + 1] = { itemID = id, name = item.name, icon = item.icon, quality = item.quality,
                    total = total, holders = table.concat(parts, ", "), lower = lower }
            end
        end
    end
    table.sort(rows, function(a, b)
        if a.lower ~= b.lower then
            return a.lower < b.lower
        end
        return a.itemID < b.itemID
    end)
    return rows
end

-- The stored key matching want in any case, or nil.
local function find(t, want)
    for key in pairs(t) do
        if string.lower(key) == want then
            return key
        end
    end
    return nil
end

-- Removes "name" (on myRealm) or "name-realm"; label, or nil and "self" / "unknown".
function Stock.Forget(stock, text, myRealm, myName)
    local name, realm = string.match(string.lower(text or ""), "^([^-]+)-(.+)$")
    if not name then
        name, realm = string.lower(text or ""), string.lower(myRealm)
    end
    local realmKey = find(stock.chars, realm)
    if not realmKey then
        return nil, "unknown"
    end
    local nameKey = find(stock.chars[realmKey], name)
    if not nameKey then
        return nil, "unknown"
    end
    if realmKey == myRealm and nameKey == myName then
        return nil, "self"
    end
    local names = stock.chars[realmKey]
    names[nameKey] = nil
    if next(names) == nil then
        stock.chars[realmKey] = nil
    end
    return label(nameKey, realmKey, myRealm)
end

return Stock
