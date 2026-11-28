local ADDON, IWL = ...
local G = {}
IWL.GoW = G
local frame, status, rows, tabs
local page,offset='Events',0
local function text(parent,size)
 local t=parent:CreateFontString(nil,'OVERLAY',size or 'GameFontHighlightSmall')
 t:SetJustifyH('LEFT');return t
end
local function button(parent,label,w,callback)
 local b=CreateFrame('Button',nil,parent,'UIPanelButtonTemplate');b:SetSize(w,24);b:SetText(label)
 b:SetScript('OnClick',callback);return b
end
local function records()
 local guild=GetGuildInfo and GetGuildInfo('player') or nil
 local source=page=='Events' and IWL.GoWEventsSnapshot or IWL.GoWTeamsSnapshot
 local all=source and (page=='Events' and source.events or source.teams) or {}
 local out={}
 if guild=='Iron Wolves' then
  for _,v in ipairs(all or {}) do if v.guild==guild then out[#out+1]=v end end
 end
 return out,source
end
function G:Refresh()
 if not frame then return end
 local data,source=records()
 local stamp=source and source.exportTime and date('%Y-%m-%d %H:%M',source.exportTime) or 'unknown'
 status:SetText('Guilds of WoW export: '..stamp..'  |  Bundled snapshot (not live sync)  |  '..#data..' '..page:lower())
 for _,b in ipairs(rows) do b:Hide() end
 offset=math.max(0,math.min(offset,math.max(0,#data-12)))
 for i=1,12 do
  local item=data[offset+i];local b=rows[i]
  if item then
   if page=='Events' then
    local label=(item.title or 'Event')..'   |   '..(item.dateText or '')..' '..(item.hourText or '')..'   |   '..(item.team or '')
    b:SetText(label)
   else
    b:SetText((item.name or item.title or 'Team')..'   |   '..(item.purpose or '')..'   |   '..tostring(item.totalMembers or #(item.members or {}))..' members')
   end
   b.item=item;b:Show()
  end
 end
end
function G:Create()
 if frame then return end
 frame=CreateFrame('Frame','IronWolvesGoWFrame',UIParent)
 frame:SetSize(820,560);frame:SetPoint('CENTER');frame:SetFrameStrata('DIALOG');frame:SetMovable(true);frame:EnableMouse(true)
 frame:RegisterForDrag('LeftButton');frame:SetScript('OnDragStart',frame.StartMoving);frame:SetScript('OnDragStop',frame.StopMovingOrSizing)
 local bg=frame:CreateTexture(nil,'BACKGROUND');bg:SetAllPoints();bg:SetTexture('Interface\\Buttons\\WHITE8X8');bg:SetVertexColor(.025,.022,.018,1)
 local function edge(p1,p2,w,h)
  local t=frame:CreateTexture(nil,'BORDER');t:SetTexture('Interface\\Buttons\\WHITE8X8');t:SetVertexColor(.75,.51,.13,1)
  t:SetPoint(p1,frame,p1,0,0);t:SetPoint(p2,frame,p2,0,0)
  if w then t:SetWidth(w) else t:SetHeight(h) end
 end
 edge('TOPLEFT','BOTTOMLEFT',3,nil);edge('TOPRIGHT','BOTTOMRIGHT',3,nil);edge('TOPLEFT','TOPRIGHT',nil,3);edge('BOTTOMLEFT','BOTTOMRIGHT',nil,3)
 local crest=frame:CreateTexture(nil,'ARTWORK');crest:SetTexture('Interface\\AddOns\\IronWolvesGuild\\Textures\\IronWolvesGoldCrest');crest:SetSize(56,56);crest:SetPoint('TOPLEFT',15,-12)
 local title=text(frame,'GameFontNormalLarge');title:SetPoint('TOPLEFT',82,-24);title:SetText('IRON WOLVES  |  GUILDS OF WOW');title:SetTextColor(1,.78,.32)
 local close=button(frame,'X',32,function()frame:Hide()end);close:SetPoint('TOPRIGHT',-10,-10)
 tabs={}
 for i,name in ipairs({'Events','Teams'}) do
  tabs[i]=button(frame,name,125,function()page=name;offset=0;G:Refresh()end)
  tabs[i]:SetPoint('TOPLEFT',20+(i-1)*135,-83)
 end
 status=text(frame);status:SetPoint('TOPLEFT',22,-126);status:SetWidth(770)
 local help=text(frame);help:SetPoint('TOPLEFT',22,-157);help:SetWidth(770)
 help:SetText('Read-only Guilds of WoW export. Manage signups and teams in the official Guilds of WoW addon or website.')
 rows={}
 for i=1,12 do
  local b=button(frame,'',760,function(self)
   local item=self.item
   if item then
    local detail=(item.description or 'No description')
    if page=='Teams' then
     local names={};for _,m in ipairs(item.members or {}) do names[#names+1]=m.name or '?' end
     detail=detail..'  |  Members: '..table.concat(names,', ')
    end
    if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage('|cffffcc66Iron Wolves GoW:|r '..(item.title or item.name or '')..' — '..detail) end
   end
  end)
  b:SetPoint('TOPLEFT',22,-190-(i-1)*26);rows[i]=b
  b:EnableMouseWheel(true);b:SetScript('OnMouseWheel',function(_,delta)offset=offset-delta*3;G:Refresh()end)
 end
 local prev=button(frame,'Previous',115,function()offset=offset-12;G:Refresh()end);prev:SetPoint('BOTTOMLEFT',20,18)
 local nextB=button(frame,'Next',115,function()offset=offset+12;G:Refresh()end);nextB:SetPoint('BOTTOMLEFT',145,18)
 local refresh=button(frame,'Refresh View',140,function()G:Refresh()end);refresh:SetPoint('BOTTOMRIGHT',-20,18)
 frame:EnableMouseWheel(true);frame:SetScript('OnMouseWheel',function(_,delta)offset=offset-delta*3;G:Refresh()end)
 frame:Hide();if UISpecialFrames then table.insert(UISpecialFrames,'IronWolvesGoWFrame') end
end
function G:Show(which)
 self:Create();if which=='Events' or which=='Teams' then page=which end
 self:Refresh();frame:Show()
 if IWL.WindowFocus then IWL.WindowFocus:Register(frame);IWL.WindowFocus:Raise(frame) end
end
