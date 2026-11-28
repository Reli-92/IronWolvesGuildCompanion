local ADDON, IWL = ...
local P=IWL.PvP
local function GoldSkin(frame, inset)
 local p=frame:CreateTexture(nil,'BACKGROUND',nil,1)
 p:SetTexture('Interface\\Buttons\\WHITE8X8')
 p:SetPoint('TOPLEFT',inset,-inset);p:SetPoint('BOTTOMRIGHT',-inset,inset)
 p:SetVertexColor(0.025,0.022,0.018,1)
 local rim=frame:CreateTexture(nil,'BORDER')
 rim:SetTexture('Interface\\Buttons\\WHITE8X8')
 rim:SetPoint('TOPLEFT',2,-2);rim:SetPoint('TOPRIGHT',-2,-2);rim:SetHeight(2);rim:SetVertexColor(.75,.51,.13,1)
 local bottom=frame:CreateTexture(nil,'BORDER')
 bottom:SetTexture('Interface\\Buttons\\WHITE8X8')
 bottom:SetPoint('BOTTOMLEFT',2,2);bottom:SetPoint('BOTTOMRIGHT',-2,2);bottom:SetHeight(2);bottom:SetVertexColor(.75,.51,.13,1)
 local left=frame:CreateTexture(nil,'BORDER')
 left:SetTexture('Interface\\Buttons\\WHITE8X8')
 left:SetPoint('TOPLEFT',2,-2);left:SetPoint('BOTTOMLEFT',2,2);left:SetWidth(2);left:SetVertexColor(.75,.51,.13,1)
 local right=frame:CreateTexture(nil,'BORDER')
 right:SetTexture('Interface\\Buttons\\WHITE8X8')
 right:SetPoint('TOPRIGHT',-2,-2);right:SetPoint('BOTTOMRIGHT',-2,2);right:SetWidth(2);right:SetVertexColor(.75,.51,.13,1)
end
local function GoldButton(b)
 b:SetNormalTexture('Interface\\Buttons\\WHITE8X8')
 b:GetNormalTexture():SetVertexColor(.17,.12,.045,1)
 b:SetHighlightTexture('Interface\\Buttons\\WHITE8X8','ADD')
 b:GetHighlightTexture():SetVertexColor(.38,.25,.08,.35)
 b:SetPushedTexture('Interface\\Buttons\\WHITE8X8')
 b:GetPushedTexture():SetVertexColor(.34,.23,.07,1)
 local f=b:GetFontString();if f then f:SetTextColor(1,.78,.32) end
 return b
end

local frame, summary, status, headings, rows, scroll, scrollChild, category
local tabs={}
local function button(parent,label,w,fn)
 local b=CreateFrame('Button',nil,parent,'UIPanelButtonTemplate');b:SetSize(w,23);b:SetText(label);b:SetScript('OnClick',fn);return GoldButton(b)
end
local function text(parent,font,x,y,w)
 local t=parent:CreateFontString(nil,'OVERLAY',font or 'GameFontHighlightSmall');t:SetPoint('TOPLEFT',x,y);t:SetWidth(w);t:SetJustifyH('LEFT');return t
