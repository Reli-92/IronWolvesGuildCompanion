local ADDON, IWL = ...
local C = IWL.Config
local UI = {}
IWL.UI = UI

local COLS, ROWS, BW, BH = 3, 7, 150, 20
local frame, pityFrame

local function SetBackdrop(f)
    -- Black iron panel, gold border. No dependencies on BackdropTemplateMixin.
    if f.SetBackdrop then
        f:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8", edgeFile="Interface\\Buttons\\WHITE8X8", edgeSize=2,
            insets={left=2,right=2,top=2,bottom=2}})
        f:SetBackdropColor(.025,.022,.018,1)
        f:SetBackdropBorderColor(.72,.48,.12,1)
    end
    local bg=f:CreateTexture(nil,"BACKGROUND",nil,-8)
    bg:SetTexture("Interface\\Buttons\\WHITE8X8")
    bg:SetAllPoints(f)
    bg:SetVertexColor(.025,.022,.018,1)
    local function edge(a,b,w,h)
        local t=f:CreateTexture(nil,"BORDER")
        t:SetTexture("Interface\\Buttons\\WHITE8X8")
        t:SetPoint(a,2*(a:find("RIGHT") and -1 or 1),2*(a:find("TOP") and -1 or 1))
        t:SetPoint(b,2*(b:find("RIGHT") and -1 or 1),2*(b:find("TOP") and -1 or 1))
        if w then t:SetWidth(w) end
        if h then t:SetHeight(h) end
        t:SetVertexColor(.72,.48,.12,1)
    end
    edge("TOPLEFT","TOPRIGHT",nil,2)
    edge("BOTTOMLEFT","BOTTOMRIGHT",nil,2)
    edge("TOPLEFT","BOTTOMLEFT",2,nil)
    edge("TOPRIGHT","BOTTOMRIGHT",2,nil)
end
local function GoldButton(b)
    b:SetNormalTexture("Interface\\Buttons\\WHITE8X8")
    b:GetNormalTexture():SetVertexColor(.17,.12,.045,1)
    b:SetHighlightTexture("Interface\\Buttons\\WHITE8X8","ADD")
    b:GetHighlightTexture():SetVertexColor(.4,.26,.07,.35)
    b:SetPushedTexture("Interface\\Buttons\\WHITE8X8")
    b:GetPushedTexture():SetVertexColor(.32,.22,.06,1)
    local fs=b:GetFontString();if fs then fs:SetTextColor(1,.78,.32) end
    return b
end

local function MakeButton(parent, text, width, onClick)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width, 22)
    b:SetText(text)
    b:SetScript("OnClick", onClick)
    return GoldButton(b)
end

local function FormatTime(s)
    return ("%d:%02d"):format(math.floor(s / 60), s % 60)
end

-- Resolve item metadata without assuming the client has cached every remote item.
local ITEM_COLORS = { [0]="ff9d9d9d", [1]="ffffffff", [2]="ff1eff00", [3]="ff0070dd", [4]="ffa335ee", [5]="ffff8000", [6]="ffe6cc80", [7]="ff00ccff" }
local function PityItemLink(itemID)
    local saved = IWL.db and IWL.db.items and (IWL.db.items[itemID] or IWL.db.items[tostring(itemID)])
    if type(saved)=="string" and saved:find("item:") then return saved end
    if C_Item and type(C_Item.GetItemInfo)=="function" then
        local ok, _, link = pcall(C_Item.GetItemInfo, itemID)
        if ok and type(link)=="string" and link:find("item:") then return link end
    end
    if type(GetItemInfo)=="function" then
        local ok, _, link = pcall(GetItemInfo, itemID)
        if ok and type(link)=="string" and link:find("item:") then return link end
    end
    return nil
end
local function PityItemText(itemID)
    local link = PityItemLink(itemID)
    if link then return link end
    local name = IWL:ItemDisplay(itemID)
    local quality
    if C_Item and type(C_Item.GetItemQualityByID)=="function" then
        local ok, q=pcall(C_Item.GetItemQualityByID,itemID)
        if ok and type(q)=="number" then quality=q end
    end
    if quality==nil and C_Item and type(C_Item.GetItemInfo)=="function" then
        local ok, _, _, q=pcall(C_Item.GetItemInfo,itemID)
        if ok and type(q)=="number" then quality=q end
    end
    if quality==nil and type(GetItemInfo)=="function" then
        local ok, _, _, q=pcall(GetItemInfo,itemID)
        if ok and type(q)=="number" then quality=q end
    end
    if quality==nil and C_Item and type(C_Item.RequestLoadItemDataByID)=="function" then
        pcall(C_Item.RequestLoadItemDataByID,itemID)
    end
    local hex=ITEM_COLORS[quality]
    return hex and ("|c"..hex..name.."|r") or name
