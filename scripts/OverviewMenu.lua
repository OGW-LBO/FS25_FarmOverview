-- Adds the overview as a page to the in-game menu, behind the statistics.

OverviewMenu = {}

--- The menu may not be complete in the first frames.
OverviewMenu.MAX_ATTEMPTS = 60

OverviewMenu.page = nil
OverviewMenu.numAttempts = nil

function OverviewMenu.load()
    if FarmSync.getIsDedicatedServer() or g_client == nil then
        return
    end
    g_messageCenter:subscribeOneshot(MessageType.OWN_PLAYER_ENTERED, function()
        OverviewMenu.numAttempts = 0
    end, OverviewMenu)
end

function OverviewMenu.update()
    if OverviewMenu.numAttempts == nil or OverviewMenu.page ~= nil then
        return
    end

    OverviewMenu.numAttempts = OverviewMenu.numAttempts + 1
    local menu = g_inGameMenu
    if menu ~= nil and menu.pagingElement ~= nil and menu.pageFrames ~= nil then
        OverviewMenu.addPage(menu)
        OverviewMenu.numAttempts = nil
    elseif OverviewMenu.numAttempts >= OverviewMenu.MAX_ATTEMPTS then
        OverviewMenu.numAttempts = nil
        Logging.warning("[FarmOverview] The in-game menu is not available.")
    end
end

local function findIndex(list, condition)
    for i, entry in ipairs(list) do
        if condition(entry) then
            return i
        end
    end
    return nil
end

--- Moves an entry of a list directly behind or in front of another one.
local function moveEntry(list, isEntry, isAnchor, offset)
    local index = findIndex(list, isEntry)
    if index ~= nil and findIndex(list, isAnchor) ~= nil then
        local entry = table.remove(list, index)
        table.insert(list, findIndex(list, isAnchor) + offset, entry)
    end
end

--- Returns the page next to the new one and 1 to stand behind it or 0 to stand in front of it.
local function getAnchor(menu)
    local statistics = menu.pageTypeControllers[InGameMenuStatisticsFrame]
    if statistics ~= nil then
        return statistics, 1
    end
    return menu.pageSettings, 0
end

local function loadPage()
    local page = FarmOverviewPage.new()
    local previousGui = FocusManager.currentGui
    g_gui:loadGui(Utils.getFilename("gui/FarmOverviewPage.xml", FarmOverviewPage.MOD_DIRECTORY),
        FarmOverviewPage.NAME, page, true)
    if previousGui ~= nil then
        FocusManager:setGui(previousGui)
    end
    return page
end

function OverviewMenu.addPage(menu)
    local page = loadPage()
    local paging = menu.pagingElement
    menu.controlIDs[FarmOverviewPage.NAME] = nil
    menu[FarmOverviewPage.NAME] = page
    paging:addElement(page)
    menu:exposeControlsAsFields(FarmOverviewPage.NAME)

    local position = nil
    local anchor, offset = getAnchor(menu)
    if anchor ~= nil then
        moveEntry(paging.elements, function(element) return element == page end,
            function(element) return element == anchor end, offset)
        moveEntry(paging.pages, function(entry) return entry.element == page end,
            function(entry) return entry.element == anchor end, offset)
        local anchorIndex = findIndex(menu.pageFrames, function(frame) return frame == anchor end)
        position = anchorIndex ~= nil and anchorIndex + offset or nil
    end

    local pageIndex = findIndex(paging.pages, function(entry) return entry.element == page end)
    if pageIndex ~= nil then
        paging.pages[pageIndex].title = OverviewFormat.getText("fa_title", "Farm Overview")
    end
    paging:updateAbsolutePosition()
    paging:updatePageMapping()

    menu:registerPage(page, position, nil)
    menu:addPageTab(page, Utils.getFilename("images/menuIcon.dds", FarmOverviewPage.MOD_DIRECTORY),
        GuiUtils.getUVs({ 0, 0, 1024, 1024 }))
    menu:rebuildTabList()
    OverviewMenu.page = page
end

--- Console command: lists the pages of the in-game menu in their order.
function OverviewMenu:consoleCommandPrint()
    local menu = g_inGameMenu
    if menu == nil or menu.pageFrames == nil then
        return "The in-game menu is not available."
    end

    local names = {}
    for name, value in pairs(menu) do
        if type(name) == "string" and type(value) == "table" then
            names[value] = names[value] or name
        end
    end
    for i, frame in ipairs(menu.pageFrames) do
        print(string.format("  %2d. %s%s", i, names[frame] or tostring(frame.name),
            frame == OverviewMenu.page and "  <- farm overview" or ""))
    end
    return string.format("%d pages", #menu.pageFrames)
end
