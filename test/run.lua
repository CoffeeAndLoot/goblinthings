-- Run from the repository root through lupa (see CLAUDE.md).
local harness = dofile("test/harness.lua")

-- Same (addonName, ns) the client passes, loaded in TOC order into one ns.
-- API.lua and Core.lua touch Blizzard globals, so they are not loaded here.
-- A missing module is a hard failure: a suite that silently skips proves nothing.
local modules = {
    { "Kinds", "GoblinThings/Kinds.lua" },
    { "Features", "GoblinThings/Features.lua" },
    { "Hands", "GoblinThings/Hands.lua" },
    { "Vendor", "GoblinThings/Vendor.lua" },
    { "Trainer", "GoblinThings/Trainer.lua" },
    { "Camera", "GoblinThings/Camera.lua" },
    { "Cinematics", "GoblinThings/Cinematics.lua" },
    { "Decline", "GoblinThings/Decline.lua" },
    { "Accept", "GoblinThings/Accept.lua" },
    { "Loot", "GoblinThings/Loot.lua" },
    { "TrackerSort", "GoblinThings/TrackerSort.lua" },
    { "MapData", "GoblinThings/MapData.lua" },
    { "MapInfo", "GoblinThings/MapInfo.lua" },
    { "MapPins", "GoblinThings/MapPins.lua" },
    { "Kills", "GoblinThings/Kills.lua" },
    { "QuestPlates", "GoblinThings/QuestPlates.lua" },
    { "Stock", "GoblinThings/Stock.lua" },
    { "Professions", "GoblinThings/Professions.lua" },
    { "Items", "GoblinThings/Items.lua" },
    { "Travel", "GoblinThings/Travel.lua" },
    { "Macro", "GoblinThings/Macro.lua" },
    { "Bar", "GoblinThings/Bar.lua" },
    { "Look", "GoblinThings/Look.lua" },
    { "Options", "GoblinThings/Options.lua" },
    { "Window", "GoblinThings/Window.lua" },
    { "StockPage", "GoblinThings/StockPage.lua" },
    { "MinimapButton", "GoblinThings/MinimapButton.lua" },
    { "MapReadout", "GoblinThings/MapReadout.lua" },
    { "MapEntrances", "GoblinThings/MapEntrances.lua" },
    { "KillsReadout", "GoblinThings/KillsReadout.lua" },
    { "PlateMarks", "GoblinThings/PlateMarks.lua" },
}

local ns = {}
local loaded = { ns = ns }
for i = 1, #modules do
    local name, path = modules[i][1], modules[i][2]
    loaded[name] = assert(loadfile(path))("GoblinThings", ns)
end

local suites = {
    "test/test_features.lua",
    "test/test_look.lua",
    "test/test_camera.lua",
    "test/test_options.lua",
    "test/test_hands.lua",
    "test/test_vendor.lua",
    "test/test_trainer.lua",
    "test/test_cinematics.lua",
    "test/test_decline.lua",
    "test/test_accept.lua",
    "test/test_loot.lua",
    "test/test_trackersort.lua",
    "test/test_mapdata.lua",
    "test/test_mapinfo.lua",
    "test/test_mappins.lua",
    "test/test_kills.lua",
    "test/test_questplates.lua",
    "test/test_stock.lua",
    "test/test_kinds.lua",
    "test/test_professions.lua",
    "test/test_items.lua",
    "test/test_travel.lua",
    "test/test_macro.lua",
    "test/test_bar.lua",
    "test/test_minimap.lua",
    "test/test_window.lua",
    "test/test_stockpage.lua",
    "test/test_api_tracker.lua",
    "test/test_api_accept.lua",
    "test/test_api_loot.lua",
    "test/test_api_trainer.lua",
    "test/test_api_map.lua",
    "test/test_api_xp.lua",
    "test/test_api_plates.lua",
    "test/test_api_stock.lua",
}

for i = 1, #suites do
    dofile(suites[i])(harness, loaded)
end

os.exit(harness.run())