end
local function value(v) if v==nil then return '—' end return tostring(v) end
local function sortedRows()
 local data=IronWolvesGuildDB and IronWolvesGuildDB.pvp or {}
 local ov=P.Overlord and P.Overlord:Get()
 if category=='world' then return P:Rows('world') end
 if category=='events' then
  local counts={};local roster={}
  for _,m in ipairs((IWL.GuildRoster and IWL.GuildRoster.members) or {}) do roster[IWL:Norm(m.name)]=m.name end
  for _,e in pairs(data.events or {}) do local key=IWL:Norm(e.character);if key and roster[key] then counts[key]=(counts[key] or 0)+1 end end
  local list={};for key,count in pairs(counts) do list[#list+1]={name=roster[key],events=count} end
  table.sort(list,function(a,b)if a.events~=b.events then return a.events>b.events end return a.name<b.name end)
  return list
 end
 if category=='bg' then return {} end
 local combined={};local roster={}
 for _,m in ipairs((IWL.GuildRoster and IWL.GuildRoster.members) or {}) do roster[IWL:Norm(m.name)]=m.name end
 local function add(name)
  local key=IWL:Norm(name);if not key or not roster[key] then return nil end
  if not combined[key] then combined[key]={name=roster[key],events=0} end
  return combined[key]
 end
 if ov and ov.state=='ready' then for _,m in ipairs(ov.members or {}) do local r=add(m.name);if r then r.world=m.kills;r.captures=m.captures end end end
 for _,e in pairs(data.events or {}) do local r=add(e.character);if r then r.events=r.events+1 end end
 for _,s in pairs(data.snapshots or {}) do local r=add(s.name);if r then r.lifetime=s.lifetimeHK end end
 local list={};for _,r in pairs(combined) do list[#list+1]=r end
 table.sort(list,function(a,b) if (a.world or 0)~=(b.world or 0) then return (a.world or 0)>(b.world or 0) end return a.name<b.name end)
 return list
end
function P:CreateUI()
 if frame then return end
 frame=CreateFrame('Frame','IronWolvesPvPFrame',UIParent,(BackdropTemplateMixin and 'BackdropTemplate' or nil))
 frame:SetSize(750,565);frame:SetPoint('CENTER');frame:SetFrameStrata('DIALOG');frame:SetMovable(true);frame:EnableMouse(true)
 frame:RegisterForDrag('LeftButton');frame:SetScript('OnDragStart',frame.StartMoving);frame:SetScript('OnDragStop',frame.StopMovingOrSizing)
 if frame.SetBackdrop then frame:SetBackdrop({bgFile='Interface\\DialogFrame\\UI-DialogBox-Background',edgeFile='Interface\\DialogFrame\\UI-DialogBox-Border',tile=true,tileSize=32,edgeSize=32,insets={left=11,right=12,top=12,bottom=11}}) end
 local bg=frame:CreateTexture(nil,'BACKGROUND');bg:SetTexture('Interface\\Buttons\\WHITE8X8');bg:SetPoint('TOPLEFT',10,-10);bg:SetPoint('BOTTOMRIGHT',-10,10);bg:SetVertexColor(.025,.022,.018,1);GoldSkin(frame,8)
 local close=CreateFrame('Button',nil,frame,'UIPanelCloseButton');close:SetPoint('TOPRIGHT',-3,-3)
 -- Keep the parent Companion visible and provide a direct return path.
 local back=button(frame,'Back to Guild Companion',190,function()
  frame:Hide()
  if IWL.GuildUI then IWL.GuildUI:Show() end
 end)
 back:SetPoint('TOPRIGHT',-42,-16)
 frame:HookScript('OnHide',function()
  -- Closing the PvP popup must never strand the member outside Companion.
  if IronWolvesGuildMainFrame and IronWolvesGuildMainFrame:IsShown() then
   if IWL.WindowFocus then IWL.WindowFocus:Raise(IronWolvesGuildMainFrame) end
  elseif IWL.GuildUI and IWL:IsIronWolvesMember() then
   IWL.GuildUI:Show()
  end
 end)
 local crest=frame:CreateTexture(nil,'ARTWORK');crest:SetTexture('Interface\\AddOns\\IronWolvesGuild\\Textures\\IronWolvesGoldCrest');crest:SetSize(58,58);crest:SetPoint('TOPLEFT',17,-13)
 local title=text(frame,'GameFontNormalLarge',82,-24,620);title:SetText('Iron Wolves — PvP Leaderboards')
 local subtitle=text(frame,'GameFontHighlightSmall',83,-49,600);subtitle:SetText('Black Iron & Gold  |  Overlord Forever integration')
 category='overview'
 for i,item in ipairs({{'overview','Overview'},{'world','World PvP'},{'bg','Battlegrounds'},{'events','Guild Events'}}) do
  local b=button(frame,item[2],164,function()category=item[1];P:RefreshUI()end);b:SetPoint('TOPLEFT',20+(i-1)*177,-83);tabs[i]=b
 end
 summary=text(frame,'GameFontHighlight',22,-124,690);summary:SetHeight(48)
 status=text(frame,'GameFontHighlightSmall',22,-177,690);status:SetHeight(17)
 local bar=CreateFrame('Frame',nil,frame);bar:SetPoint('TOPLEFT',20,-204);bar:SetSize(706,25)
 local shade=bar:CreateTexture(nil,'BACKGROUND');shade:SetAllPoints();shade:SetTexture('Interface\\Buttons\\WHITE8X8');shade:SetVertexColor(.23,.17,.065,1)
 headings={};local offsets={12,64,345,462,574};local widths={40,274,108,108,118}
 for i=1,5 do headings[i]=text(bar,'GameFontNormalSmall',offsets[i],-6,widths[i]) end
 scroll=CreateFrame('ScrollFrame','IronWolvesPvPScroll',frame,'UIPanelScrollFrameTemplate');scroll:SetPoint('TOPLEFT',20,-233);scroll:SetPoint('BOTTOMRIGHT',-46,64)
 scrollChild=CreateFrame('Frame',nil,scroll);scrollChild:SetSize(680,310);scroll:SetScrollChild(scrollChild)
 rows={}
 for i=1,60 do
  local row=CreateFrame('Frame',nil,scrollChild);row:SetHeight(25);row:SetPoint('TOPLEFT',0,-(i-1)*25);row:SetPoint('RIGHT',-2,0)
  local stripe=row:CreateTexture(nil,'BACKGROUND');stripe:SetAllPoints();stripe:SetTexture('Interface\\Buttons\\WHITE8X8');stripe:SetVertexColor(.17,.125,.045,i%2==0 and .80 or .45)
  row.cells={};for j=1,5 do row.cells[j]=text(row,j==2 and 'GameFontHighlight' or 'GameFontHighlightSmall',offsets[j],-6,widths[j]) end
  rows[i]=row
 end
 scrollChild:SetHeight(60*25)
 local diag=button(frame,'API Diagnostic',150,function()P:Diagnostic()end);diag:SetPoint('BOTTOMLEFT',22,24)
 local refresh=button(frame,'Refresh PvP Data',165,function()P:Snapshot();if P.Overlord then P.Overlord:Refresh() end;P:RefreshUI()end);refresh:SetPoint('BOTTOMLEFT',190,24)
 local help=button(frame,'Event Instructions',165,function()IWL:Print('Officer: /iwg pvp event Event Name ; Character');IWL:Print('Local attendance only; guild synchronization is not enabled.')end);help:SetPoint('BOTTOMRIGHT',-24,24)
 frame:Hide();if UISpecialFrames then table.insert(UISpecialFrames,'IronWolvesPvPFrame') end
end
function P:RefreshUI()
 if not frame then return end
 local ov=self.Overlord and self.Overlord:Get();local data=sortedRows()
 local kills,caps,ev=0,0,0
 for _,r in ipairs(data) do kills=kills+(r.world or 0);caps=caps+(r.captures or 0);ev=ev+(r.events or 0) end
 local descriptions={overview='Combined activity (categories are kept separate; no weighted score)',world='Overlord campaign statistics — NOT WoW lifetime honorable kills',bg='Battleground match history: awaiting validated scoreboard capture',events='Officer-confirmed guild PvP event attendance (local records)'}
 local details
 if category=='world' or category=='overview' then
  details='Players: '..#data..'    Overlord kills: '..kills..'    Captures: '..caps
 elseif category=='events' then
  details='Participants: '..#data..'    Confirmed entries: '..ev
 else
  details='No verified match history recorded yet.'
 end
 -- Explicit strings only: do not concatenate the result of boolean 'and' expressions.
 summary:SetText(tostring(descriptions[category] or '')..'\n'..tostring(details or ''))
 status:SetText(self:Status()..'  |  Refresh: '..(date and date('%H:%M') or 'manual'))
 local cols=category=='world' and {'#','Character','Kills','Captures','Source'} or category=='events' and {'#','Character','Events','Source',''} or category=='bg' and {'#','Character','Wins','Kills','Matches'} or {'#','Character','World kills','Events','Lifetime HK'}
 for i=1,5 do headings[i]:SetText(cols[i]) end
 for i,row in ipairs(rows) do
  local r=data[i];row:SetShown(r~=nil)
  if r then
   local vals
   if category=='world' then vals={i,r.name,value(r.world),value(r.captures),'Overlord'}
   elseif category=='events' then vals={i,r.name,value(r.events),'Local',''}
   else vals={i,r.name,value(r.world),value(r.events),value(r.lifetime)} end
   for j=1,5 do row.cells[j]:SetText(tostring(vals[j] or '')) end
  end
 end
 scrollChild:SetHeight(math.max(1,#data)*25)
 if scroll.SetVerticalScroll then scroll:SetVerticalScroll(0) end
 for i,b in ipairs(tabs) do if b.LockHighlight then if ({'overview','world','bg','events'})[i]==category then b:LockHighlight() else b:UnlockHighlight() end end end
end
function P:ShowUI()
 self:CreateUI()
 -- Do not hide the Guild Companion when opening its PvP child window.
 self:Snapshot();if self.Overlord then self.Overlord:Refresh() end;self:RefreshUI();frame:Show();if IWL.WindowFocus then IWL.WindowFocus:Register(frame);IWL.WindowFocus:Raise(frame) end
end
