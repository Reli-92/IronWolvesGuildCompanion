local ADDON, IWL = ...
local D = { lastEvent = "None observed", eventCount = 0 }
IWL.LootDiagnostics = D
local panel, lines = nil, {}
local watched = {
    "PARTY_LOOT_METHOD_CHANGED", "GROUP_ROSTER_UPDATE", "LOOT_OPENED",
    "LOOT_READY", "LOOT_CLOSED", "OPEN_MASTER_LOOT_LIST",
    "UPDATE_MASTER_LOOT_LIST", "LOOT_SLOT_CHANGED", "LOOT_SLOT_CLEARED",
}
local function SafeCall(fn, ...)
    if type(fn) ~= "function" then return "unavailable" end
    local ok, a, b, c = pcall(fn, ...)
    if not ok then return "error: " .. tostring(a) end
    return tostring(a) .. " / " .. tostring(b) .. " / " .. tostring(c)
end
local function MethodName(method)
    if type(method) ~= "number" or not Enum or type(Enum.LootMethod) ~= "table" then return "" end
    for key, value in pairs(Enum.LootMethod) do
        if value == method then return " (" .. tostring(key) .. ")" end
    end
    return " (unmapped numeric value)"
end
local function CreatePanel()
    panel = CreateFrame("Frame", "IronWolvesLootDiagnosticsFrame", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    panel:SetSize(600, 415)
    panel:SetPoint("CENTER")
    panel:SetFrameStrata("DIALOG")
    panel:SetMovable(true)
    panel:EnableMouse(true)
    panel:RegisterForDrag("LeftButton")
    panel:SetScript("OnDragStart", function(self) self:StartMoving() end)
    panel:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
    if panel.SetBackdrop then
        panel:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8",edgeFile="Interface\\Buttons\\WHITE8X8",edgeSize=2})
        panel:SetBackdropColor(0.035,0.035,0.035,0.98)
        panel:SetBackdropBorderColor(0.76,0.55,0.21,1)
    end
    local title = panel:CreateFontString(nil,"OVERLAY","GameFontNormalLarge")
    title:SetPoint("TOPLEFT",18,-17)
    title:SetText("IRON WOLVES  |  LOOT DIAGNOSTICS")
    local close = CreateFrame("Button",nil,panel,"UIPanelCloseButton")
    close:SetPoint("TOPRIGHT",-5,-5)
    for i=1,13 do
        local line = panel:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
        line:SetPoint("TOPLEFT",20,-46-(i-1)*24)
        line:SetWidth(560)
        line:SetJustifyH("LEFT")
        lines[i] = line
    end
    local refresh = CreateFrame("Button",nil,panel,"UIPanelButtonTemplate")
    refresh:SetSize(115,25)
    refresh:SetPoint("BOTTOMRIGHT",-15,12)
    refresh:SetText("Refresh")
    refresh:SetScript("OnClick",function() D:Refresh() end)
    panel:Hide()
end
function D:Refresh()
    if not panel or not panel:IsShown() then return end
    local legacy, party, raid, legacyErr = IWL:LootMethodDiagnostics()
    local modern, modernMaster, modernErr = IWL:ForeverLootMethodDiagnostics()
    local style = SafeCall(C_PartyInfo and C_PartyInfo.GetLootMethodStyle)
    local rows = {
        "WoW Forever client API values (read-only)",
        "C_PartyInfo.GetLootMethod: " .. tostring(modern) .. MethodName(modern),
        "C_PartyInfo second return: " .. tostring(modernMaster),
        "C_PartyInfo error: " .. tostring(modernErr),
        "C_PartyInfo.GetLootMethodStyle: " .. style,
        "Legacy GetLootMethod: " .. tostring(legacy) .. MethodName(legacy),
        "Legacy party master / raid master: " .. tostring(party) .. " / " .. tostring(raid),
        "Legacy API error: " .. tostring(legacyErr),
        "Master Looter recognized: " .. tostring(IWL:MasterLootActive()),
        "Player: " .. tostring(UnitName and UnitName("player")) .. " | Group leader: " .. tostring(UnitIsGroupLeader and UnitIsGroupLeader("player")),
        "Loot slots: " .. SafeCall(GetNumLootItems),
        "Last event: " .. tostring(self.lastEvent) .. " (" .. tostring(self.eventCount) .. " observed)",
        "No loot is assigned or modified by this window.",
    }
    for i,line in ipairs(lines) do line:SetText(rows[i] or "") end
end
function D:Show()
    if not panel then CreatePanel() end
    panel:Show()
    if IWL.WindowFocus and IWL.WindowFocus.Raise then IWL.WindowFocus:Raise(panel) end
    self:Refresh()
end
local listener=CreateFrame("Frame")
for _,event in ipairs(watched) do pcall(listener.RegisterEvent,listener,event) end
listener:SetScript("OnEvent",function(_,event,...)
    D.lastEvent=event
    D.eventCount=D.eventCount+1
    D:Refresh()
end)
