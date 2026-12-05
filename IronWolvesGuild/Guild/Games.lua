local ADDON, IWL = ...
local UI = {}
IWL.Games = UI
UI.db = nil
local function safeNumber(v,lo,hi) local n=tonumber(v); if n and n>=lo and n<=hi then return n end end
local function MakeLabel(parent,text,font,point,relative,relativePoint,x,y)
 local label=parent:CreateFontString(nil,"OVERLAY",font or "GameFontHighlight")
 label:SetText(text or ""); label:SetPoint(point,relative,relativePoint,x or 0,y or 0); return label
end
local function MakeButton(parent)
 local b=CreateFrame("Button",nil,parent,"UIPanelButtonTemplate"); return b
end
local function MakeCard(parent,w,h)
 local f=CreateFrame("Frame",nil,parent,"BackdropTemplate"); f:SetSize(w,h)
 f:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8",edgeFile="Interface\\Tooltips\\UI-Tooltip-Border",edgeSize=10,insets={left=3,right=3,top=3,bottom=3}})
 f:SetBackdropColor(.04,.035,.025,.96);f:SetBackdropBorderColor(.70,.49,.16,.85);return f
end
local function MakeCloseButton(parent,x,y)
 local b=CreateFrame("Button",nil,parent,"UIPanelCloseButton");b:SetPoint("TOPRIGHT",parent,"TOPRIGHT",x or -5,y or -5);return b
end
local function Surface(f) if f.SetBackdropBorderColor then f:SetBackdropBorderColor(.75,.51,.13,.95) end end
local function ShowPopup(f) f:Show();f:Raise() end
function UI:SendGem(msg)
 if not IWL:IsIronWolvesMember() then return end
 local send=(C_ChatInfo and C_ChatInfo.SendAddonMessage) or SendAddonMessage
 IWL.Transport:Send(self.gemPrefix,msg,"GUILD")
end
function UI:ThrottleGemRequest(sender,seconds)
 self.lastRequests=self.lastRequests or {};local key=tostring(sender):lower();local now=time()
 if now-(self.lastRequests[key] or 0)<seconds then return false end
 self.lastRequests[key]=now;return true
end
function UI:Init()
 if not IWL:IsIronWolvesMember() then return end
 IronWolvesGuildDB=IronWolvesGuildDB or {}
 local db=IronWolvesGuildDB
 db.games=db.games or {}
 db.games.gemMatch=db.games.gemMatch or {highScore=0,guildHighScore=0,leaderboard={},leaderboardEpoch=0}
 db.games.minesweeper=db.games.minesweeper or {bestTime=0,wins=0}
 db.games.solitaire=db.games.solitaire or {wins=0,bestMoves=0}
 db.settings=db.settings or {}
 self.db=db
 self:RegisterGemComms()
 if not self.startupSync then
  self.startupSync=true
  if C_Timer and C_Timer.After then C_Timer.After(18,function() if IWL.Games and IWL:IsIronWolvesMember() then IWL.Games:GemSend("REQ") end end) end
 end
 if not self.events then
  local e=CreateFrame("Frame")
  e:RegisterEvent("CHAT_MSG_ADDON")
  e:SetScript("OnEvent",function(_,_,prefix,msg,channel,sender)
   if prefix==UI.gemPrefix and channel=="GUILD" and IWL:IsIronWolvesMember() then UI:OnGemMessage(msg,sender) end
  end)
  self.events=e
 end
end

-- Animated match-3 minigame for downtime. Original IWGM implementation.
local GEM_TEXTURES = {
    "Interface\\AddOns\\IronWolvesGuild\\Media\\Gems64\\Red.png",
    "Interface\\AddOns\\IronWolvesGuild\\Media\\Gems64\\Blue.png",
    "Interface\\AddOns\\IronWolvesGuild\\Media\\Gems64\\Green.png",
    "Interface\\AddOns\\IronWolvesGuild\\Media\\Gems64\\Purple.png",
    "Interface\\AddOns\\IronWolvesGuild\\Media\\Gems64\\Yellow.png",
    "Interface\\AddOns\\IronWolvesGuild\\Media\\Gems64\\Orange.png",
}

UI.gemPrefix = "IWGMGEM"

function UI:RegisterGemComms()
    local reg=(C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix) or RegisterAddonMessagePrefix
    if reg then pcall(reg,self.gemPrefix) end
end

function UI:GemSend(msg)
    if not IsInGuild or not IsInGuild() then return end
    self:SendGem(msg)
end

function UI:GetGemPlayerName()
    return (UnitName and UnitName("player")) or "Unknown"
end

function UI:GetGemLevel(score)
    return 1 + math.floor(math.max(0, tonumber(score) or 0) / 1000)
end

function UI:BroadcastGemScore()
    if not IWL.Games.db or not IWL.Games.db.games or not IWL.Games.db.games.gemMatch then return end
    local gm=IWL.Games.db.games.gemMatch
    local score=tonumber(gm.guildHighScore) or 0
    local epoch=tonumber(gm.leaderboardEpoch) or 0
    local name=self:GetGemPlayerName():gsub("[|~]","")
    local level=self:GetGemLevel(score)
    if score>0 then self:RecordGemLeaderboard(name,level,score) end
    self:GemSend("SCORE~"..epoch.."~"..name.."~"..level.."~"..score)
end

function UI:RecordGemLeaderboard(name,level,score)
    if not IWL.Games.db then return end
    local gm=IWL.Games.db.games.gemMatch
    gm.leaderboard=gm.leaderboard or {}
    local key=(type(name)=="string" and name:lower() or nil) or "unknown"
    local old=gm.leaderboard[key]
    score=tonumber(score) or 0; level=tonumber(level) or self:GetGemLevel(score)
    if score>0 and (not old or score>(tonumber(old.score) or 0)) then gm.leaderboard[key]={name=name,level=level,score=score,updated=time()} end
    self:RefreshGemLeaderboard()
end

