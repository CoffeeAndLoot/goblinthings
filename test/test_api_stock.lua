-- luacheck: globals C_Container C_Item C_Bank Enum UnitName TooltipDataProcessor
-- luacheck: globals GameTooltip ItemRefTooltip issecretvalue
-- The Stock reads against stand-in game calls: which bags and bank tabs are read, what each
-- slot becomes, and which tooltips reach the hook.
return function(h)
    local function fresh()
        local ns = {}
        assert(loadfile("GoblinThings/API.lua"))("GoblinThings", ns)
        return ns.API
    end

    local asked
    -- Every bag holds one stack in slot 1: item ID = 100 + bag, 5 of them; item 102 is a sword.
    local function bags()
        asked = {}
        C_Container = {
            GetContainerNumSlots = function(bag)
                asked[#asked + 1] = bag
                return 2
            end,
            GetContainerItemInfo = function(bag, slot)
                if slot ~= 1 then
                    return nil
                end
                return { itemID = 100 + bag, stackCount = 5, itemName = "Item " .. bag, iconFileID = bag,
                    quality = 1 }
            end,
        }
        C_Item = { GetItemInfoInstant = function(id)
            return id, "Type", "Sub", "", 1, id == 102 and 2 or 7, 0
        end }
        Enum = { BankType = { Character = 0, Account = 2 }, TooltipDataType = { Item = 0 } }
    end

    local function clear()
        C_Container, C_Item, C_Bank, Enum = nil, nil, nil, nil
        UnitName, TooltipDataProcessor, GameTooltip, ItemRefTooltip = nil, nil, nil, nil
    end

    h.describe("API.StockBags", function()
        h.it("reads the backpack, four bags and the reagent bag, one entry per filled slot", function()
            bags()
            local out = fresh().StockBags()
            h.eq(table.concat(asked, ","), "0,1,2,3,4,5")
            h.eq(#out, 6)
            h.eq(out[1].itemID, 100)
            h.eq(out[1].count, 5)
            h.eq(out[1].name, "Item 0")
            h.eq(out[1].icon, 0)
            h.eq(out[1].quality, 1)
            h.eq(out[1].classID, 7)
            h.eq(out[3].classID, 2)
            clear()
        end)
        h.it("is no answer without the container calls", function()
            clear()
            h.eq(fresh().StockBags(), nil)
        end)
    end)

    h.describe("API.StockBank", function()
        local function bank(tabs, canView)
            bags()
            C_Bank = {
                FetchPurchasedBankTabData = function(kind)
                    return tabs[kind]
                end,
                CanViewBank = function(kind)
                    return kind == 2 and canView
                end,
            }
        end
        h.it("reads exactly the character bank's bought tabs", function()
            bank({ [0] = { { ID = 6 }, { ID = 7 } } }, false)
            local out = fresh().StockBank("character")
            h.eq(table.concat(asked, ","), "6,7")
            h.eq(#out, 2)
            h.eq(out[1].itemID, 106)
            clear()
        end)
        h.it("tabs that answer no slots are a closed bank: no answer", function()
            bank({ [0] = { { ID = 6 }, { ID = 7 } } }, false)
            C_Container.GetContainerNumSlots = function() return 0 end
            h.eq(fresh().StockBank("character"), nil)
            clear()
        end)
        h.it("no tabs is no answer", function()
            bank({ [0] = {} }, false)
            h.eq(fresh().StockBank("character"), nil)
            clear()
        end)
        h.it("reads the account bank only when the game lets it be viewed", function()
            bank({ [2] = { { ID = 15 } } }, false)
            h.eq(fresh().StockBank("account"), nil)
            bank({ [2] = { { ID = 15 } } }, true)
            local out = fresh().StockBank("account")
            h.eq(table.concat(asked, ","), "15")
            h.eq(out[1].itemID, 115)
            clear()
        end)
        h.it("is no answer without C_Bank", function()
            bags()
            h.eq(fresh().StockBank("character"), nil)
            clear()
        end)
    end)

    h.describe("API.ItemType", function()
        local function instant(itemType, subType)
            C_Item = { GetItemInfoInstant = function(id) return id, itemType, subType, "", 1, 7, 0 end }
        end
        h.it("is the item's subtype, or its type when the subtype is blank", function()
            instant("Tradeskill", "Leather")
            h.eq(fresh().ItemType(2318), "Leather")
            instant("Tradeskill", "")
            h.eq(fresh().ItemType(2318), "Tradeskill")
            instant("Tradeskill", nil)
            h.eq(fresh().ItemType(2318), "Tradeskill")
            clear()
        end)
        h.it("is nothing when the game names neither, or has no call", function()
            instant("", "")
            h.eq(fresh().ItemType(2318), nil)
            clear()
            h.eq(fresh().ItemType(2318), nil)
        end)
    end)

    h.describe("API.Me", function()
        -- Forever has one realm (GetRealmName answers blank, seen 2026-11-23) and names are a first
        -- name and a surname, unique across the region: UnitName's second return is the surname
        -- (Blizzard's Camelot/NameUtil.lua; HealMe's Core.lua keys characters the same way).
        h.it("is the first name and surname", function()
            UnitName = function(unit) return unit == "player" and "Coffee" or nil, "Beans" end
            h.eq(fresh().Me(), "Coffee Beans")
            clear()
        end)
        h.it("does not add a surname the name already carries", function()
            UnitName = function() return "Coffee Beans", "Beans" end
            h.eq(fresh().Me(), "Coffee Beans")
            clear()
        end)
        h.it("is the first name alone without a surname", function()
            for _, surname in ipairs({ "", false }) do
                UnitName = function() return "Coffee", surname or nil end
                h.eq(fresh().Me(), "Coffee")
            end
            clear()
        end)
        h.it("is nothing without a name", function()
            UnitName = function() return "" end
            h.eq(fresh().Me(), nil)
            clear()
            h.eq(fresh().Me(), nil)
        end)
    end)

    h.describe("API.HookItemTooltip", function()
        h.it("hands on the item ID for the game's two item tooltips only", function()
            Enum = { TooltipDataType = { Item = 0 } }
            local stored = {}
            TooltipDataProcessor = { AddTooltipPostCall = function(kind, fn)
                stored[#stored + 1] = { kind = kind, fn = fn }
            end }
            GameTooltip, ItemRefTooltip = {}, {}
            local seen = {}
            local API = fresh()
            h.eq(API.HookItemTooltip(function(tip, id) seen[#seen + 1] = { tip = tip, id = id } end), true)
            API.HookItemTooltip(function() end)
            h.eq(#stored, 1)
            h.eq(stored[1].kind, 0)
            stored[1].fn(GameTooltip, { id = 2318 })
            stored[1].fn(ItemRefTooltip, { id = 765 })
            stored[1].fn({}, { id = 1 })
            stored[1].fn(GameTooltip, { id = nil })
            stored[1].fn(GameTooltip, nil)
            h.eq(#seen, 2)
            h.eq(seen[1].tip, GameTooltip)
            h.eq(seen[1].id, 2318)
            h.eq(seen[2].id, 765)
            clear()
        end)
        h.it("without an ID in the data, reads the tooltip's own item link", function()
            Enum = { TooltipDataType = { Item = 0 } }
            local stored
            TooltipDataProcessor = { AddTooltipPostCall = function(_, fn) stored = fn end }
            local link = "|cffffffff|Hitem:2589::::::::|h[Linen Cloth]|h|r"
            GameTooltip = { GetItem = function() return "Linen Cloth", link end }
            ItemRefTooltip = {}
            local seen
            fresh().HookItemTooltip(function(_, id) seen = id end)
            stored(GameTooltip, {})
            h.eq(seen, 2589)
            clear()
        end)
        h.it("a hidden link in combat is no item, not an error", function()
            Enum = { TooltipDataType = { Item = 0 } }
            local stored
            TooltipDataProcessor = { AddTooltipPostCall = function(_, fn) stored = fn end }
            local secret = "|Hitem:2589::|h[Linen Cloth]|h"
            GameTooltip = { GetItem = function() return "?", secret end }
            ItemRefTooltip = {}
            issecretvalue = function(v) return v == secret end
            local called = false
            fresh().HookItemTooltip(function() called = true end)
            stored(GameTooltip, {})
            h.eq(called, false)
            _G.issecretvalue = nil  -- must not leak into the next suite
            clear()
        end)
        h.it("is false without the tooltip processor", function()
            clear()
            h.eq(fresh().HookItemTooltip(function() end), false)
        end)
    end)

    h.describe("API.AddTooltipLines", function()
        h.it("adds a double line each, then shows the tooltip again", function()
            local added, shown = {}, 0
            local tip = {
                AddDoubleLine = function(_, l, r, lr, lg, lb, rr, rg, rb)
                    added[#added + 1] = { l, r, lr, lg, lb, rr, rg, rb }
                end,
                Show = function() shown = shown + 1 end,
            }
            local API = fresh()
            API.AddTooltipLines(tip, { { left = "A", right = "1" }, { left = "Total", right = "2" } },
                { 1, 0.5, 0 }, { 1, 1, 1 })
            h.eq(#added, 2)
            h.eq(added[1][1], "A")
            h.eq(added[1][2], "1")
            h.eq(added[1][4], 0.5)
            h.eq(added[2][8], 1)
            h.eq(shown, 1)
            API.AddTooltipLines(tip, {}, { 1, 1, 1 }, { 1, 1, 1 })
            h.eq(shown, 1)
        end)
    end)
end
