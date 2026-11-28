local ADDON, IWL = ...
local Invite = {}
IWL.RollInvite = Invite
local frame, active, dismissed
local function MyNameMatches(n)
    if IWL:Norm(n) == IWL:Me() then return true end
    if type(n)=="string" and IWL:Norm(n:match("^(%S+)")) == IWL:Me() then return true end
    if IWL.IsOwnRosterCharacter and IWL:IsOwnRosterCharacter(n) then return true end
    return false
end
local function Build()
    if frame then return end
    frame = CreateFrame("Frame", "IronWolvesRollInvitation", UIParent,
        BackdropTemplateMixin and "BackdropTemplate" or nil)
    frame:SetSize(390, 205)
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, 150)
    frame:SetFrameStrata("FULLSCREEN_DIALOG")
    frame:SetMovable(true); frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    if frame.SetBackdrop then
        frame:SetBackdrop({ bgFile="Interface\\Buttons\\WHITE8X8", edgeFile="Interface\\Buttons\\WHITE8X8", edgeSize=2 })
        frame:SetBackdropColor(.035,.025,.015,.98)
        frame:SetBackdropBorderColor(.77,.54,.17,1)
    end
    local title = frame:CreateFontString(nil,"OVERLAY","GameFontNormalLarge")
    title:SetPoint("TOP",0,-14); title:SetText("IRON WOLVES  |  LOOT ROLL")
    frame.item = frame:CreateFontString(nil,"OVERLAY","GameFontHighlight")
    frame.item:SetPoint("TOP",0,-52); frame.item:SetWidth(350)
    frame.timer = frame:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
    frame.timer:SetPoint("TOP",0,-87)
    local function Button(label,x,cb)
        local b=CreateFrame("Button",nil,frame,"UIPanelButtonTemplate")
        b:SetSize(150,30); b:SetPoint("BOTTOM",x,19); b:SetText(label); b:SetScript("OnClick",cb)
        return b
    end
    frame.roll = Button("Roll 1-100",-83,function()
        if not active or active.used or time() > active.deadline then return end
        if not RandomRoll then IWL:Print("RandomRoll API unavailable."); return end
        active.used = true
        RandomRoll(1,100)
        frame.roll:Disable()
        frame.timer:SetText("Roll submitted; awaiting council result")
    end)
    frame.pass = Button("Pass",83,function()
        if active then active.used = true end
        frame:Hide()
    end)
    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -4, -4)
    close:SetScript("OnClick", function() dismissed = active and active.id or nil; frame:Hide() end)
    frame.version = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    frame.version:SetPoint("BOTTOMRIGHT", -10, 6)
    frame.version:SetText("v0.4.9.15 Beta")
    frame:SetScript("OnUpdate",function(self)
        if not active then return end
        local remaining=math.max(0,active.deadline-time())
        if remaining == 0 then self:Hide(); active=nil; return end
        if not active.used then self.timer:SetText("Time left: "..math.floor(remaining).." seconds") end
    end)
    frame:Hide()
end
function Invite:Receive(sender,id,itemID,deadline,round,category,names)
    if not IWL:IsIronWolvesMember() or not id or not itemID or not deadline then return end
    if deadline <= time() or deadline > time()+3600 then return end
    local selected=false
    for _,n in ipairs(names or {}) do if MyNameMatches(n) then selected=true; break end end
    if not selected then IWL:Print("Roll invite received, but this character was not selected. Names: "..table.concat(names or {}, ", ")); return end
    if active and active.id == id and active.round == round then return end
    Build()
    active={id=id,round=round,deadline=deadline,used=false}
    dismissed = nil
    if IWL.Comms and sender ~= IWL:Me() then
        local channel = IsInRaid and IsInRaid() and "RAID" or "PARTY"
        IWL.Comms:Send("LA|" .. tostring(id) .. "|" .. tostring(round), channel)
    end
    -- WoW Forever may not expose the legacy GetItemInfo global.
    -- Display the invitation even when item details are unavailable.
    local link
    if type(GetItemInfo) == "function" then
        local ok, _, resolvedLink = pcall(GetItemInfo, itemID)
        if ok then link = resolvedLink end
    end
    if not link and C_Item and type(C_Item.GetItemInfo) == "function" then
        local ok, _, resolvedLink = pcall(C_Item.GetItemInfo, itemID)
        if ok then link = resolvedLink end
    end
    frame.item:SetText((link or ("Item #"..itemID)).."  |  "..(category or "Primary"))
    frame.roll:Enable()
    frame:Show()
    frame:Raise()
    IWL:Print("Roll popup opened for "..tostring(id)..".")
end

function Invite:Reopen()
    if active and active.deadline > time() then
        Build(); dismissed = nil; frame:Show(); frame:Raise()
    else
        IWL:Print("No active loot invitation to reopen.")
    end
end
