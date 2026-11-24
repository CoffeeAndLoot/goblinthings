return function(h, loaded)
    local StockPage = loaded.ns.StockPage
    local ITEM = StockPage.LAYOUT.ITEM

    h.describe("StockPage.Fit", function()
        h.it("is how many whole rows the list's height holds", function()
            h.eq(ITEM, 38)
            h.eq(StockPage.Fit(0), 0)
            h.eq(StockPage.Fit(-5), 0)
            h.eq(StockPage.Fit(ITEM * 8), 8)
            h.eq(StockPage.Fit(ITEM * 8 + ITEM - 1), 8)
        end)
    end)

    h.describe("StockPage.Clamp", function()
        h.it("keeps the scroll between the top and the last full page", function()
            h.eq(StockPage.Clamp(-1, 20, 8), 0)
            h.eq(StockPage.Clamp(50, 20, 8), 12)
            h.eq(StockPage.Clamp(4, 20, 8), 4)
            h.eq(StockPage.Clamp(3, 5, 8), 0)
        end)
    end)
end