end
local function ShowPityItemTooltip(row)
    if not row.itemID then return end
    GameTooltip:SetOwner(row,"ANCHOR_RIGHT")
    local link=PityItemLink(row.itemID)
    local ok=false
    if link then ok=pcall(GameTooltip.SetHyperlink,GameTooltip,link) end
    if not ok then ok=pcall(GameTooltip.SetHyperlink,GameTooltip,"item:"..tostring(row.itemID)) end
    if not ok and type(GameTooltip.SetItemByID)=="function" then
        ok=pcall(GameTooltip.SetItemByID,GameTooltip,row.itemID)
    end
    if not ok then
        GameTooltip:ClearLines()
        GameTooltip:AddLine(IWL:ItemDisplay(row.itemID),1,.82,.3)
        GameTooltip:AddLine("Item details unavailable until cached",.75,.75,.75)
    end
    GameTooltip:Show()
end

-- Officer window -----------------------------------------------------------------

function UI:Create()
    if frame then return frame end
    frame = CreateFrame("Frame", "IronWolvesLootFrame", UIParent, (BackdropTemplateMixin and "BackdropTemplate" or nil))
    frame:SetSize(540, 595)
    frame:SetPoint("CENTER")
    SetBackdrop(frame)
    frame:SetFrameStrata("DIALOG")
    frame:SetMovable(true)
    frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving)
    frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame:Hide()
    tinsert(UISpecialFrames, "IronWolvesLootFrame")

    local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOP", 0, -18)
    title:SetText("IRON WOLVES  |  LOOT MANAGER")
    title:SetTextColor(1,.78,.32)
    local crest=frame:CreateTexture(nil,"ARTWORK")
    crest:SetTexture("Interface\\AddOns\\IronWolvesGuild\\Textures\\IronWolvesGoldCrest")
    crest:SetSize(42,42);crest:SetPoint("TOPLEFT",12,-10)

    local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -6, -6)

    frame.version = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    frame.version:SetPoint("BOTTOMRIGHT", -10, 7)
    frame.version:SetText("v0.5.1")
    frame.queueText = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    frame.queueText:SetPoint("TOPLEFT", 26, -326)
    frame.queueText:SetWidth(488)
    frame.queueText:SetHeight(104)
    frame.queueText:SetJustifyH("LEFT")
    frame.queueText:SetJustifyV("TOP")
    frame.status = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    frame.status:SetPoint("TOPLEFT", 26, -53)
    frame.status:SetWidth(490)
    frame.status:SetJustifyH("LEFT")

    frame.hint = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    frame.hint:SetPoint("TOPLEFT", 26, -82)
    frame.hint:SetWidth(490)
    frame.hint:SetJustifyH("LEFT")

    frame.grid = {}
    for i = 1, COLS * ROWS do
        local col, row = (i - 1) % COLS, math.floor((i - 1) / COLS)
        local b = CreateFrame("Button", nil, frame)
        b:SetSize(BW, BH)
        b:SetPoint("TOPLEFT", 26 + col * (BW + 4), -96 - row * (BH + 2))
        b.text = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        b.text:SetAllPoints()
        b.text:SetJustifyH("LEFT")
        local rowbg=b:CreateTexture(nil,"BACKGROUND")
        rowbg:SetAllPoints();rowbg:SetTexture("Interface\\Buttons\\WHITE8X8")
        rowbg:SetVertexColor(.15,.105,.035,(row%2==0) and .8 or .5)
        b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        b:SetScript("OnClick", function(self) UI:OnGridClick(self.playerName) end)
        b:Hide()
        frame.grid[i] = b
    end

    frame.results = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    frame.results:SetPoint("TOPLEFT", 26, -255)
    frame.results:SetWidth(490)
    frame.results:SetHeight(66)
    frame.results:SetJustifyH("LEFT")
    frame.results:SetJustifyV("TOP")

    local R = IWL.Roll
    frame.btnAll     = MakeButton(frame, "Select All",    120, function() R:SelectAll() end)
    frame.btnClear   = MakeButton(frame, "Clear",         120, function() R:ClearEligible() end)
    frame.btnOpen    = MakeButton(frame, "Open Roll",     120, function() R:Open() end)
    frame.btnInterestExtend = MakeButton(frame, "+60s Interest",120,function() R:ExtendInterest() end)
    frame.btnInterestLock = MakeButton(frame, "Lock Interest",120,function() R:LockInterest("Council") end)
    frame.btnExtend  = MakeButton(frame, "+5 min",        120, function() R:Extend() end)
    frame.btnClose   = MakeButton(frame, "Close Now",     120, function() R:CloseNow() end)
    frame.btnReopen  = MakeButton(frame, "Reopen",        120, function() R:Extend() end)
    frame.btnConfirm = MakeButton(frame, "Confirm Award", 120, function() R:Confirm() end)
    frame.btnVoid    = MakeButton(frame, "Void Roll",     120, function() R:Void("voided from window") end)

    frame.btnPity = MakeButton(frame, "My Item Pity", 120, function() UI:ShowPity() end)
    frame.btnRoll = MakeButton(frame, "Roll 1-100", 120, function() if RandomRoll then RandomRoll(1,100) end end)
    frame.btnHistory = MakeButton(frame, "Recent Awards", 120, function() UI:ShowHistory() end)
    frame.btnCouncil = MakeButton(frame, "Loot Council", 120, function() UI:ShowCouncil() end)
    frame.btnCouncil:SetPoint("BOTTOMLEFT", 26, 112)
    frame.btnHelp = MakeButton(frame, "Help", 120, function() IWL:Print("Use /iwl help for all commands.") end)
    frame.btnInterestExtend:SetPoint("BOTTOMLEFT",152,112)
    frame.btnInterestLock:SetPoint("BOTTOMLEFT",278,112)
    local row1 = { frame.btnAll, frame.btnClear, frame.btnOpen, frame.btnExtend }
    local row2 = { frame.btnClose, frame.btnReopen, frame.btnConfirm, frame.btnVoid }
    for i, b in ipairs(row1) do b:SetPoint("BOTTOMLEFT", 26 + (i - 1) * 126, 52) end
    for i, b in ipairs(row2) do b:SetPoint("BOTTOMLEFT", 26 + (i - 1) * 126, 24) end

    for i, b in ipairs({frame.btnPity, frame.btnRoll, frame.btnHistory, frame.btnHelp}) do
        b:SetPoint("BOTTOMLEFT", 26 + (i-1)*126, 80)
    end
    local elapsed = 0
    frame:SetScript("OnShow", function() UI:Refresh() end)
    frame:SetScript("OnUpdate", function(_, dt)
        elapsed = elapsed + dt
        if elapsed >= 0.5 then elapsed = 0; UI:Refresh() end
    end)
    return frame