function UI:OnGemMessage(msg,sender)
    if type(msg)~="string" or #msg>245 or not IWL:IsGuildMemberName(sender) then return end
    local parts={}; for v in msg:gmatch("([^~]+)") do parts[#parts+1]=v end
    local cmd=parts[1]
    local epoch=cmd=="REQ" and 0 or safeNumber(parts[2],0,time()+300); if epoch==nil then return end
    if cmd=="EPOCH" or cmd=="RESET" then if not IWL:IsOfficer(sender) then return end end
    if cmd=="SCORE" then
        if not (type(parts[3])=="string" and type(sender)=="string" and parts[3]:lower()==(sender:match("^[^%- ]+") or ""):lower()) or not safeNumber(parts[5],0,1000000000) or not safeNumber(parts[4],1,1000001) or tonumber(parts[4])~=self:GetGemLevel(tonumber(parts[5])) then return end
    end
    if cmd=="REQ" and not self:ThrottleGemRequest(sender,15) then return end
    if cmd=="SCORE" then
        local epoch=tonumber(parts[2]) or 0
        local localEpoch=tonumber(IWL.Games.db.games.gemMatch.leaderboardEpoch) or 0
        if epoch==localEpoch then self:RecordGemLeaderboard(parts[3],tonumber(parts[4]),tonumber(parts[5])) end
    elseif cmd=="REQ" then
        local epoch=tonumber(IWL.Games.db.games.gemMatch.leaderboardEpoch) or 0
        if IWL:IsOfficer(IWL:Me()) then self:GemSend("EPOCH~"..epoch) end; self:BroadcastGemScore()
    elseif cmd=="EPOCH" then
        local epoch=tonumber(parts[2]) or 0
        if epoch>(tonumber(IWL.Games.db.games.gemMatch.leaderboardEpoch) or 0) then
            IWL.Games.db.games.gemMatch.leaderboard={}; IWL.Games.db.games.gemMatch.leaderboardEpoch=epoch; IWL.Games.db.games.gemMatch.guildHighScore=0
            self:RefreshGemLeaderboard()
        end
    elseif cmd=="RESET" then
        local epoch=tonumber(parts[2]) or 0
        if IWL:IsOfficer(sender) and epoch>(tonumber(IWL.Games.db.games.gemMatch.leaderboardEpoch) or 0) then
            IWL.Games.db.games.gemMatch.leaderboard={}; IWL.Games.db.games.gemMatch.leaderboardEpoch=epoch; IWL.Games.db.games.gemMatch.guildHighScore=0
            self:RefreshGemLeaderboard()
        end
    end
end

function UI:ResetGemLeaderboard()
    if not IWL:IsOfficer() then return end
    local epoch=time()
    IWL.Games.db.games.gemMatch.leaderboard={}; IWL.Games.db.games.gemMatch.leaderboardEpoch=epoch; IWL.Games.db.games.gemMatch.guildHighScore=0
    self:GemSend("RESET~"..epoch); self:RefreshGemLeaderboard()
end

function UI:ConfirmGemLeaderboardReset()
    if not IWL:IsOfficer() then return end
    StaticPopupDialogs["IWGC_RESET_GEM_LEADERBOARD"] = {
        text = "Reset the Iron Wolves Gem Blast guild leaderboard? This clears synchronized guild scores.",
        button1 = "Reset", button2 = "Cancel", timeout = 0, whileDead = true, hideOnEscape = true,
        preferredIndex = 3, OnAccept = function() UI:ResetGemLeaderboard() end,
    }
    StaticPopup_Show("IWGC_RESET_GEM_LEADERBOARD")
end

function UI:CreateGemLeaderboard()
    if self.gemLeaderboardFrame then return end
    local f=CreateFrame("Frame","IronWolvesGemLeaderboardFrame",UIParent,"BackdropTemplate")
    f:SetSize(430,430); f:SetPoint("CENTER",UIParent,"CENTER",330,30); f:SetFrameStrata("DIALOG"); f:SetClampedToScreen(true); f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart",f.StartMoving); f:SetScript("OnDragStop",f.StopMovingOrSizing)
    f:SetBackdrop({bgFile="Interface\\DialogFrame\\UI-DialogBox-Background-Dark",edgeFile="Interface\\Tooltips\\UI-Tooltip-Border",edgeSize=16,insets={left=4,right=4,top=4,bottom=4}}); f:SetBackdropColor(.012,.014,.018,.99); f:SetBackdropBorderColor(.18,.72,.78,.9)
    MakeLabel(f,"IRON WOLVES GEM BLAST","GameFontNormalLarge","TOPLEFT",f,"TOPLEFT",20,-18):SetTextColor(.2,.9,1)
    MakeLabel(f,"GUILD LEADERBOARD","GameFontHighlightSmall","TOPLEFT",f,"TOPLEFT",20,-44)
    local close=MakeCloseButton(f,-6,-6);close._iwlClose=true
    MakeLabel(f,"#","GameFontNormalSmall","TOPLEFT",f,"TOPLEFT",22,-78); MakeLabel(f,"PLAYER","GameFontNormalSmall","TOPLEFT",f,"TOPLEFT",52,-78); MakeLabel(f,"LVL","GameFontNormalSmall","TOPLEFT",f,"TOPLEFT",270,-78); MakeLabel(f,"HIGH SCORE","GameFontNormalSmall","TOPLEFT",f,"TOPLEFT",325,-78)
    self.gemLeaderboardRows={}
    for i=1,10 do local row=CreateFrame("Frame",nil,f); row:SetSize(388,25); row:SetPoint("TOPLEFT",20,-92-(i-1)*27); row.rank=MakeLabel(row,"","GameFontHighlight","LEFT",row,"LEFT",2,0); row.name=MakeLabel(row,"","GameFontHighlight","LEFT",row,"LEFT",32,0); row.level=MakeLabel(row,"","GameFontHighlight","LEFT",row,"LEFT",250,0); row.score=MakeLabel(row,"","GameFontHighlight","RIGHT",row,"RIGHT",-4,0); self.gemLeaderboardRows[i]=row end
    local reset=MakeButton(f); reset:SetSize(180,28); reset:SetPoint("BOTTOMLEFT",20,18); reset:SetText("Reset Guild Leaderboard"); self.gemLeaderboardReset=reset
    reset:SetScript("OnClick", function() UI:ConfirmGemLeaderboardReset() end)
    MakeLabel(f,"Best score per guild member • Top 10","GameFontDisableSmall","BOTTOMRIGHT",f,"BOTTOMRIGHT",-20,26)
    self.gemLeaderboardFrame=f; f:Hide()
end

function UI:GemLeaderboardEntries()
    local entries = {}
    for _, entry in pairs(self.db.games.gemMatch.leaderboard or {}) do
        entries[#entries + 1] = entry
    end
    table.sort(entries, function(a, b)
        if a.score ~= b.score then return (a.score or 0) > (b.score or 0) end
        return (a.name or "") < (b.name or "")
    end)
    return entries
end

function UI:RefreshGemLeaderboard()
    if self.RefreshCompanion then self:RefreshCompanion() end
    if not self.gemLeaderboardRows or not IWL.Games.db then return end
    local entries = self:GemLeaderboardEntries()
    local me=self:GetGemPlayerName():lower():gsub("%-.+$","")
    for i,row in ipairs(self.gemLeaderboardRows) do local e=entries[i]; row:SetShown(e~=nil); if e then row.rank:SetText(i); row.name:SetText(e.name or "Unknown"); row.level:SetText(e.level or self:GetGemLevel(e.score)); row.score:SetText(e.score or 0); local mine=(e.name or ""):lower():gsub("%-.+$","")==me; local r,g,b=1,1,1; if i==1 then r,g,b=1,.82,.15 elseif i==2 then r,g,b=.82,.86,.9 elseif i==3 then r,g,b=.82,.52,.25 elseif mine then r,g,b=.25,.9,.75 end; row.rank:SetTextColor(r,g,b); row.name:SetTextColor(r,g,b); row.level:SetTextColor(r,g,b); row.score:SetTextColor(r,g,b) end end
    if self.gemLeaderboardReset then self.gemLeaderboardReset:SetShown(IWL:IsOfficer()); self.gemLeaderboardReset:SetEnabled(IWL:IsOfficer()) end
end

function UI:ToggleGemLeaderboard()
    self:Init(); self:CreateGemLeaderboard(); local gs=IWL.Games.db.games.gemMatch.guildHighScore or 0; if gs>0 then self:RecordGemLeaderboard(self:GetGemPlayerName(),self:GetGemLevel(gs),gs) end
    if self.gemLeaderboardFrame:IsShown() then self.gemLeaderboardFrame:Hide() else ShowPopup(self.gemLeaderboardFrame); self:RefreshGemLeaderboard(); self:GemSend("REQ") end
end

function UI:GemIndex(r,c) return (r-1)*8+c end
function UI:GemHasMatch(board)
    for r=1,8 do for c=1,8 do local v=board[self:GemIndex(r,c)]; if v and c<=6 and v==board[self:GemIndex(r,c+1)] and v==board[self:GemIndex(r,c+2)] then return true end; if v and r<=6 and v==board[self:GemIndex(r+1,c)] and v==board[self:GemIndex(r+2,c)] then return true end end end
    return false
end
function UI:GemFindMatchGroups()
    local board=self.gemBoard; local groups={}; local marked={}; local count=0
    if not board then return groups,marked,0 end
    for r=1,8 do
        local c=1
        while c<=8 do
            local v=board[self:GemIndex(r,c)]; local e=c+1
            while v and e<=8 and board[self:GemIndex(r,e)]==v do e=e+1 end
            if v and e-c>=3 then
                local cells={}; for x=c,e-1 do local k=self:GemIndex(r,x); cells[#cells+1]=k; if not marked[k] then marked[k]=true; count=count+1 end end
                groups[#groups+1]={dir="H",len=e-c,cells=cells,color=v}
            end
            c=e
        end
    end
    for c=1,8 do
        local r=1
        while r<=8 do
            local v=board[self:GemIndex(r,c)]; local e=r+1
            while v and e<=8 and board[self:GemIndex(e,c)]==v do e=e+1 end
            if v and e-r>=3 then
                local cells={}; for x=r,e-1 do local k=self:GemIndex(x,c); cells[#cells+1]=k; if not marked[k] then marked[k]=true; count=count+1 end end
                groups[#groups+1]={dir="V",len=e-r,cells=cells,color=v}
            end
            r=e
        end
    end
    return groups,marked,count
end
function UI:GemFindMatches()
    local _,marked,count=self:GemFindMatchGroups(); return marked,count
end
function UI:GemNewBoard()
    if self.gemAnimating then return end
    self.gemBoard={}; self.gemSpecial={}; self.gemScore=0; self.gemSelected=nil; self.gemCascadeLevel=0; self.gemLastSwap=nil
    for r=1,8 do for c=1,8 do local function bad(v) return (c>2 and self.gemBoard[self:GemIndex(r,c-1)]==v and self.gemBoard[self:GemIndex(r,c-2)]==v) or (r>2 and self.gemBoard[self:GemIndex(r-1,c)]==v and self.gemBoard[self:GemIndex(r-2,c)]==v) end; local v=math.random(1,6); local guard=0; while bad(v) and guard<20 do v=math.random(1,6); guard=guard+1 end; self.gemBoard[self:GemIndex(r,c)]=v end end
    self:RefreshGemMatch()
end
function UI:GemTween(duration, updater, done)
    local driver=self.gemAnimDriver
    if not driver then if done then done() end return end
    local elapsed=0
    driver:SetScript("OnUpdate",function(_,dt)
        elapsed=elapsed+dt; local t=math.min(elapsed/duration,1); local ease=1-(1-t)*(1-t)
        updater(ease,t)
        if t>=1 then driver:SetScript("OnUpdate",nil); if done then done() end end
    end)
end
function UI:GemSetButtonOffset(b,dx,dy)
    b:ClearAllPoints(); b:SetPoint("TOPLEFT",self.gemBoardCard,"TOPLEFT",b.baseX+dx,b.baseY+dy)
end
function UI:GemAnimateSwap(a,b,valid)
    self.gemAnimating=true
    local ba,bb=self.gemButtons[a.k],self.gemButtons[b.k]
    local dx=bb.baseX-ba.baseX; local dy=bb.baseY-ba.baseY
    self:GemTween(.20,function(t)
        self:GemSetButtonOffset(ba,dx*t,dy*t); self:GemSetButtonOffset(bb,-dx*t,-dy*t)
    end,function()
        if valid then
            self:GemSetButtonOffset(ba,0,0); self:GemSetButtonOffset(bb,0,0)
            self.gemBoard[a.k],self.gemBoard[b.k]=self.gemBoard[b.k],self.gemBoard[a.k]
            self.gemSpecial[a.k],self.gemSpecial[b.k]=self.gemSpecial[b.k],self.gemSpecial[a.k]
            self.gemLastSwap={a=a.k,b=b.k}
            self.gemSelected=nil; self:RefreshGemMatch(); self.gemCascadeLevel=0; self:GemAnimateMatches()
        else
            self:GemTween(.16,function(t)
                local q=1-t; self:GemSetButtonOffset(ba,dx*q,dy*q); self:GemSetButtonOffset(bb,-dx*q,-dy*q)
            end,function() self:GemSetButtonOffset(ba,0,0); self:GemSetButtonOffset(bb,0,0); self.gemSelected=nil; self.gemAnimating=false; self:RefreshGemMatch() end)
        end
    end)
end
function UI:GemShowFloat(text)
    if not self.gemFloatText then return end
    self.gemFloatText:SetText(text); self.gemFloatText:SetAlpha(1); self.gemFloatText:Show()
    self:GemTween(.55,function(_,raw) self.gemFloatText:SetAlpha(1-raw) end,function() self.gemFloatText:Hide(); self.gemFloatText:SetAlpha(1) end)
end
function UI:GemChooseSpecial(groups,marked)
    local create={}
    -- T/L intersections take priority and become a 3x3 bomb.
    for i=1,#groups do for j=i+1,#groups do
        if groups[i].dir~=groups[j].dir and groups[i].color==groups[j].color then
            local set={}; for _,k in ipairs(groups[i].cells) do set[k]=true end
            for _,k in ipairs(groups[j].cells) do if set[k] then create[k]={kind="bomb",color=groups[i].color}; marked[k]=nil; return create end end
        end
    end end
    -- A straight five makes a color blast; a straight four makes a row/column zap.
    local best=nil
    for _,g in ipairs(groups) do if g.len>=5 then best=g; break elseif g.len==4 and not best then best=g end end
    if best then
        local chosen=best.cells[math.ceil(#best.cells/2)]
        if self.gemLastSwap then
            for _,k in ipairs(best.cells) do if k==self.gemLastSwap.b or k==self.gemLastSwap.a then chosen=k; break end end
        end
        create[chosen]={kind=(best.len>=5 and "blast" or (best.dir=="H" and "zapH" or "zapV")),color=best.color}
        marked[chosen]=nil
    end
    return create
end
function UI:GemExpandSpecials(marked)
    local changed=true
    local effects={}
    while changed do
        changed=false
        for k in pairs(marked) do
            local sp=self.gemSpecial and self.gemSpecial[k]
            if sp and not sp._fired then
                sp._fired=true; changed=true
                local r=math.floor((k-1)/8)+1; local c=((k-1)%8)+1
                effects[#effects+1]={kind=sp.kind,k=k,r=r,c=c,color=sp.color or self.gemBoard[k]}
                if sp.kind=="zapH" then for x=1,8 do marked[self:GemIndex(r,x)]=true end
                elseif sp.kind=="zapV" then for x=1,8 do marked[self:GemIndex(x,c)]=true end
                elseif sp.kind=="bomb" then for rr=math.max(1,r-1),math.min(8,r+1) do for cc=math.max(1,c-1),math.min(8,c+1) do marked[self:GemIndex(rr,cc)]=true end end
                elseif sp.kind=="blast" then local color=sp.color or self.gemBoard[k]; for kk,v in ipairs(self.gemBoard) do if v==color then marked[kk]=true end end end
            end
        end
    end
    for _,sp in pairs(self.gemSpecial or {}) do sp._fired=nil end
    return effects
end

function UI:GemSetActionText(text,r,g,b)
    if not self.gemActionText then return end
    self.gemActionText:SetText(text or "")
    self.gemActionText:SetTextColor(r or 1,g or .82,b or .15)
end

function UI:GemPlaySpecialEffects(effects, marked, done)
    if not effects or #effects==0 then if done then done() end return end
    local hasZapH,hasZapV,hasBomb,hasBlast=false,false,false,false
    local zapHRow,zapVCol,bombR,bombC
    for _,e in ipairs(effects) do
        if e.kind=="zapH" then hasZapH=true; zapHRow=e.r
        elseif e.kind=="zapV" then hasZapV=true; zapVCol=e.c
        elseif e.kind=="bomb" then hasBomb=true; bombR=e.r; bombC=e.c
        elseif e.kind=="blast" then hasBlast=true end
    end
    if hasBlast then self:GemSetActionText("COLOR BLAST!",.75,.35,1)
    elseif hasBomb then self:GemSetActionText("BOMB!",1,.38,.12)
    else self:GemSetActionText("ZAP!",.25,.9,1) end

    local board=self.gemBoardCard
    local beamH=self.gemZapH; local beamV=self.gemZapV; local burst=self.gemBombBurst; local blast=self.gemBlastFlash
    if hasZapH and beamH then
        beamH:ClearAllPoints(); beamH:SetPoint("LEFT",board,"LEFT",8,0); beamH:SetPoint("RIGHT",board,"RIGHT",-8,0)
        local y=-(14+(zapHRow-1)*57+26); beamH:SetPoint("CENTER",board,"TOP",0,y); beamH:SetHeight(8); beamH:SetAlpha(1); beamH:Show()
    end
    if hasZapV and beamV then
        beamV:ClearAllPoints(); beamV:SetPoint("TOP",board,"TOP",0,-8); beamV:SetPoint("BOTTOM",board,"BOTTOM",0,8)
        local x=14+(zapVCol-1)*57+26; beamV:SetPoint("CENTER",board,"TOPLEFT",x,-240); beamV:SetWidth(8); beamV:SetAlpha(1); beamV:Show()
    end
    if hasBomb and burst then
        burst:ClearAllPoints(); local x=14+(bombC-1)*57+26; local y=-(14+(bombR-1)*57+26)
        burst:SetPoint("CENTER",board,"TOPLEFT",x,y); burst:SetSize(150,150); burst:SetAlpha(.75); burst:Show()
    end
    if hasBlast and blast then blast:SetAllPoints(board); blast:SetAlpha(.35); blast:Show() end

    local elapsed=0; local driver=self.gemAnimDriver
    driver:SetScript("OnUpdate",function(_,dt)
        elapsed=elapsed+dt
        local raw=math.min(elapsed/.38,1)
        local pulse=1-raw
        if beamH and beamH:IsShown() then beamH:SetAlpha(pulse); beamH:SetHeight(6+10*math.sin(raw*math.pi)) end
        if beamV and beamV:IsShown() then beamV:SetAlpha(pulse); beamV:SetWidth(6+10*math.sin(raw*math.pi)) end
        if burst and burst:IsShown() then burst:SetAlpha(.75*pulse); local sz=90+100*raw; burst:SetSize(sz,sz) end
        if blast and blast:IsShown() then blast:SetAlpha(.35*pulse) end
        for k in pairs(marked) do
            local b=self.gemButtons[k]
            if b and b.selectGlow then b.selectGlow:SetVertexColor(.35,.9,1); b.selectGlow:SetAlpha(.65*pulse) end
        end
        if raw>=1 then
            driver:SetScript("OnUpdate",nil)
            if beamH then beamH:Hide() end; if beamV then beamV:Hide() end; if burst then burst:Hide() end; if blast then blast:Hide() end
            for k in pairs(marked) do local b=self.gemButtons[k]; if b and b.selectGlow then b.selectGlow:SetAlpha(0) end end
            if done then done() end
        end
    end)
end
function UI:GemAnimateMatches()
    local groups,marked,count=self:GemFindMatchGroups()
    if count==0 then
        self.gemAnimating=false; self.gemLastSwap=nil; self:GemUpdateHigh(); self:GemSetActionText(""); self:RefreshGemMatch(); return
    end
    local create=self:GemChooseSpecial(groups,marked)
    local effects=self:GemExpandSpecials(marked)
    count=0; for _ in pairs(marked) do count=count+1 end
    self.gemCascadeLevel=(self.gemCascadeLevel or 0)+1
    local mult=self.gemCascadeLevel; local points=count*10*mult; self.gemScore=(self.gemScore or 0)+points
    local specialName=nil; for _,sp in pairs(create) do specialName=(sp.kind=="blast" and "COLOR BLAST") or (sp.kind=="bomb" and "BOMB") or "ZAP"; break end
    local action=(specialName and (specialName.."  ") or "")..(mult>1 and ("CASCADE x"..mult.."  +"..points) or ("+"..points))
    self:GemSetActionText(action)
    self:RefreshGemMatch()

    local function flashMatches()
        local driver=self.gemAnimDriver; local elapsed=0
        driver:SetScript("OnUpdate",function(_,dt)
            elapsed=elapsed+dt
            local phase=math.floor(elapsed/.10); local alpha=(phase%2==0) and 1 or .25
            for k in pairs(marked) do self.gemButtons[k]:SetAlpha(alpha) end
            if elapsed>=.42 then
                driver:SetScript("OnUpdate",nil); for k in pairs(marked) do self.gemButtons[k]:SetAlpha(1) end
                self:GemAnimateRemove(marked,count,create)
            end
        end)
    end
    self:GemPlaySpecialEffects(effects,marked,flashMatches)
end
function UI:GemAnimateRemove(marked,count,create)
    self:GemTween(.18,function(_,raw) for k in pairs(marked) do self.gemButtons[k]:SetAlpha(1-raw) end end,function()
        for k in pairs(marked) do self.gemButtons[k]:SetAlpha(1) end
        self:GemCollapseAndDrop(marked,create)
    end)
end
function UI:GemCollapseAndDrop(marked,create)
    local old=self.gemBoard; local oldSpecial=self.gemSpecial or {}; local new={}; local newSpecial={}; local offsets={}
    for c=1,8 do
        local survivors={}
        for r=8,1,-1 do local k=self:GemIndex(r,c); if not marked[k] then survivors[#survivors+1]={v=old[k],sp=oldSpecial[k],source=r} end end
        local p=1
        for r=8,1,-1 do
            local k=self:GemIndex(r,c); local item=survivors[p]
            if item then new[k]=item.v; newSpecial[k]=item.sp; offsets[k]=(r-item.source)*57; p=p+1
            else new[k]=math.random(1,6); offsets[k]=(r + (#survivors-p+2))*57 end
        end
    end
    -- Special gems are created after gravity in the column corresponding to their original cell.
    for original,sp in pairs(create or {}) do
        local c=((original-1)%8)+1; local target=nil
        for r=8,1,-1 do local k=self:GemIndex(r,c); if new[k]==sp.color and not newSpecial[k] then target=k; break end end
        if target then newSpecial[target]=sp end
    end
    self.gemBoard=new; self.gemSpecial=newSpecial; self:RefreshGemMatch()
    for k,b in ipairs(self.gemButtons) do self:GemSetButtonOffset(b,0,offsets[k] or 0) end
    self:GemTween(.28,function(t) for k,b in ipairs(self.gemButtons) do self:GemSetButtonOffset(b,0,(offsets[k] or 0)*(1-t)) end end,function()
        for _,b in ipairs(self.gemButtons) do self:GemSetButtonOffset(b,0,0) end
        self:RefreshGemMatch()
        C_Timer.After(.12,function() if UI and UI.gemAnimating then UI:GemAnimateMatches() end end)
    end)
end
function UI:GemUpdateHigh()
    local score=self.gemScore or 0
    local high=IWL.Games.db.games.gemMatch.highScore or 0
    if score>high then IWL.Games.db.games.gemMatch.highScore=score end
    local guildHigh=IWL.Games.db.games.gemMatch.guildHighScore or 0
    if score>guildHigh then IWL.Games.db.games.gemMatch.guildHighScore=score; self:BroadcastGemScore() end
end
function UI:GemClick(r,c)
    if self.gemAnimating then return end
    if not self.gemBoard then self:GemNewBoard() end
    local k=self:GemIndex(r,c)
    if not self.gemSelected then self.gemSelected={r=r,c=c,k=k}; self:RefreshGemMatch(); return end
    local a=self.gemSelected
    if a.k==k then self.gemSelected=nil; self:RefreshGemMatch(); return end
    if math.abs(a.r-r)+math.abs(a.c-c)~=1 then self.gemSelected={r=r,c=c,k=k}; self:RefreshGemMatch(); return end
    self.gemBoard[a.k],self.gemBoard[k]=self.gemBoard[k],self.gemBoard[a.k]
    local valid=self:GemHasMatch(self.gemBoard)
    self.gemBoard[a.k],self.gemBoard[k]=self.gemBoard[k],self.gemBoard[a.k]
    self:GemAnimateSwap(a,{r=r,c=c,k=k},valid)
end
function UI:CreateGemMatch()
    if self.gemGameFrame then return end
    local g=CreateFrame("Frame","IronWolvesGemBlastFrame",UIParent,"BackdropTemplate")
    g:SetSize(560,692); g:SetPoint("CENTER",UIParent,"CENTER",-260,20); g:SetFrameStrata("DIALOG"); g:SetClampedToScreen(true); g:SetMovable(true); g:EnableMouse(true); g:RegisterForDrag("LeftButton")
    g:SetScript("OnDragStart",g.StartMoving); g:SetScript("OnDragStop",g.StopMovingOrSizing)
    g:SetBackdrop({bgFile="Interface\\DialogFrame\\UI-DialogBox-Background-Dark",edgeFile="Interface\\Tooltips\\UI-Tooltip-Border",edgeSize=16,insets={left=4,right=4,top=4,bottom=4}})
    g:SetBackdropColor(.012,.014,.018,.99); g:SetBackdropBorderColor(.18,.72,.78,.9)
    Surface(g,"window")
    self.gemGameFrame=g
    self.gemAnimDriver=CreateFrame("Frame",nil,g)

    local header=g:CreateTexture(nil,"BACKGROUND")
    header:SetTexture("Interface\\AddOns\\IronWolvesGuild\\Media\\IronWolvesBanner.png")
    header:SetPoint("TOPLEFT",g,"TOPLEFT",10,-10); header:SetPoint("TOPRIGHT",g,"TOPRIGHT",-10,-10); header:SetHeight(64)
    header:SetTexCoord(0,1,.08,.62); header:SetAlpha(.84)
    local shade=g:CreateTexture(nil,"BORDER"); shade:SetColorTexture(0,0,0,.18); shade:SetAllPoints(header)
    local title=MakeLabel(g,"GEM BLAST","GameFontNormalHuge","TOPLEFT",g,"TOPLEFT",24,-20); title:SetTextColor(.20,.90,1)
    MakeLabel(g,"IRON WOLVES • DOWNTIME GAME","GameFontHighlightSmall","TOPLEFT",title,"BOTTOMLEFT",1,-5)
    local close=MakeCloseButton(g,-6,-6)

    -- Score/status lives above the board so jewels can never cover it.
    local stats=MakeCard(g,480,48); stats:SetPoint("TOP",g,"TOP",0,-88)
    MakeLabel(stats,"SCORE","GameFontNormalSmall","LEFT",stats,"LEFT",14,5)
    self.gemScoreText=MakeLabel(stats,"0","GameFontNormalLarge","LEFT",stats,"LEFT",70,1)
    MakeLabel(stats,"HIGH","GameFontNormalSmall","LEFT",stats,"LEFT",160,5)
    self.gemHighText=MakeLabel(stats,"0","GameFontNormalLarge","LEFT",stats,"LEFT",205,1)
    self.gemActionText=MakeLabel(stats,"","GameFontNormalSmall","CENTER",stats,"CENTER",78,0); self.gemActionText:SetTextColor(1,.82,.15)
    self.gemStatusText=MakeLabel(stats,"READY","GameFontHighlightSmall","RIGHT",stats,"RIGHT",-14,0); self.gemStatusText:SetTextColor(.25,.9,.75)

    local board=MakeCard(g,480,480); board:SetPoint("TOP",stats,"BOTTOM",0,-8); self.gemBoardCard=board
    self.gemButtons={}
    for r=1,8 do for c=1,8 do
        local b=CreateFrame("Button",nil,board,"BackdropTemplate"); b:SetSize(52,52); b.baseX=14+(c-1)*57; b.baseY=-14-(r-1)*57; b:SetPoint("TOPLEFT",board,"TOPLEFT",b.baseX,b.baseY)
        b:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8",edgeFile="Interface\\Tooltips\\UI-Tooltip-Border",edgeSize=7,insets={left=2,right=2,top=2,bottom=2}})
        b:SetBackdropColor(.015,.02,.025,.95); b:SetBackdropBorderColor(.14,.35,.38,.82)
        b.r=r; b.c=c
        local gem=b:CreateTexture(nil,"ARTWORK"); gem:SetPoint("CENTER"); gem:SetSize(52,52); b.gemTexture=gem
        local glow=b:CreateTexture(nil,"OVERLAY"); glow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border"); glow:SetBlendMode("ADD"); glow:SetPoint("CENTER"); glow:SetSize(62,62); glow:SetAlpha(0); b.selectGlow=glow
        local special=MakeLabel(b,"","GameFontNormalSmall","BOTTOM",b,"BOTTOM",0,3); special:SetDrawLayer("OVERLAY",7); special:SetTextColor(1,.92,.2); b.specialText=special
        b:SetScript("OnClick",function(self) UI:GemClick(self.r,self.c) end)
        self.gemButtons[self:GemIndex(r,c)]=b
    end end
    -- Board effects are visual only; score/action feedback stays in the top stats bar.
    self.gemZapH=board:CreateTexture(nil,"OVERLAY",nil,7); self.gemZapH:SetColorTexture(.20,.90,1,1); self.gemZapH:SetBlendMode("ADD"); self.gemZapH:Hide()
    self.gemZapV=board:CreateTexture(nil,"OVERLAY",nil,7); self.gemZapV:SetColorTexture(.20,.90,1,1); self.gemZapV:SetBlendMode("ADD"); self.gemZapV:Hide()
    self.gemBombBurst=board:CreateTexture(nil,"OVERLAY",nil,7); self.gemBombBurst:SetTexture("Interface\\Cooldown\\star4"); self.gemBombBurst:SetVertexColor(1,.30,.05); self.gemBombBurst:SetBlendMode("ADD"); self.gemBombBurst:Hide()
    self.gemBlastFlash=board:CreateTexture(nil,"OVERLAY",nil,6); self.gemBlastFlash:SetColorTexture(.55,.20,1,.7); self.gemBlastFlash:SetBlendMode("ADD"); self.gemBlastFlash:Hide()

    local footer=MakeCard(g,480,48); footer:SetPoint("TOP",board,"BOTTOM",0,-8)
    local reset=MakeButton(footer); reset:SetSize(90,28); reset:SetPoint("RIGHT",footer,"RIGHT",-10,0); reset:SetText("New Game"); reset:SetScript("OnClick",function() UI:GemNewBoard() end)
    local leaders=MakeButton(footer); leaders:SetSize(105,28); leaders:SetPoint("RIGHT",reset,"LEFT",-6,0); leaders:SetText("Leaderboard"); leaders:SetScript("OnClick",function() UI:ToggleGemLeaderboard() end)
    MakeLabel(footer,"GEM BLAST","GameFontHighlightSmall","LEFT",footer,"LEFT",12,0)
    self:GemNewBoard(); g:Hide()
end

function UI:ToggleGemGame(forceOpen)
    self:Init(); self:CreateGemMatch()
    if forceOpen == true then ShowPopup(self.gemGameFrame); self:RefreshGemMatch(); return end
    if self.gemGameFrame:IsShown() then self.gemGameFrame:Hide() else ShowPopup(self.gemGameFrame); self:RefreshGemMatch() end
end

function UI:CloseGemForCombat()
    if not (IWL.Games.db and IWL.Games.db.settings and IWL.Games.db.settings.gemCloseInCombat) then return end
    if self.gemGameFrame and self.gemGameFrame:IsShown() then self.gemGameFrame:Hide() end
    if self.minesFrame and self.minesFrame:IsShown() then self.minesFrame:Hide() end
    if self.solitaireFrame and self.solitaireFrame:IsShown() then self.solitaireFrame:Hide() end
end

function UI:OpenGemForTaxi()
    if not (IWL.Games.db and IWL.Games.db.settings and IWL.Games.db.settings.gemOpenOnTaxi) then return end
    if UnitOnTaxi and UnitOnTaxi("player") then self:ToggleGemGame(true) end
end
function UI:RefreshGemMatch()
    if not self.gemButtons or not self.gemBoard then return end
    for k,b in ipairs(self.gemButtons) do
        local gemType=self.gemBoard[k] or 1
        if b.gemTexture then b.gemTexture:SetTexture(GEM_TEXTURES[gemType]) end
        local sp=self.gemSpecial and self.gemSpecial[k]
        if b.specialText then
            if sp then b.specialText:SetText((sp.kind=="zapH" and "ZAP ↔") or (sp.kind=="zapV" and "ZAP ↕") or (sp.kind=="blast" and "BLAST") or (sp.kind=="bomb" and "BOMB") or "") else b.specialText:SetText("") end
        end
        local selected=self.gemSelected and self.gemSelected.k==k
        b:SetBackdropColor(.015,.02,.025,.96)
        if selected then
            b:SetBackdropBorderColor(1,.78,.16,1)
            if b.selectGlow then b.selectGlow:SetVertexColor(1,.72,.10); b.selectGlow:SetAlpha(.8) end
        elseif sp then
            b:SetBackdropBorderColor(1,.72,.15,1)
            if b.selectGlow then b.selectGlow:SetVertexColor(1,.72,.10); b.selectGlow:SetAlpha(.35) end
        else
            b:SetBackdropBorderColor(.14,.35,.38,.82)
            if b.selectGlow then b.selectGlow:SetAlpha(0) end
        end
    end
    self.gemScoreText:SetText(tostring(self.gemScore or 0)); self.gemHighText:SetText(tostring((IWL.Games.db.games.gemMatch and IWL.Games.db.games.gemMatch.highScore) or 0))
    if self.gemStatusText then self.gemStatusText:SetText(self.gemAnimating and "RESOLVING..." or "READY") end
end


-- ============================================================
-- Iron Wolves Arcade: Minesweeper
-- ============================================================
local MINES_SIZE, MINES_COUNT = 9, 10
function UI:MinesIndex(r,c) return (r-1)*MINES_SIZE+c end
function UI:MinesElapsed()
    if not self.minesStartTime then return 0 end
    local stop=self.minesEndTime or GetTime()
    return math.max(0,math.floor(stop-self.minesStartTime))
end
function UI:MinesNewGame()
    self.minesCells={}; self.minesRevealed=0; self.minesFlags=0; self.minesOver=false; self.minesStartTime=nil; self.minesEndTime=nil
    for i=1,MINES_SIZE*MINES_SIZE do self.minesCells[i]={mine=false,revealed=false,flagged=false,n=0} end
    local placed=0
    while placed<MINES_COUNT do local i=math.random(1,MINES_SIZE*MINES_SIZE); if not self.minesCells[i].mine then self.minesCells[i].mine=true; placed=placed+1 end end
    for r=1,MINES_SIZE do for c=1,MINES_SIZE do local cell=self.minesCells[self:MinesIndex(r,c)]; if not cell.mine then
        local n=0; for rr=math.max(1,r-1),math.min(MINES_SIZE,r+1) do for cc=math.max(1,c-1),math.min(MINES_SIZE,c+1) do if self.minesCells[self:MinesIndex(rr,cc)].mine then n=n+1 end end end; cell.n=n
    end end end
    self:RefreshMinesweeper()
end
function UI:MinesReveal(r,c)
    if self.minesOver then return end
    local i=self:MinesIndex(r,c); local cell=self.minesCells and self.minesCells[i]; if not cell or cell.revealed or cell.flagged then return end
    if not self.minesStartTime then self.minesStartTime=GetTime() end
    if cell.mine then
        cell.revealed=true; self.minesOver=true; self.minesEndTime=GetTime(); if self.minesStatus then self.minesStatus:SetText("BOOM! Try again.") end
        for _,x in ipairs(self.minesCells) do if x.mine then x.revealed=true end end
        self:RefreshMinesweeper(); return
    end
    local queue={{r,c}}; local seen={}
    while #queue>0 do
        local p=table.remove(queue,1); local rr,cc=p[1],p[2]; local k=self:MinesIndex(rr,cc)
        if not seen[k] then seen[k]=true; local x=self.minesCells[k]
            if x and not x.revealed and not x.flagged and not x.mine then
                x.revealed=true; self.minesRevealed=self.minesRevealed+1
                if x.n==0 then for nr=math.max(1,rr-1),math.min(MINES_SIZE,rr+1) do for nc=math.max(1,cc-1),math.min(MINES_SIZE,cc+1) do if nr~=rr or nc~=cc then queue[#queue+1]={nr,nc} end end end end
            end
        end
    end
    if self.minesRevealed >= MINES_SIZE*MINES_SIZE-MINES_COUNT then
        self.minesOver=true; self.minesEndTime=GetTime(); local t=self:MinesElapsed(); local db=IWL.Games.db.games.minesweeper; db.wins=(db.wins or 0)+1; if not db.bestTime or db.bestTime==0 or t<db.bestTime then db.bestTime=t end
        if self.minesStatus then self.minesStatus:SetText("FIELD CLEARED! Iron Wolves win.") end
    end
    self:RefreshMinesweeper()
end
function UI:MinesFlag(r,c)
    if self.minesOver then return end
    local cell=self.minesCells and self.minesCells[self:MinesIndex(r,c)]; if not cell or cell.revealed then return end
    if not self.minesStartTime then self.minesStartTime=GetTime() end
    cell.flagged=not cell.flagged; self.minesFlags=self.minesFlags+(cell.flagged and 1 or -1); self:RefreshMinesweeper()
end
function UI:RefreshMinesweeper()
    if not self.minesButtons or not self.minesCells then return end
    for i,b in ipairs(self.minesButtons) do local x=self.minesCells[i]; b:SetText(""); b:SetBackdropColor(.012,.055,.070,.95)
        if x.revealed then
            if x.mine then b:SetText("X"); b:SetBackdropColor(.28,.04,.04,.95)
            else b:SetBackdropColor(.035,.075,.082,.95); if x.n>0 then b:SetText(tostring(x.n)) end end
        elseif x.flagged then b:SetText("F"); b:SetBackdropColor(.10,.08,.02,.95) end
    end
    if self.minesMineText then self.minesMineText:SetText(string.format("MINES %d   FLAGS %d",MINES_COUNT,self.minesFlags or 0)) end
    local best=IWL.Games.db.games.minesweeper.bestTime or 0; if self.minesBestText then self.minesBestText:SetText(best>0 and ("BEST "..best.."s") or "BEST --") end
end
function UI:CreateMinesweeper()
    if self.minesFrame then return end
    local f=CreateFrame("Frame","IronWolvesMinesweeperFrame",UIParent,"BackdropTemplate"); f:SetSize(430,550); f:SetPoint("CENTER",UIParent,"CENTER",-180,10); f:SetFrameStrata("DIALOG"); f:SetClampedToScreen(true); f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton"); f:SetScript("OnDragStart",f.StartMoving); f:SetScript("OnDragStop",f.StopMovingOrSizing)
    f:SetBackdrop({bgFile="Interface\\DialogFrame\\UI-DialogBox-Background-Dark",edgeFile="Interface\\Tooltips\\UI-Tooltip-Border",edgeSize=16,insets={left=4,right=4,top=4,bottom=4}}); f:SetBackdropColor(.012,.014,.018,.99); f:SetBackdropBorderColor(.18,.72,.78,.9); self.minesFrame=f; Surface(f,"window")
    local title=MakeLabel(f,"IRON MINES","GameFontNormalHuge","TOPLEFT",f,"TOPLEFT",22,-18); title:SetTextColor(.20,.90,1); MakeLabel(f,"MINESWEEPER • LEFT REVEAL • RIGHT FLAG","GameFontHighlightSmall","TOPLEFT",title,"BOTTOMLEFT",1,-5); MakeCloseButton(f,-6,-6)
    local stats=MakeCard(f,374,44); stats:SetPoint("TOP",f,"TOP",0,-68); self.minesMineText=MakeLabel(stats,"","GameFontNormal","LEFT",stats,"LEFT",12,0); self.minesBestText=MakeLabel(stats,"","GameFontNormal","RIGHT",stats,"RIGHT",-12,0)
    local board=MakeCard(f,326,326); board:SetPoint("TOP",stats,"BOTTOM",0,-10); self.minesButtons={}
    for r=1,MINES_SIZE do for c=1,MINES_SIZE do local b=MakeButton(board); b:SetSize(32,32); b:SetPoint("TOPLEFT",board,"TOPLEFT",10+(c-1)*34,-10-(r-1)*34); b.r=r;b.c=c;b:RegisterForClicks("LeftButtonUp","RightButtonUp"); b:SetScript("OnClick",function(x,button) if button=="RightButton" then UI:MinesFlag(x.r,x.c) else UI:MinesReveal(x.r,x.c) end end); self.minesButtons[self:MinesIndex(r,c)]=b end end
    self.minesStatus=MakeLabel(f,"Clear the field without hitting a mine.","GameFontHighlightSmall","TOP",board,"BOTTOM",0,-10)
    local ng=MakeButton(f); ng:SetSize(120,28); ng:SetPoint("BOTTOM",f,"BOTTOM",0,18); ng:SetText("New Field"); ng:SetScript("OnClick",function() UI:MinesNewGame() end)
    f:SetScript("OnUpdate",function(_,elapsed) UI._mineTick=(UI._mineTick or 0)+elapsed; if UI._mineTick>.5 then UI._mineTick=0; if UI.minesFrame:IsShown() and UI.minesStartTime and not UI.minesOver then UI.minesStatus:SetText("Time: "..UI:MinesElapsed().."s") end end end)
    self:MinesNewGame(); f:Hide()
end
function UI:ToggleMinesweeper(forceOpen) self:Init(); self:CreateMinesweeper(); if forceOpen then ShowPopup(self.minesFrame) elseif self.minesFrame:IsShown() then self.minesFrame:Hide() else ShowPopup(self.minesFrame) end end

-- ============================================================
-- Iron Wolves Arcade: Klondike Solitaire (draw one)
-- ============================================================
local SOL_SUITS={"C","D","H","S"}; local SOL_RED={D=true,H=true}
local SOL_SUIT_NAMES={C="CLUB",D="DIAMOND",H="HEART",S="SPADE"}
local SOL_SUIT_TEXTURES={C="Club",D="Diamond",H="Heart",S="Spade"}
local function SolRank(card) local ranks={"A","2","3","4","5","6","7","8","9","10","J","Q","K"}; return ranks[card.r] or "" end
function UI:SolNewGame()
    local deck={}; for _,suit in ipairs(SOL_SUITS) do for r=1,13 do deck[#deck+1]={r=r,s=suit,up=false} end end
    for i=#deck,2,-1 do local j=math.random(i); deck[i],deck[j]=deck[j],deck[i] end
    self.solTableau={{},{},{},{},{},{},{}}; self.solFound={C={},D={},H={},S={}}; self.solStock={}; self.solWaste={}; self.solSelected=nil; self.solMoves=0; self.solWon=false; self.solFeedback=nil
    local pos=1; for c=1,7 do for n=1,c do local card=deck[pos];pos=pos+1; card.up=(n==c); self.solTableau[c][#self.solTableau[c]+1]=card end end; for i=pos,#deck do self.solStock[#self.solStock+1]=deck[i] end
    self:RefreshSolitaire()
end
function UI:SolCanStack(card,target) if not card then return false end; if not target then return card.r==13 end; return target.up and SOL_RED[card.s]~=SOL_RED[target.s] and card.r==target.r-1 end
function UI:SolSelect(kind,a,b)
    self.solFeedback=nil
    if kind=="stock" then
        if #self.solStock>0 then local card=table.remove(self.solStock); card.up=true; self.solWaste[#self.solWaste+1]=card; self.solMoves=self.solMoves+1
        elseif #self.solWaste>0 then while #self.solWaste>0 do local card=table.remove(self.solWaste); card.up=false; self.solStock[#self.solStock+1]=card end; self.solMoves=self.solMoves+1 end
        self.solSelected=nil; self:RefreshSolitaire(); return
    end
    if not self.solSelected then
        if kind=="waste" and #self.solWaste>0 then self.solSelected={kind=kind}
        elseif kind=="tableau" then local pile=self.solTableau[a]; local card=pile[b]; if card and card.up then self.solSelected={kind=kind,a=a,b=b} elseif card and b==#pile then card.up=true; self.solMoves=self.solMoves+1 end
        elseif kind=="foundation" and #self.solFound[a]>0 then self.solSelected={kind=kind,a=a} end
        self:RefreshSolitaire(); return
    end
    local sel=self.solSelected
    local function takeSelected()
        if sel.kind=="waste" then local card=self.solWaste[#self.solWaste]; return {card},function() table.remove(self.solWaste) end
        elseif sel.kind=="foundation" then local pile=self.solFound[sel.a]; local card=pile[#pile]; return {card},function() table.remove(pile) end
        elseif sel.kind=="tableau" then local pile=self.solTableau[sel.a]; local cards={}; for i=sel.b,#pile do cards[#cards+1]=pile[i] end; return cards,function() for i=#pile,sel.b,-1 do table.remove(pile,i) end end end
    end
    local cards,remove=takeSelected(); local first=cards and cards[1]; local moved=false
    if kind=="tableau" then local pile=self.solTableau[a]; local target=pile[#pile]; if self:SolCanStack(first,target) then remove(); for _,card in ipairs(cards) do pile[#pile+1]=card end; moved=true end
    elseif kind=="foundation" and #cards==1 and first and first.s==a then local pile=self.solFound[a]; local top=pile[#pile]; if (not top and first.r==1) or (top and first.r==top.r+1) then remove(); first.up=true; pile[#pile+1]=first; moved=true end end
    if moved then self.solMoves=self.solMoves+1; if sel.kind=="tableau" then local p=self.solTableau[sel.a]; if #p>0 and not p[#p].up then p[#p].up=true end end end
    self.solFeedback=moved and "Move complete. Select your next card." or "Invalid move. Select a card and try another destination."
    self.solSelected=nil; self:SolCheckWin(); self:RefreshSolitaire()
end
function UI:SolCheckWin()
    local n=0; for _,suit in ipairs(SOL_SUITS) do n=n+#self.solFound[suit] end
    if n==52 and not self.solWon then self.solWon=true; local db=IWL.Games.db.games.solitaire; db.wins=(db.wins or 0)+1; if not db.bestMoves or db.bestMoves==0 or self.solMoves<db.bestMoves then db.bestMoves=self.solMoves end end
end
function UI:CreateSolCardButton(parent)
    local b=CreateFrame("Button",nil,parent,"BackdropTemplate")
    b:SetSize(76,104)
    b:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8",edgeFile="Interface\\Buttons\\WHITE8X8",edgeSize=1})
    b:SetBackdropColor(.94,.92,.84,1); b:SetBackdropBorderColor(.18,.72,.78,.85)

    local rank=MakeLabel(b,"","GameFontNormalLarge","TOPLEFT",b,"TOPLEFT",7,-6); rank:SetJustifyH("LEFT")
    local suit=MakeLabel(b,"","GameFontNormalSmall","TOPLEFT",b,"TOPLEFT",29,-9); suit:SetJustifyH("LEFT")
    local center=MakeLabel(b,"","GameFontNormalHuge","CENTER",b,"CENTER",0,-1); center:SetJustifyH("CENTER")
    local bottom=MakeLabel(b,"","GameFontNormalLarge","BOTTOMRIGHT",b,"BOTTOMRIGHT",-7,6); bottom:SetJustifyH("RIGHT")
    local back=MakeLabel(b,"IW","GameFontNormalHuge","CENTER",b,"CENTER",0,0); back:SetJustifyH("CENTER")

    local backInner=b:CreateTexture(nil,"ARTWORK")
    backInner:SetColorTexture(.02,.23,.29,.95)
    backInner:SetPoint("TOPLEFT",b,"TOPLEFT",5,-5); backInner:SetPoint("BOTTOMRIGHT",b,"BOTTOMRIGHT",-5,5)
    backInner:Hide()
    local backLine1=b:CreateTexture(nil,"OVERLAY"); backLine1:SetColorTexture(.15,.70,.76,.55); backLine1:SetHeight(1); backLine1:SetPoint("LEFT",b,"LEFT",10,0); backLine1:SetPoint("RIGHT",b,"RIGHT",-10,0); backLine1:Hide()
    local backLine2=b:CreateTexture(nil,"OVERLAY"); backLine2:SetColorTexture(.15,.70,.76,.35); backLine2:SetWidth(1); backLine2:SetPoint("TOP",b,"TOP",0,-10); backLine2:SetPoint("BOTTOM",b,"BOTTOM",0,10); backLine2:Hide()

    b.suitArt={}
    for _,info in ipairs({{"TOPLEFT",29,-8,14},{"CENTER",0,-1,36},{"BOTTOMRIGHT",-34,8,12}}) do
        local texture=b:CreateTexture(nil,"ARTWORK"); texture:SetSize(info[4],info[4]); texture:SetPoint(info[1],b,info[1],info[2],info[3]); texture:Hide(); b.suitArt[#b.suitArt+1]=texture
    end
    b.selectionGlow=b:CreateTexture(nil,"OVERLAY"); b.selectionGlow:SetTexture("Interface\\Buttons\\UI-ActionButton-Border"); b.selectionGlow:SetBlendMode("ADD"); b.selectionGlow:SetVertexColor(1,.75,.1,1); b.selectionGlow:SetSize(94,124); b.selectionGlow:SetPoint("CENTER"); b.selectionGlow:Hide()
    b.rankLabel=rank; b.suitLabel=suit; b.centerLabel=center; b.bottomLabel=bottom; b.backLabel=back
    b.backInner=backInner; b.backLine1=backLine1; b.backLine2=backLine2; b.label=rank
    return b
end
function UI:RefreshSolitaire()
    if not self.solitaireFrame then return end
    self.solMovesText:SetText("MOVES  "..tostring(self.solMoves or 0))
    local db=IWL.Games.db.games.solitaire
    self.solBestText:SetText((db.bestMoves or 0)>0 and ("BEST  "..db.bestMoves) or "BEST  --")
    self.solStatus:SetText(self.solWon and "SOLITAIRE CLEARED!" or (self.solSelected and "Card selected. Choose a tableau column or matching foundation." or self.solFeedback or "Select a face-up card, then choose its destination."))

    local function clearVisuals(b)
        b.rankLabel:SetText(""); b.suitLabel:SetText(""); b.centerLabel:SetText(""); b.bottomLabel:SetText(""); b.backLabel:SetText("")
        b.backInner:Hide(); b.backLine1:Hide(); b.backLine2:Hide(); b.selectionGlow:Hide(); for _,texture in ipairs(b.suitArt) do texture:Hide() end
    end
    local function paint(b,card,selected,compact)
        if not card then b:Hide(); return end
        b:Show(); b.card=card; clearVisuals(b)
        if card.up then
            b:SetBackdropColor(.94,.92,.84,1)
            local r=SolRank(card); local mark=""
            local cr,cg,cb=.055,.06,.065; if SOL_RED[card.s] then cr,cg,cb=.72,.07,.07 end
            b.rankLabel:SetText(r); b.suitLabel:SetText("")
            for i,texture in ipairs(b.suitArt) do
                texture:SetTexture("Interface\\AddOns\\IronWolvesGuild\\Media\\CardSuits\\"..SOL_SUIT_TEXTURES[card.s]..".tga"); texture:SetVertexColor(cr,cg,cb,1); texture:SetShown(i==1 or not compact)
            end
            b.rankLabel:SetTextColor(cr,cg,cb,1); b.suitLabel:SetTextColor(cr,cg,cb,1)
            if not compact then
                b.centerLabel:SetText(mark); b.bottomLabel:SetText(r)
                b.centerLabel:SetTextColor(cr,cg,cb,.78); b.bottomLabel:SetTextColor(cr,cg,cb,.95)
            end
        else
            b:SetBackdropColor(.012,.075,.095,1)
            b.backInner:Show(); b.backLine1:Show(); b.backLine2:Show()
            if not compact then b.backLabel:SetText("IW"); b.backLabel:SetTextColor(.22,.90,1,1) end
        end
        if selected then b.selectionGlow:Show(); b:SetBackdropBorderColor(1,.72,.08,1) else b:SetBackdropBorderColor(.18,.72,.78,.88) end
    end

    local stockCard=#self.solStock>0 and {r=0,s="",up=false} or (#self.solWaste>0 and {r=0,s="",up=false} or nil)
    paint(self.solStockButton,stockCard,false,false)
    if self.solStockButton:IsShown() then
        if #self.solStock>0 then self.solStockButton.backLabel:SetText("IW") else clearVisuals(self.solStockButton); self.solStockButton:SetBackdropColor(.01,.035,.045,.72); self.solStockButton.centerLabel:SetText("RESET"); self.solStockButton.centerLabel:SetTextColor(.45,.70,.72,1) end
    end
    paint(self.solWasteButton,self.solWaste[#self.solWaste],self.solSelected and self.solSelected.kind=="waste",false)

    for _,suit in ipairs(SOL_SUITS) do
        local b=self.solFoundationButtons[suit]; local card=self.solFound[suit][#self.solFound[suit]]
        if card then paint(b,card,self.solSelected and self.solSelected.kind=="foundation" and self.solSelected.a==suit,false)
        else
            b:Show(); b.card=nil; clearVisuals(b); b.rankLabel:SetText("A"); b.rankLabel:SetTextColor(.65,.65,.65,1); b.centerLabel:SetText(""); b.suitArt[2]:SetTexture("Interface\\AddOns\\IronWolvesGuild\\Media\\CardSuits\\"..SOL_SUIT_TEXTURES[suit]..".tga"); b.suitArt[2]:SetVertexColor(SOL_RED[suit] and .8 or .65,SOL_RED[suit] and .15 or .75,SOL_RED[suit] and .15 or .8,1); b.suitArt[2]:Show()
            if SOL_RED[suit] then b.centerLabel:SetTextColor(.45,.10,.10,.7) else b.centerLabel:SetTextColor(.35,.48,.50,.8) end
            b:SetBackdropColor(.01,.035,.045,.72); b:SetBackdropBorderColor(.15,.38,.42,.8)
        end
    end

    for c=1,7 do
        local y=0; local pile=self.solTableau[c]
        local covered=0; for i=1,#pile-1 do covered=covered+(pile[i].up and 27 or 15) end
        local spacing=math.min(1,211/math.max(1,covered))
        for i=1,20 do
            local b=self.solTableButtons[c][i]; local card=pile[i]
            if card then
                local isTop=(i==#pile)
                b:ClearAllPoints(); b:SetPoint("TOPLEFT",self.solTableArea,"TOPLEFT",(c-1)*94,-y)
                -- Explicitly layer each successive card above the previous card.
                -- This keeps the exposed face-up card on top of the face-down stack.
                b:SetFrameLevel(self.solTableArea:GetFrameLevel() + 10 + i)
                paint(b,card,self.solSelected and self.solSelected.kind=="tableau" and self.solSelected.a==c and self.solSelected.b==i,not isTop)
                b.col=c; b.idx=i
                -- Covered cards expose only a clean header strip. The top card gets full breathing room.
                y=y+(isTop and 104 or (card.up and 27 or 15)*spacing)
            else b:Hide() end
        end
        local drop=self.solDropButtons[c]; drop:ClearAllPoints()
        if #pile==0 then drop:SetPoint("TOPLEFT",self.solTableArea,"TOPLEFT",(c-1)*94,0); drop:Show() else drop:Hide() end
    end
end
function UI:CreateSolitaire()
    if self.solitaireFrame then return end
    local f=CreateFrame("Frame","IronWolvesSolitaireFrame",UIParent,"BackdropTemplate"); f:SetSize(790,690); f:SetPoint("CENTER",UIParent,"CENTER",0,10); f:SetFrameStrata("DIALOG"); f:SetClampedToScreen(true); f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton"); f:SetScript("OnDragStart",f.StartMoving); f:SetScript("OnDragStop",f.StopMovingOrSizing); f:SetBackdrop({bgFile="Interface\\DialogFrame\\UI-DialogBox-Background-Dark",edgeFile="Interface\\Tooltips\\UI-Tooltip-Border",edgeSize=16,insets={left=4,right=4,top=4,bottom=4}}); f:SetBackdropColor(.008,.012,.016,.99); f:SetBackdropBorderColor(.18,.72,.78,.9); self.solitaireFrame=f; Surface(f,"window")
    local title=MakeLabel(f,"WOLF SOLITAIRE","GameFontNormalHuge","TOPLEFT",f,"TOPLEFT",26,-20); title:SetTextColor(.20,.90,1); MakeLabel(f,"KLONDIKE  •  DRAW ONE","GameFontHighlightSmall","TOPLEFT",title,"BOTTOMLEFT",1,-5); MakeCloseButton(f,-6,-6)
    local divider=f:CreateTexture(nil,"ARTWORK"); divider:SetColorTexture(.10,.48,.52,.7); divider:SetPoint("TOPLEFT",f,"TOPLEFT",24,-78); divider:SetPoint("TOPRIGHT",f,"TOPRIGHT",-24,-78); divider:SetHeight(1)
    self.solMovesText=MakeLabel(f,"MOVES  0","GameFontNormal","TOPLEFT",f,"TOPLEFT",26,-94); self.solMovesText:SetTextColor(1,.82,.08,1)
    self.solBestText=MakeLabel(f,"BEST  --","GameFontNormal","TOPLEFT",f,"TOPLEFT",142,-94); self.solBestText:SetTextColor(1,.82,.08,1)
    MakeLabel(f,"STOCK","GameFontHighlightSmall","TOPLEFT",f,"TOPLEFT",26,-122)
    MakeLabel(f,"WASTE","GameFontHighlightSmall","TOPLEFT",f,"TOPLEFT",120,-122)
    MakeLabel(f,"FOUNDATIONS","GameFontHighlightSmall","TOPLEFT",f,"TOPLEFT",382,-122)
    self.solStockButton=self:CreateSolCardButton(f); self.solStockButton:SetPoint("TOPLEFT",f,"TOPLEFT",26,-140); self.solStockButton:SetScript("OnClick",function() UI:SolSelect("stock") end)
    self.solWasteButton=self:CreateSolCardButton(f); self.solWasteButton:SetPoint("TOPLEFT",f,"TOPLEFT",120,-140); self.solWasteButton:SetScript("OnClick",function() UI:SolSelect("waste") end)
    self.solFoundationButtons={}; local fx=382; for _,suit in ipairs(SOL_SUITS) do local b=self:CreateSolCardButton(f); b:SetPoint("TOPLEFT",f,"TOPLEFT",fx,-140); b.suit=suit; b:SetScript("OnClick",function(x) UI:SolSelect("foundation",x.suit) end); self.solFoundationButtons[suit]=b; fx=fx+94 end
    local divider2=f:CreateTexture(nil,"ARTWORK"); divider2:SetColorTexture(.10,.48,.52,.45); divider2:SetPoint("TOPLEFT",f,"TOPLEFT",24,-262); divider2:SetPoint("TOPRIGHT",f,"TOPRIGHT",-24,-262); divider2:SetHeight(1)
    MakeLabel(f,"TABLEAU","GameFontHighlightSmall","TOPLEFT",f,"TOPLEFT",26,-276)
    self.solTableArea=CreateFrame("Frame",nil,f); self.solTableArea:SetPoint("TOPLEFT",f,"TOPLEFT",26,-300); self.solTableArea:SetSize(700,315); self.solTableButtons={}; self.solDropButtons={}
    for c=1,7 do
        self.solTableButtons[c]={}
        for i=1,20 do local b=self:CreateSolCardButton(self.solTableArea); b.col=c; b.idx=i; b:SetScript("OnClick",function(x) UI:SolSelect("tableau",x.col,x.idx) end); self.solTableButtons[c][i]=b end
        local d=CreateFrame("Button",nil,self.solTableArea,"BackdropTemplate"); d:SetSize(76,104); d:SetBackdrop({bgFile="Interface\\Buttons\\WHITE8X8",edgeFile="Interface\\Buttons\\WHITE8X8",edgeSize=1}); d:SetBackdropColor(.01,.035,.045,.35); d:SetBackdropBorderColor(.12,.30,.34,.55); d.col=c; d:SetScript("OnClick",function(x) UI:SolSelect("tableau",x.col) end); self.solDropButtons[c]=d
    end
    self.solStatus=MakeLabel(f,"","GameFontHighlightSmall","BOTTOMLEFT",f,"BOTTOMLEFT",26,26)
    local ng=MakeButton(f); ng:SetSize(124,30); ng:SetPoint("BOTTOMRIGHT",f,"BOTTOMRIGHT",-26,18); ng:SetText("New Deal"); ng:SetScript("OnClick",function() UI:SolNewGame() end)
    self:SolNewGame(); f:Hide()
end
function UI:ToggleSolitaire(forceOpen) self:Init(); self:CreateSolitaire(); if forceOpen then ShowPopup(self.solitaireFrame) elseif self.solitaireFrame:IsShown() then self.solitaireFrame:Hide() else ShowPopup(self.solitaireFrame) end end
