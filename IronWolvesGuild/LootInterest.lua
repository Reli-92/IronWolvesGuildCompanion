local ADDON, IWL = ...
local Interest = { queue = {}, seen = {}, states = {} }
IWL.LootInterest = Interest
local panel, current
local function resolveLink(itemID)
    local cached=IWL.db and IWL.db.items and (IWL.db.items[itemID] or IWL.db.items[tostring(itemID)])
    if type(cached)=="string" and cached:find("item:",1,true) then return cached end
    if C_Item and type(C_Item.GetItemInfo)=="function" then
        local ok,_,link=pcall(C_Item.GetItemInfo,itemID)
        if ok and type(link)=="string" and link:find("item:",1,true) then return link end
    end
    if type(GetItemInfo)=="function" then
        local ok,_,link=pcall(GetItemInfo,itemID)
        if ok and type(link)=="string" and link:find("item:",1,true) then return link end
    end
end
local choices = { {"Need",.2,.7,.25}, {"Off Spec",.85,.65,.2}, {"Disenchant",.65,.4,.9}, {"Pass",.65,.65,.65} }
local function build()
    if panel then return end
    panel=CreateFrame("Frame","IronWolvesLootInterestFrame",UIParent,BackdropTemplateMixin and "BackdropTemplate" or nil)
    panel:SetSize(410,255);panel:SetPoint("CENTER",0,170);panel:SetFrameStrata("FULLSCREEN_DIALOG")
    panel:SetMovable(true);panel:EnableMouse(true);panel:RegisterForDrag("LeftButton")
    panel:SetScript("OnDragStart",panel.StartMoving);panel:SetScript("OnDragStop",panel.StopMovingOrSizing)
    if panel.SetBackdrop then
        panel:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8",edgeFile="Interface\\Buttons\\WHITE8X8",edgeSize=2})
        panel:SetBackdropColor(.035,.025,.015,.98);panel:SetBackdropBorderColor(.77,.54,.17,1)
    end
    local title=panel:CreateFontString(nil,"OVERLAY","GameFontNormalLarge")
    title:SetPoint("TOP",0,-16);title:SetText("IRON WOLVES  |  LOOT INTEREST")
    panel.item=CreateFrame("Button",nil,panel)
    panel.item:SetSize(370,58);panel.item:SetPoint("TOP",0,-46)
    panel.item.text=panel.item:CreateFontString(nil,"OVERLAY","GameFontHighlight")
    panel.item.text:SetAllPoints();panel.item.text:SetJustifyH("CENTER")
    panel.item:SetScript("OnEnter",function(self)
        if not current then return end
        GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
        local link=resolveLink(current.itemID)
        local ok=false
        if link then ok=pcall(GameTooltip.SetHyperlink,GameTooltip,link) end
        if not ok then ok=pcall(GameTooltip.SetHyperlink,GameTooltip,"item:"..current.itemID) end
        if not ok then GameTooltip:AddLine("Item #"..current.itemID,1,.8,.3) end
        GameTooltip:Show()
    end)
    panel.item:SetScript("OnLeave",function() GameTooltip:Hide() end)
    panel.count=panel:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
    panel.count:SetPoint("TOP",0,-109)
    for i, entry in ipairs(choices) do
        local b=CreateFrame("Button",nil,panel,"UIPanelButtonTemplate")
        b:SetSize(175,30)
        b:SetPoint("TOPLEFT",25+((i-1)%2)*187,-134-math.floor((i-1)/2)*35)
        b:SetText(entry[1]);b:GetFontString():SetTextColor(entry[2],entry[3],entry[4])
        b:SetScript("OnClick",function()
            if not current then return end
            local response=current
            if response.locked or (response.deadline and time()>=response.deadline) then return end
            if response.choice == entry[1] then return end
            response.choice=entry[1]
            if IWL.Comms then IWL.Comms:Send("LR|"..response.id.."|"..entry[1],IsInRaid and IsInRaid() and "RAID" or "PARTY") end
            local S=IWL.Roll and IWL.Roll:Get()
            if S and S.id==response.id and S.master==IWL:Me() and S.status=="Setup" then
                S.responses=S.responses or {}; S.responses[IWL:Me()]=entry[1]
                if IWL.UI then IWL.UI:Refresh() end
            end
            Interest:ShowNext()
        end)
    end
    panel.timer=panel:CreateFontString(nil,"OVERLAY","GameFontNormal")
    panel.timer:SetPoint("BOTTOM",0,18)
    panel:SetScript("OnUpdate",function(self,elapsed)
        self.tick=(self.tick or 0)+elapsed
        if self.tick<0.3 then return end
        self.tick=0
        if not current then return end
        if current.locked or (current.deadline and time()>=current.deadline) then
            Interest:UpdateState(current.id,"LOCK",current.deadline)
        else
            local left=math.max(0,(current.deadline or time())-time())
            self.timer:SetText(("Time remaining %d:%02d"):format(math.floor(left/60),left%60))
        end
    end)
    local close=CreateFrame("Button",nil,panel,"UIPanelCloseButton")
    close:SetPoint("TOPRIGHT",-4,-4)
    close:SetScript("OnClick",function() panel:Hide() end) -- dismiss, do not imply Pass
    local ver=panel:CreateFontString(nil,"OVERLAY","GameFontDisableSmall")
    ver:SetPoint("BOTTOMRIGHT",-10,6);ver:SetText("v0.4.9.19 Beta")
    panel:Hide()
end
function Interest:ShowNext()
    if not IWL:IsIronWolvesMember() then return end
    build();current=self.queue[1]
    if not current then panel:Hide();return end
    local link=resolveLink(current.itemID)
    panel.item.text:SetText(link or current.name or ("Item #"..current.itemID))
    panel.count:SetText("Item 1 of "..#self.queue.."  •  "..(current.choice and ("Selected: "..current.choice.." (change anytime)") or "Choose your interest") )
    local left=math.max(0,(current.deadline or time())-time())
    panel.timer:SetText(("Time remaining %d:%02d"):format(math.floor(left/60),left%60))
    panel:Show();panel:Raise()
end
function Interest:Receive(sender,id,itemID,link,deadline)
    if not IWL:IsIronWolvesMember() or not id or not itemID then return end
    if self.seen[id] then
        for _,entry in ipairs(self.queue) do
            if entry.id==id and deadline and deadline>0 then entry.deadline=deadline end
        end
        return
    end
    if IWL.Permissions and IWL.Permissions:Can("loot_manage") then
        -- Council members still respond to loot if in the group, including the master.
    end
    self.seen[id]=true
    if type(link)=="string" and link:find("item:",1,true) then IWL.db.items[itemID]=link end
    self.queue[#self.queue+1]={id=id,itemID=itemID,deadline=(deadline and deadline>0) and deadline or (time()+120),name=(type(link)=="string" and link~="" and not link:find("item:",1,true)) and link or nil}
    if not current then self:ShowNext() end
end
function Interest:UpdateState(id,action,deadline)
    if not id then return end
    for i=#self.queue,1,-1 do
        local entry=self.queue[i]
        if entry.id==id then
            if action=="TIME" and deadline and deadline>0 then entry.deadline=deadline end
            if action=="LOCK" then
                entry.locked=true
                self.seen[id]="closed"
                table.remove(self.queue,i)
                if current==entry then current=nil end
            end
        end
    end
    if panel then self:ShowNext() end
end
function Interest:Cancel(id)
    if not id then return end
    for i=#self.queue,1,-1 do if self.queue[i].id==id then table.remove(self.queue,i) end end
    current=nil;self:ShowNext()
end
