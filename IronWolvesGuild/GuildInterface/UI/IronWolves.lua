-- GPL-3.0-or-later.
local _, IWL = ...
local ns = IWL.GuildInterface
local W, UI, Panels = ns.Widgets, ns.UI, ns.CompanionPanels

local function available(action)
    return IWL:IsIronWolvesMember() and (not action.permission or IWL.Permissions:Can(action.permission))
end

local openingManager = false
local function fitManager(frame, host)
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", host)
    frame:SetScale(math.max(.1, math.min(1, host:GetWidth() / 540, host:GetHeight() / 595)))
end

local function unmountManager()
    local frame = IronWolvesLootFrame
    if not frame or not frame._iwlEmbedded then return end
    frame:Hide()
    frame._iwlEmbedded = nil
    frame:SetParent(UIParent)
    frame:ClearAllPoints()
    frame:SetPoint("CENTER")
    frame:SetScale(1)
    frame:SetFrameStrata("DIALOG")
    frame:SetMovable(true)
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    if frame._iwlBack then frame._iwlBack:Show() end
    for _, child in ipairs({frame:GetChildren()}) do
        if child._iwlClose then child:Show() end
    end
    table.insert(UISpecialFrames, frame:GetName())
end

local function lootManager(host)
    openingManager = true
    local ok, err = pcall(IWL.UI.Show, IWL.UI)
    openingManager = false
    if not ok then error(err) end
    local frame = IronWolvesLootFrame
    if not frame then return end
    frame._iwlEmbedded = true
    frame:SetParent(host)
    fitManager(frame, host)
    frame:SetFrameStrata(host:GetFrameStrata())
    frame:SetFrameLevel(host:GetFrameLevel() + 1)
    frame:SetMovable(false)
    frame:SetScript("OnDragStart", nil)
    frame:SetScript("OnDragStop", nil)
    if frame._iwlBack then frame._iwlBack:Hide() end
    for _, child in ipairs({frame:GetChildren()}) do
        if child._iwlClose then child:Hide() end
    end
    for i = #UISpecialFrames, 1, -1 do
        if UISpecialFrames[i] == frame:GetName() then table.remove(UISpecialFrames, i) end
    end
    host:SetScript("OnSizeChanged", function()
        if frame._iwlEmbedded then fitManager(frame, host) end
    end)
    frame:Show()
end

local function build(actions)
    return function(panel)
        local page = W.Page(panel)
        local view = {}
        local children, buttons = {}, {}
        local selected = 1
        local function selectAction(index, argument)
            local action = actions[index]
            if not available(action) then return end
            if action.launch then action.launch(); return end
            if index ~= selected and actions[selected].manager then unmountManager() end
            if children[selected] then children[selected].box:Hide() end
            selected = index
            local child = children[index]
            if not child then
                local box = action.manager and CreateFrame("Frame", nil, page.Body) or W.Box(page.Body)
                box:SetAllPoints()
                child = action.builder and action.builder(box) or {}
                child.box = box
                children[index] = child
            end
            child.box.character = IWL:Norm(argument)
            child.box:Show()
            if action.manager then lootManager(child.box) end
            if child.OnShow then child:OnShow() end
            view:Refresh()
        end
        for index, action in ipairs(actions) do
            local target = index
            local button = W.Button(page.Bar, action.label, function() selectAction(target) end, 92, {small = true})
            page:Left(button, 3)
            buttons[index] = button
        end
        function view:SelectIWL(index, argument) selectAction(index, argument) end
        function view:OnShow()
            local child = children[selected]
            selectAction(selected, child and child.box.character)
        end
        function view:OnHide()
            if actions[selected].manager then unmountManager() end
        end
        function view:Refresh()
            for index, action in ipairs(actions) do
                local button = buttons[index]
                button:SetShown(available(action))
                button:SetEnabled(index ~= selected)
            end
            local child = children[selected]
            if not available(actions[selected]) then
                if child then child.box:Hide() end
                if selected ~= 1 and available(actions[1]) then selectAction(1) end
                return
            end
            if child and child.box:IsVisible() and child.Refresh then child:Refresh() end
        end
        return view
    end
end

ns.L.TAB_IWL_GAMES = "Games"
ns.L.TAB_IWL_RAID = "Loot / Raid"
UI.RegisterTab("iwlgames", 11, "TAB_IWL_GAMES", build({
    {label = "Gem Blast scores", builder = Panels.Games},
    {label = "Gem Blast", launch = function() IWL.Games:ToggleGemGame(true) end},
    {label = "Iron Mines", launch = function() IWL.Games:ToggleMinesweeper(true) end},
    {label = "Wolf Solitaire", launch = function() IWL.Games:ToggleSolitaire(true) end},
}))
UI.RegisterTab("iwlraid", 12, "TAB_IWL_RAID", build({
    {label = "My Pity", builder = Panels.Pity},
    {label = "My Loot History", builder = function(box) return Panels.History(box, false) end},
    {label = "Guild Loot History", builder = function(box) return Panels.History(box, true) end, permission = "officer_dashboard"},
    {label = "Raid Teams", builder = Panels.Teams},
    {label = "Attendance", builder = Panels.Attendance},
    {label = "Loot Manager", manager = true, permission = "loot_manage"},
}))

local function open(tab, index, argument)
    UI.Show()
    UI.SelectTab(tab)
    local view = UI.TabView(tab)
    if view then view:SelectIWL(index, argument) end
end

local originalPity, originalHistory, originalManager = IWL.UI.ShowPity, IWL.UI.ShowHistory, IWL.UI.Show
local originalToggle, originalGemLeaderboard = IWL.UI.Toggle, IWL.Games.ToggleGemLeaderboard
function IWL.UI:ShowPity(name)
    if not UI.IsShown() and not IWL:CanViewGuildLootHistory() then name = nil end
    if not UI.IsShown() or not IWL:IsIronWolvesMember() then return originalPity(self, name) end
    open("iwlraid", 1, name)
end
function IWL.UI:ShowHistory(guild)
    if not UI.IsShown() or not IWL:IsIronWolvesMember() then return originalHistory(self, guild) end
    open("iwlraid", guild and IWL:CanViewGuildLootHistory() and 3 or 2)
end
function IWL.UI:Show()
    if openingManager then return originalManager(self) end
    if not UI.IsShown() or not IWL:IsIronWolvesMember() or not IWL.Permissions:Can("loot_manage") then
        unmountManager()
        return originalManager(self)
    end
    open("iwlraid", 6)
end
function IWL.UI:Toggle()
    if not UI.IsShown() or not IWL.Permissions:Can("loot_manage") then
        unmountManager()
        return originalToggle(self)
    end
    local frame = IronWolvesLootFrame
    if frame and frame._iwlEmbedded and frame:IsVisible() then
        local view = UI.TabView("iwlraid")
        if view then view:SelectIWL(1) end
    else
        self:Show()
    end
end
function IWL.Games:ToggleGemLeaderboard()
    if not UI.IsShown() then return originalGemLeaderboard(self) end
    open("iwlgames", 1)
end
function IWL.UI:RefreshCompanion()
    local view = UI.TabView("iwlraid")
    if view then view:Refresh() end
end
function IWL.Games:RefreshCompanion()
    local view = UI.TabView("iwlgames")
    if view then view:Refresh() end
end