end

-- Blizzard-style raid roster Loot Council picker. Leadership controls selection.
local councilFrame
function UI:ShowCouncil()
    if not (IWL.Permissions and IWL.Permissions:Can("loot_manage")) then IWL:Print("Loot Council is restricted to the Iron King and appointed members."); return end
    if not councilFrame then
        councilFrame = CreateFrame("Frame", "IronWolvesLootCouncilFrame", UIParent, (BackdropTemplateMixin and "BackdropTemplate" or nil))
        councilFrame:SetSize(360, 440)
        councilFrame:SetPoint("CENTER", 330, 0)
        SetBackdrop(councilFrame)
        councilFrame:SetFrameStrata("DIALOG")
        councilFrame:SetMovable(true)
        councilFrame:EnableMouse(true)
        councilFrame:RegisterForDrag("LeftButton")
        councilFrame:SetScript("OnDragStart", councilFrame.StartMoving)
        councilFrame:SetScript("OnDragStop", councilFrame.StopMovingOrSizing)
        local title = councilFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOP", 0, -18)
        title:SetText("Loot Council")
        local close = CreateFrame("Button", nil, councilFrame, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", -6, -6)
        councilFrame.note = councilFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        councilFrame.note:SetPoint("TOPLEFT", 18, -48)
        councilFrame.note:SetWidth(320)
        councilFrame.note:SetJustifyH("LEFT")
        councilFrame.note:SetText("Leadership selects council members from the current group. Selections are local to this client in this beta.")
        councilFrame.entries = {}
        for i = 1, 12 do
            local b = MakeButton(councilFrame, "", 305, function(self)
                if IWL:GuildRankIndex(IWL:Me()) ~= 0 then IWL:Print("Only the Iron King can appoint Loot Council members."); return end
                local n = self.memberName
                if not n then return end
                if not (IWL:GuildRankIndex(n) and IWL:GuildRankIndex(n) <= 3) then
                    IWL:Print(n .. " must be an Iron Wolves officer to join Loot Council.")
                    return
                end
                IWL.db.council[n] = not IWL.db.council[n] or nil
                IWL:Audit("council_selection", {member=n, selected=IWL.db.council[n] == true})
                if IWL.Comms and IWL.Comms.BroadcastCouncil then IWL.Comms:BroadcastCouncil() end
                UI:RefreshCouncil()
                UI:Refresh()
            end)
            b:SetPoint("TOPLEFT", 25, -94 - (i-1)*26)
            councilFrame.entries[i] = b
        end
        tinsert(UISpecialFrames, "IronWolvesLootCouncilFrame")
    end
    councilFrame:Show();if IWL.WindowFocus then IWL.WindowFocus:Register(councilFrame);IWL.WindowFocus:Raise(councilFrame) end
    self:RefreshCouncil()
end

function UI:RefreshCouncil()
    if not councilFrame or not councilFrame:IsShown() then return end
    local names = IWL:GetGroupNames()
    for i, b in ipairs(councilFrame.entries) do
        local n = names[i]
        b.memberName = n
        if n then
            local selected = IWL:IsCouncil(n)
            b:SetText((selected and "[X] " or "[  ] ") .. n .. " - " .. IWL:GuildRankLabel(n) .. (IWL:GuildRankIndex(n) == nil and " (awaiting guild data)" or (IWL:IsOfficer(n) and "" or " (not officer)")))
            b:Show()
            if IWL:GuildRankIndex(IWL:Me()) == 0 then b:Enable() else b:Disable() end
        else b:Hide() end
    end
end

function UI:Show()
    if not (IWL.Permissions and IWL.Permissions:Can("loot_manage")) then IWL:Print("Loot Manager is restricted to the Iron King and appointed Loot Council members."); return end
    self:Create()
    frame:Show();if IWL.WindowFocus then IWL.WindowFocus:Register(frame);IWL.WindowFocus:Raise(frame) end
end

function UI:Toggle()
    if not (IWL.Permissions and IWL.Permissions:Can("loot_manage")) then IWL:Print("Loot Manager is restricted to the Iron King and appointed Loot Council members."); return end
    self:Create()
    if frame:IsShown() then frame:Hide() else frame:Show();if IWL.WindowFocus then IWL.WindowFocus:Register(frame);IWL.WindowFocus:Raise(frame) end end
end

function UI:OnGridClick(name)
    if not name then return end
    local S = IWL.Roll:Get()
    if not S then IWL:Print("Start a roll first: /iwl start [shift-click item]"); return end
    if S.status ~= "Setup" then IWL:Print("Eligibility is locked once rolling has opened."); return end
    IWL.Roll:SetEligible(name, not S.participants[name])
end

local function ResultLines(S)
    local rows = {}
    for _, name in ipairs(S.order) do
        local p = S.participants[name]
        rows[#rows + 1] = { name = name, p = p }
    end
    table.sort(rows, function(a, b)
        local ta, tb = a.p.active and a.p.total or -1, b.p.active and b.p.total or -1
        if ta ~= tb then return ta > tb end
        return a.name < b.name
    end)
    local lines = {}
    for i, r in ipairs(rows) do
        if i > 12 then lines[#lines + 1] = ("... and %d more"):format(#rows - 12) break end
        local p = r.p
        local tag = (p.guest and (p.pityAuth and " |cffffcc00[guest+pity]|r" or " |cffffcc00[guest]|r")) or ""
        local text
        if not p.active then
            text = "|cff808080" .. r.name .. " (not in reroll)|r"
        elseif p.roll then
            text = ("%s  %d + %d pity = |cff00ff00%d|r%s"):format(r.name, p.roll, p.pity or 0, p.total, tag)
            if S.provisional == r.name then text = "|cffffff00>|r " .. text end
        else
            text = ("|cffaaaaaa%s  waiting for roll|r%s"):format(r.name, tag)
        end
        lines[#lines + 1] = text
    end
    return table.concat(lines, "\n")
end

function UI:Refresh()
    self:RefreshCouncil()
    if pityFrame and pityFrame:IsShown() then self:RefreshPity() end
    if not frame or not frame:IsShown() then return end
    local S = IWL.Roll:Get()
    if S and S.master==IWL:Me() then IWL.Roll:CheckInterestDeadline() end
    if frame.queueText and IWL.LootBridge then
        local items = IWL.LootBridge:QueueList()
        local text = "LOOT QUEUE (" .. #items .. ")"
        for i = 1, math.min(5, #items) do
            text = text .. "\n" .. (items[i].active and "Active: " or "Next: ") .. items[i].link
        end
        if #items > 5 then text = text .. "\n+" .. (#items-5) .. " more queued" end
        frame.queueText:SetText(text)
    end

    -- Grid: group members plus anyone already picked.
    local names, seen = {}, {}
    for _, n in ipairs(IWL:GetGroupNames()) do names[#names + 1] = n; seen[n] = true end
    if S then
        for _, n in ipairs(S.order) do
            if not seen[n] then names[#names + 1] = n; seen[n] = true end
        end
    end
    table.sort(names)
    for i, b in ipairs(frame.grid) do
        local n = names[i]
        if n then
            local p = S and S.participants[n]
            b.playerName = n
            local color = "|cffffffff"
            for _, unit in ipairs(IWL:GetGroupUnits()) do
                if UnitExists(unit) and IWL:Norm(UnitName(unit)) == IWL:Norm(n) then
                    local _, classToken = UnitClass(unit)
                    local cc = classToken and RAID_CLASS_COLORS and RAID_CLASS_COLORS[classToken]
                    if cc then color = ("|cff%02x%02x%02x"):format(math.floor(cc.r*255+.5), math.floor(cc.g*255+.5), math.floor(cc.b*255+.5)) end
                    break
                end
            end
            local prefix = p and (p.guest and "|cffffcc00[G]|r [x] " or "[x] ") or "[  ] "
            local response = S and S.responses and S.responses[n]
            local label = response and (" ["..response.."]") or (S and " [Waiting]" or "")
            b.text:SetText(prefix .. color .. n .. "|r" .. label)
            b:Show()
        else
            b.playerName = nil
            b:Hide()
        end
    end

    if not S then
        frame.status:SetText("No roll in progress." .. ((IWL.LootBridge and #IWL.LootBridge.pending > 0) and ("  |  Queued drops: " .. #IWL.LootBridge.pending) or ""))
        frame.hint:SetText("Open a Master Loot window to prepare a roll automatically.")
        frame.results:SetText("")
    else
        local line = ("%s  |  %s  |  %s"):format(S.itemLink, S.category, S.status)
        if S.round > 1 then line = line .. ("  |  reroll round %d"):format(S.round) end
        if S.status == "Rolling" then line = line .. ("  |  time left %s"):format(FormatTime(IWL.Roll:TimeLeft())) end
        if S.status == "Setup" then
            local received,total=0,0
            for _,n in ipairs(IWL:GetGroupNames()) do
                total=total+1
                if S.responses and S.responses[n] then received=received+1 end
            end
            line=line..("  |  responses %d/%d"):format(received,total)
            line=line..(S.interestLocked and "  |  LOCKED" or ("  |  interest %s"):format(FormatTime(IWL.Roll:InterestLeft())))
        end
        frame.status:SetText(line)
        local hints = {
            Setup   = "Members choose Need / Off Spec / Disenchant / Pass first. Council selects eligible rollers, then Open Roll.",
            Rolling = "Selected members receive a roll invitation. The first valid Blizzard roll counts.",
            Review  = "Verify eligibility, rolls and pity, then Confirm Award. Reopen if a roll was missed for a technical reason.",
        }
        frame.hint:SetText(hints[S.status] or "")
        frame.results:SetText(ResultLines(S))
    end

    local setup   = (S and S.status == "Setup") and true or false
    local rolling = (S and S.status == "Rolling") and true or false
    local review  = (S and S.status == "Review") and true or false
    local officer = IWL:CanManageEligibility(IWL:Me())
    local council = IWL:CanManageEligibility(IWL:Me())
    frame.btnInterestExtend:SetShown(council)
    frame.btnInterestLock:SetShown(council)
    frame.btnInterestExtend:SetEnabled(setup and not S.interestLocked and S.master==IWL:Me())
    frame.btnInterestLock:SetEnabled(setup and not S.interestLocked and S.master==IWL:Me())
    frame.btnAll:SetShown(council)
    frame.btnClear:SetShown(council)
    frame.btnOpen:SetShown(officer)
    frame.btnExtend:SetShown(officer)
    frame.btnClose:SetShown(officer)
    frame.btnReopen:SetShown(officer)
    frame.btnConfirm:SetShown(officer)
    frame.btnVoid:SetShown(officer)
    frame.btnAll:SetEnabled(setup)
    frame.btnClear:SetEnabled(setup)
    frame.btnOpen:SetEnabled(setup and S ~= nil and S.order ~= nil and #S.order > 0)
    frame.btnExtend:SetEnabled(rolling)
    frame.btnClose:SetEnabled(rolling)
    frame.btnReopen:SetEnabled(review)
    frame.btnConfirm:SetEnabled(review and S ~= nil and S.provisional ~= nil)
    frame.btnVoid:SetEnabled(S ~= nil)
    frame.btnRoll:SetEnabled(S ~= nil and S.status == "Rolling")
end

-- WoW addons cannot write arbitrary CSV files to the operating system.
-- Export is a selectable text box; copy to a .csv file outside the game.
local historyFrame, historyFilter, exportFrame
local function CSVField(value)
    local v = tostring(value == nil and "" or value)
    v = v:gsub("[\r\n]", " "):gsub('"', '""')
    return '"' .. v .. '"'
end

function IWL:HistoryCSV()
    local lines = {'"Date","Instance","Instance Type","Difficulty","Instance ID","Item ID","Item","Winner","Category","Roll","Pity","Total","Confirmed By","Session ID"'}
    for _, r in ipairs(self.db.history or {}) do
        local row = {
            date("%Y-%m-%d %H:%M:%S", r.time or time()), r.instance or "Unknown (legacy)",
            r.instanceType or "", r.difficulty or "", r.instanceID or "",
            r.itemID or "", (r.itemLink or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""),
            r.winner, r.category, r.roll, r.pity, r.total, r.confirmedBy, r.id,
        }
        for i = 1, 14 do row[i] = CSVField(row[i]) end
        lines[#lines+1] = table.concat(row, ",")
    end
    return table.concat(lines, "\n")
end

function UI:ShowExport()
    if not exportFrame then
        exportFrame = CreateFrame("Frame", "IronWolvesLootExportFrame", UIParent, (BackdropTemplateMixin and "BackdropTemplate" or nil))
        exportFrame:SetSize(650, 410)
        exportFrame:SetPoint("CENTER", 80, 0)
        SetBackdrop(exportFrame)
        exportFrame:SetFrameStrata("FULLSCREEN_DIALOG")
        exportFrame:EnableMouse(true)
        local title = exportFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOP", 0, -18)
        title:SetText("Loot History - CSV Export")
        local close = CreateFrame("Button", nil, exportFrame, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", -5, -5)
        local note = exportFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        note:SetPoint("TOPLEFT", 20, -47)
        note:SetText("Ctrl+A, Ctrl+C; paste into a text editor and save as loot-history.csv. Export contains all locally saved awards.")
        note:SetWidth(605)
        note:SetJustifyH("LEFT")
        local scroll = CreateFrame("ScrollFrame", "IronWolvesLootCSVScroll", exportFrame, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", 20, -85)
        scroll:SetPoint("BOTTOMRIGHT", -43, 20)
        local edit = CreateFrame("EditBox", nil, scroll)
        edit:SetMultiLine(true)
        edit:SetAutoFocus(false)
        edit:SetFontObject("ChatFontNormal")
        edit:SetWidth(570)
        edit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        scroll:SetScrollChild(edit)
        exportFrame.edit = edit
        tinsert(UISpecialFrames, "IronWolvesLootExportFrame")
    end
    exportFrame.edit:SetText(IWL:HistoryCSV())
    exportFrame.edit:HighlightText()
    exportFrame:Show();if IWL.WindowFocus then IWL.WindowFocus:Register(exportFrame);IWL.WindowFocus:Raise(exportFrame) end
    exportFrame.edit:SetFocus()
end

function UI:ShowHistory()
    if not historyFrame then
        historyFrame = CreateFrame("Frame", "IronWolvesLootHistoryFrame", UIParent, (BackdropTemplateMixin and "BackdropTemplate" or nil))
        historyFrame:SetSize(580, 500)
        historyFrame:SetPoint("CENTER", 130, 0)
        SetBackdrop(historyFrame)
        historyFrame:SetFrameStrata("DIALOG")
        historyFrame:SetMovable(true)
        historyFrame:EnableMouse(true)
        historyFrame:RegisterForDrag("LeftButton")
        historyFrame:SetScript("OnDragStart", historyFrame.StartMoving)
        historyFrame:SetScript("OnDragStop", historyFrame.StopMovingOrSizing)
        local title = historyFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOP", 0, -18)
        title:SetText("Iron Wolves - Loot History")
        local close = CreateFrame("Button", nil, historyFrame, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", -5, -5)
        historyFrame.filter = CreateFrame("EditBox", nil, historyFrame, "InputBoxTemplate")
        historyFrame.filter:SetSize(265, 24)
        historyFrame.filter:SetPoint("TOPLEFT", 30, -52)
        historyFrame.filter:SetAutoFocus(false)
        historyFrame.filter:SetScript("OnTextChanged", function() UI:RefreshHistory() end)
        historyFrame.filter:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
        MakeButton(historyFrame, "Export CSV", 125, function() UI:ShowExport() end):SetPoint("TOPRIGHT", -32, -53)
        local scroll = CreateFrame("ScrollFrame", "IronWolvesLootHistoryScroll", historyFrame, "UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT", 25, -100)
        scroll:SetPoint("BOTTOMRIGHT", -43, 22)
        local body = scroll:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        body:SetWidth(490)
        body:SetJustifyH("LEFT")
        body:SetJustifyV("TOP")
        local holder = CreateFrame("Frame", nil, scroll)
        holder:SetWidth(490)
        holder:SetHeight(350)
        body:SetPoint("TOPLEFT", holder, "TOPLEFT")
        scroll:SetScrollChild(holder)
        historyFrame.body = body
        historyFrame.holder = holder
        tinsert(UISpecialFrames, "IronWolvesLootHistoryFrame")
    end
    historyFrame:Show();if IWL.WindowFocus then IWL.WindowFocus:Register(historyFrame);IWL.WindowFocus:Raise(historyFrame) end
    self:RefreshHistory()
end

function UI:RefreshHistory()
    if not historyFrame then return end
    local filter = (historyFrame.filter:GetText() or ""):lower()
    local groups, keys = {}, {}
    for _, r in ipairs(IWL.db.history or {}) do
        local name = r.instance or "Unknown (legacy)"
        if filter == "" or name:lower():find(filter, 1, true) then
            if not groups[name] then groups[name] = {}; keys[#keys+1] = name end
            groups[name][#groups[name]+1] = r
        end
    end
    table.sort(keys)
    local lines = {}
    for _, name in ipairs(keys) do
        lines[#lines+1] = "|cffffd100" .. name .. " (" .. #groups[name] .. ")|r"
        for i = #groups[name], 1, -1 do
            local r = groups[name][i]
            lines[#lines+1] = ("  %s  %s  -> %s (%s)"):format(date("%m/%d %H:%M", r.time or time()), r.itemLink or IWL:ItemDisplay(r.itemID), r.winner or "?", r.category or "?")
        end
        lines[#lines+1] = " "
    end
    if #lines == 0 then lines[1] = "No awards recorded for this instance." end
    historyFrame.body:SetText(table.concat(lines, "\n"))
    historyFrame.holder:SetHeight(math.max(350, historyFrame.body:GetStringHeight() + 20))
end

-- Member pity window -------------------------------------------------------------

function UI:ShowPity(name)
    if not pityFrame then
        pityFrame = CreateFrame("Frame", "IronWolvesLootPityFrame", UIParent, (BackdropTemplateMixin and "BackdropTemplate" or nil))
        pityFrame:SetSize(380, 420)
        pityFrame:SetPoint("CENTER", 200, 0)
        SetBackdrop(pityFrame)
        pityFrame:SetFrameStrata("DIALOG")
        pityFrame:SetMovable(true)
        pityFrame:EnableMouse(true)
        pityFrame:RegisterForDrag("LeftButton")
        pityFrame:SetScript("OnDragStart", pityFrame.StartMoving)
        pityFrame:SetScript("OnDragStop", pityFrame.StopMovingOrSizing)
        tinsert(UISpecialFrames, "IronWolvesLootPityFrame")
        pityFrame.title = pityFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        pityFrame.title:SetPoint("TOP", 0, -18)
        local close = CreateFrame("Button", nil, pityFrame, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", -6, -6)
        pityFrame.body = pityFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        pityFrame.body:SetPoint("TOPLEFT", 26, -50)
        pityFrame.body:SetWidth(330)
        pityFrame.body:SetHeight(350)
        pityFrame.body:SetJustifyH("LEFT")
        pityFrame.body:SetJustifyV("TOP")
        pityFrame.itemRows = {}
        for i=1, 20 do
            local row = CreateFrame("Button", nil, pityFrame)
            row:SetSize(330, 17)
            row:SetPoint("TOPLEFT", 26, -50-(i-1)*17)
            row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            row.text:SetAllPoints()
            row.text:SetJustifyH("LEFT")
            row:SetScript("OnEnter", ShowPityItemTooltip)
            row:SetScript("OnLeave", function() GameTooltip:Hide() end)
            row:Hide()
            pityFrame.itemRows[i]=row
        end
    end
    pityFrame.historyMode = false
    pityFrame.who = IWL:Norm(name) or IWL:Me()
    pityFrame:Show();if IWL.WindowFocus then IWL.WindowFocus:Register(pityFrame);IWL.WindowFocus:Raise(pityFrame) end
    self:RefreshPity()
end

function UI:RefreshPity()
    if pityFrame.historyMode then return end
    local who = pityFrame.who
    pityFrame.title:SetText(who .. " - Item Pity")
    local list = IWL:PityList(who)
    for _, row in ipairs(pityFrame.itemRows or {}) do row.itemID=nil;row:Hide() end
    if #list == 0 then
        pityFrame.body:SetText("No pity recorded yet.\n\nPity is +" .. C.PITY_STEP .. " each time you roll on a specific item and lose, up to +" .. C.PITY_CAP .. ".")
        return
    end
    local lines = {}
    for i, e in ipairs(list) do
        if i > 20 then lines[#lines + 1] = ("... and %d more"):format(#list - 20) break end
        lines[#lines + 1] = ("%s   |cff00ff00+%d|r"):format(IWL:ItemDisplay(e.itemID), e.value)
    end
    pityFrame.body:SetText("")
    for i, e in ipairs(list) do
        if i > #(pityFrame.itemRows or {}) then break end
        local row=pityFrame.itemRows[i]
        row.itemID=e.itemID
        row.text:SetText(("%s   |cff00ff00+%d|r"):format(PityItemText(e.itemID),e.value))
        row:Show()
    end
end


-- Blizzard-style minimap launcher and optional instance-entry invitation.
-- Uses built-in textures and APIs; no external minimap library required.
local minimapButton
local promptFrame
local lastInstanceKey
local pendingInstanceKey

local function InstanceKey()
    if type(IsInInstance) ~= "function" then return nil end
    local inside, kind = IsInInstance()
    if not inside or (kind ~= "party" and kind ~= "raid") then return nil end
    local name, _, _, _, _, _, _, instanceID = GetInstanceInfo()
    return tostring(instanceID or name or kind) .. ":" .. kind, kind, name
end

local function PositionMinimapButton()
    if not minimapButton or not Minimap then return end
    local angle = math.rad(IWL.db.minimapAngle or 225)
    minimapButton:ClearAllPoints()
    minimapButton:SetPoint("CENTER", Minimap, "CENTER", math.cos(angle) * 80, math.sin(angle) * 80)
end

function UI:InitMinimap()
    if minimapButton or not Minimap or not IWL.db then return end
    minimapButton = CreateFrame("Button", "IronWolvesLootMinimapButton", Minimap)
    minimapButton:SetSize(32, 32)
    minimapButton:SetFrameStrata("MEDIUM")
    minimapButton:SetFrameLevel(Minimap:GetFrameLevel() + 8)
    minimapButton:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    minimapButton:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    local border = minimapButton:CreateTexture(nil, "OVERLAY")
    border:SetSize(53, 53)
    border:SetPoint("TOPLEFT")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    local icon = minimapButton:CreateTexture(nil, "ARTWORK")
    icon:SetSize(20, 20)
    icon:SetPoint("CENTER", 0, 1)
    icon:SetTexture("Interface\\AddOns\\IronWolvesGuild\\Textures\\IronWolvesGoldCrest.tga")
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    minimapButton:RegisterForDrag("LeftButton")
    minimapButton:SetScript("OnDragStart", function(self) self.dragging = true end)
    minimapButton:SetScript("OnDragStop", function(self) self.dragging = false end)
    minimapButton:SetScript("OnUpdate", function(self)
        if not self.dragging or not GetCursorPosition then return end
        local x, y = GetCursorPosition()
        local scale = Minimap:GetEffectiveScale()
        local cx, cy = Minimap:GetCenter()
        local dx, dy = x / scale - cx, y / scale - cy
        IWL.db.minimapAngle = math.deg(math.atan2 and math.atan2(dy, dx) or math.atan(dy / (dx == 0 and 0.00001 or dx)))
        PositionMinimapButton()
    end)
    minimapButton:SetScript("OnClick", function(_, button)
        if button == "RightButton" then UI:ShowPity() else IWL.GuildUI:Show() end
    end)
    minimapButton:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:AddLine("Iron Wolves Guild Companion", 1, 0.82, 0)
        GameTooltip:AddLine("Left-click: Open Guild Companion", 1, 1, 1)
        GameTooltip:AddLine("Right-click: View Loot Pity", 1, 1, 1)
        GameTooltip:AddLine("Drag: Move button", 1, 1, 1)
        GameTooltip:Show()
    end)
    minimapButton:SetScript("OnLeave", function() GameTooltip:Hide() end)
    PositionMinimapButton()
end

local function MakeInstancePrompt()
    if promptFrame then return promptFrame end
    promptFrame = CreateFrame("Frame", "IronWolvesLootInstancePrompt", UIParent, (BackdropTemplateMixin and "BackdropTemplate" or nil))
    promptFrame:SetSize(390, 165)
    promptFrame:SetPoint("CENTER", UIParent, "CENTER", 0, 130)
    promptFrame:SetFrameStrata("DIALOG")
    SetBackdrop(promptFrame)
    promptFrame:EnableMouse(true)
    promptFrame:Hide()
    local title = promptFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    title:SetPoint("TOP", 0, -19)
    title:SetText("IRON WOLVES  |  LOOT MANAGER")
    title:SetTextColor(1,.78,.32)
    local crest=promptFrame:CreateTexture(nil,"ARTWORK")
    crest:SetTexture("Interface\\AddOns\\IronWolvesGuild\\Textures\\IronWolvesGoldCrest")
    crest:SetSize(42,42);crest:SetPoint("TOPLEFT",12,-10)
    local body = promptFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    body:SetPoint("TOP", 0, -54)
    body:SetWidth(350)
    body:SetText("You entered a dungeon or raid. Open Iron Wolves Loot?")
    promptFrame.body = body
    local yes = MakeButton(promptFrame, "Open Loot Manager", 150, function()
        promptFrame:Hide()
        if IWL.Permissions and IWL.Permissions:Can("loot_manage") then IWL.UI:Show() end
    end)
    yes:SetPoint("BOTTOMLEFT", 55, 18)
    local no = MakeButton(promptFrame, "Not Now", 125, function() promptFrame:Hide() end)
    no:SetPoint("BOTTOMRIGHT", -55, 18)
    local close = CreateFrame("Button", nil, promptFrame, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", -5, -5)
    return promptFrame
end

function UI:CheckInstancePrompt()
    if not IWL.db then return end
    local key, kind, name = InstanceKey()
    if not key then
        lastInstanceKey = nil
        pendingInstanceKey = nil
        if promptFrame then promptFrame:Hide() end
        return
    end
    if not IWL.db.promptEnabled or not IWL:IsIronWolvesMember()
        or not (IWL.Permissions and IWL.Permissions:Can("loot_manage")) then
        pendingInstanceKey = nil
        if promptFrame then promptFrame:Hide() end
        return
    end
    if lastInstanceKey ~= key then
        lastInstanceKey = key
        pendingInstanceKey = key
    end
    if not pendingInstanceKey then return end
    if InCombatLockdown and InCombatLockdown() then return end
    pendingInstanceKey = nil
    local f = MakeInstancePrompt()
    f.body:SetText("You entered " .. (name and name ~= "" and name or (kind == "raid" and "a raid" or "a dungeon")) .. ".\nOpen Iron Wolves Loot?")
    f:Show()
end
