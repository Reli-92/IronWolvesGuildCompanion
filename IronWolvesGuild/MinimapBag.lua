local ADDON, IWL = ...
local Bag = {}
IWL.MinimapBag = Bag
local launcher, tray, watcher, trayBackground
local trayBackdrop, trayEdges = nil, {}
local function trayOpacity()
 local v=IronWolvesGuildDB and tonumber(IronWolvesGuildDB.minimapBagOpacity) or 0.22
 return math.max(0,math.min(0.8,v))
end
local collected = {}
local excluded = {MinimapZoomIn=true,MinimapZoomOut=true,MiniMapTracking=true,MiniMapMailFrame=true,MiniMapBattlefieldFrame=true,MiniMapWorldMapButton=true,GameTimeFrame=true,MinimapBackdrop=true,MinimapNorthTag=true,MinimapZoneTextButton=true,MiniMapInstanceDifficulty=true,GuildInstanceDifficulty=true,MiniMapChallengeMode=true,QueueStatusMinimapButton=true,MinimapCluster=true,Minimap=true,ExpansionLandingPageMinimapButton=true}
local function enabled() return IronWolvesGuildDB and IronWolvesGuildDB.minimapBagEnabled == true end
local function safe() return not (InCombatLockdown and InCombatLockdown()) end
local function lib(name) return LibStub and LibStub.GetLibrary and LibStub:GetLibrary(name,true) end
local function knownLibButtons()
 local found={}
 local db=lib('LibDBIcon-1.0')
 if db and db.GetButtonList and db.GetMinimapButton then
  for _,name in ipairs(db:GetButtonList() or {}) do local ok,b=pcall(db.GetMinimapButton,db,name);if ok and b then found[b]=true end end
 end
 local mb=lib('LibMapButton-1.1')
 if mb and type(mb.buttons)=='table' then for _,b in pairs(mb.buttons) do if type(b)=='table' then found[b]=true end end end
 return found
end
local function candidate(f, known)
 if not f or not f.IsObjectType or not f:IsObjectType('Button') or f==launcher or collected[f] then return false end
 local n=f.GetName and f:GetName()
 if n and (excluded[n] or n:match('^ExpansionLandingPage') or n:match('^MBB') or n:match('^MinimapButtonButton') or n:match('^IronWolvesMinimapBag')) then return false end
 if f.IsProtected and f:IsProtected() then return false end
 -- Blizzard-managed minimap buttons may depend on their original parent and tooltip state.
 if n and (n:match('^ExpansionLandingPage') or n:match('^MiniMapTracking') or n:match('^QueueStatus')) then return false end
 if known[f] then return true end
 if not n then return false end
 if n=='IronWolvesLootMinimapButton' then return true end
 if n:match('^LibDBIcon') or n:match('MinimapButton$') or n:match('MiniMapButton$') or n:match('MinimapIcon$') or n:match('MiniMapIcon$') then return true end
 return false
end
local function snapshot(f)
 local info={parent=f:GetParent(),strata=f:GetFrameStrata(),level=f:GetFrameLevel(),shown=f:IsShown(),width=f:GetWidth(),height=f:GetHeight(),scale=f:GetScale(),points={}}
 for j=1,f:GetNumPoints() do local p,relative,rp,x,y=f:GetPoint(j);info.points[#info.points+1]={p,relative,rp,x,y} end
 return info
end
local function restore(f, info)
 if not f or not info then return end
 f:SetParent(info.parent or Minimap);f:ClearAllPoints()
 for _,p in ipairs(info.points) do f:SetPoint(unpack(p)) end
 if info.width and info.height then f:SetSize(info.width,info.height) end
 if info.scale then f:SetScale(info.scale) end
 if info.strata then f:SetFrameStrata(info.strata) end
 if info.level then f:SetFrameLevel(info.level) end
 if info.regionAlphas then
  for region,alpha in pairs(info.regionAlphas) do if region and region.SetAlpha then pcall(region.SetAlpha,region,alpha) end end
 end
 if info.shown then f:Show() else f:Hide() end
end
local function arrange()
 if not tray then return end
 local list={}
 for f in pairs(collected) do list[#list+1]=f end
 table.sort(list,function(a,b)return (a:GetName() or '')<(b:GetName() or '') end)
 local cols=math.min(5,math.max(1,#list))
 tray:SetSize(math.max(46,cols*38+12),math.max(48,math.ceil(#list/cols)*38+12))
 if trayBackdrop then trayBackdrop:SetAlpha(trayOpacity()) end
 for i,f in ipairs(list) do
  f:ClearAllPoints();f:SetPoint('TOPLEFT',tray,'TOPLEFT',8+((i-1)%cols)*38,-8-math.floor((i-1)/cols)*38)
  -- Explicitly draw collected addon frames ABOVE the tray's background.
  -- Some addons create their icon artwork on lower draw layers, so merely
  -- setting the button level a few points above a DIALOG tray is insufficient.
  -- Keep all buttons in the same strata as the tray. Higher frame levels
  -- within that strata keep their textures in front of tray decorations.
  f:SetScale(1);f:SetSize(32,32);f:SetFrameStrata('DIALOG');f:SetFrameLevel(tray:GetFrameLevel()+20+i);f:SetAlpha(1);f:Show()
  -- Some minimap addons dim their button *textures*, independently of the
  -- parent button alpha. Preserve those values so disabling restores them.
  local saved=collected[f]
  if saved and not saved.regionAlphas then saved.regionAlphas={} end
  if f.GetRegions then
   for _,region in ipairs({f:GetRegions()}) do
    if region and region.IsObjectType and region:IsObjectType('Texture') and region.GetAlpha then
     if saved and saved.regionAlphas[region]==nil then saved.regionAlphas[region]=region:GetAlpha() end
     -- Avoid altering decorative textures; only lift deliberately dimmed
     -- button artwork that would otherwise be nearly invisible.
     if region:GetAlpha()>0 and region:GetAlpha()<0.75 then region:SetAlpha(1) end
    end
   end
  end
 end
 if launcher and launcher.count then launcher.count:SetText(tostring(#list)) end
end
local function collect()
 if not enabled() or not safe() or not Minimap or not tray then return end
 local known=knownLibButtons()
 local pool={}
 local changed=false
 for f in pairs(known) do pool[f]=true end
 -- Discover buttons in the minimap's nested frames as well as direct children.
 local function walk(parent,depth)
  if not parent or depth>4 or not parent.GetChildren then return end
  local children={parent:GetChildren()}
  for _,f in ipairs(children) do
   if f~=launcher and f~=tray then
    if f.IsObjectType and f:IsObjectType('Button') then pool[f]=true end
    if f.GetChildren and not (f.IsProtected and f:IsProtected()) then walk(f,depth+1) end
   end
  end
 end
 walk(Minimap,0)
 if MinimapCluster then walk(MinimapCluster,0) end
 for f in pairs(pool) do
  if candidate(f,known) then
   local ok,info=pcall(snapshot,f)
   if ok then
    local moved=pcall(function()f:SetParent(tray) end)
    if moved then collected[f]=info;changed=true end
   end
  end
 end
 if changed then arrange() end
end
local function updatePosition()
 if not launcher or not Minimap then return end
 launcher:ClearAllPoints()
 local x=IronWolvesGuildDB and IronWolvesGuildDB.minimapBagX or -75
 local y=IronWolvesGuildDB and IronWolvesGuildDB.minimapBagY or 42
 launcher:SetPoint('CENTER',Minimap,'CENTER',x,y)
end
local function positionTray()
 if not tray or not launcher then return end
 -- Anchor the tray to the LEFT of the launcher so it does not cover the minimap.
 -- The right edge stays attached while the tray grows leftwards.
 tray:ClearAllPoints()
 tray:SetPoint('TOPRIGHT',launcher,'TOPLEFT',-8,0)
end
function Bag:SetOpacity(value)
 if not IronWolvesGuildDB then IronWolvesGuildDB={} end
 IronWolvesGuildDB.minimapBagOpacity=math.max(0,math.min(0.8,tonumber(value) or 0.22))
 if trayBackdrop then trayBackdrop:SetAlpha(trayOpacity()) end
end
function Bag:GetOpacity() return trayOpacity() end
function Bag:SetEnabled(value)
 if not IronWolvesGuildDB then IronWolvesGuildDB={} end
 IronWolvesGuildDB.minimapBagEnabled=value and true or false
 if not launcher then self:Init() end
 if not safe() then print('Iron Wolves: Minimap bag will update after combat.');return end
 if enabled() then launcher:Show();collect() else
  if tray then tray:Hide() end
  for f,info in pairs(collected) do pcall(restore,f,info);collected[f]=nil end
  if launcher then launcher:Hide() end
 end
end
function Bag:Recover()
 if not launcher or not enabled() or not safe() then return end
 launcher:Show()
 if tray and tray:IsShown() then positionTray() end
 collect()
end
function Bag:Init()
 if launcher or not Minimap then return end
 -- Enable for first-time installs; preserve an existing explicit OFF preference.
 IronWolvesGuildDB = IronWolvesGuildDB or {}
 if IronWolvesGuildDB.minimapBagEnabled == nil then
  IronWolvesGuildDB.minimapBagEnabled = true
 end
 tray=CreateFrame('Frame','IronWolvesMinimapBagTray',UIParent)
 tray:SetFrameStrata('DIALOG');tray:SetFrameLevel(100);tray:SetSize(48,48)
 -- The tray background is a BACKGROUND texture, not a higher-level frame.
 -- Its opacity never affects the collected addon buttons.
 trayBackdrop=tray:CreateTexture(nil,'BACKGROUND')
 trayBackdrop:SetAllPoints(tray)
 trayBackdrop:SetTexture('Interface\\Buttons\\WHITE8X8')
 trayBackdrop:SetVertexColor(.025,.020,.012,1)
 trayBackdrop:SetAlpha(trayOpacity())
 -- Thick gold frame: four separate border strips. The border stays opaque
 -- even when the background opacity is reduced to zero.
 local function edge(point1,point2,w,h)
  local t=tray:CreateTexture(nil,'BORDER')
  t:SetTexture('Interface\\Buttons\\WHITE8X8')
  t:SetVertexColor(.91,.68,.24,.96)
  t:SetPoint(point1,tray,point1,0,0)
  if point2 then t:SetPoint(point2,tray,point2,0,0) end
  if w then t:SetWidth(w) end
  if h then t:SetHeight(h) end
  trayEdges[#trayEdges+1]=t
 end
 edge('TOPLEFT','TOPRIGHT',nil,3)
 edge('BOTTOMLEFT','BOTTOMRIGHT',nil,3)
 edge('TOPLEFT','BOTTOMLEFT',3,nil)
 edge('TOPRIGHT','BOTTOMRIGHT',3,nil)
 tray:Hide()
 launcher=CreateFrame('Button','IronWolvesMinimapBagButton',Minimap)
 launcher:SetSize(36,36);launcher:SetFrameStrata('MEDIUM');launcher:SetFrameLevel(Minimap:GetFrameLevel()+12)
 launcher:RegisterForClicks('LeftButtonUp');launcher:RegisterForDrag('LeftButton');launcher:SetMovable(true)
 local ring=launcher:CreateTexture(nil,'BACKGROUND');ring:SetAllPoints();ring:SetTexture('Interface\\Minimap\\MiniMap-TrackingBorder')
 local dark=launcher:CreateTexture(nil,'ARTWORK');dark:SetPoint('CENTER',0,0);dark:SetSize(27,27);dark:SetTexture('Interface\\Buttons\\WHITE8X8');dark:SetVertexColor(.045,.035,.025,1)
 local crest=launcher:CreateTexture(nil,'OVERLAY');crest:SetPoint('CENTER',0,0);crest:SetSize(27,27);crest:SetTexture('Interface\\AddOns\\IronWolvesGuild\\Textures\\IronWolvesGoldCrest')
 launcher.count=launcher:CreateFontString(nil,'OVERLAY','GameFontNormalSmall');launcher.count:SetPoint('BOTTOMRIGHT',3,-2)
 launcher:SetScript('OnDragStart',function(self)if IsShiftKeyDown() and safe() then self:StartMoving();self.dragging=true end end)
 launcher:SetScript('OnDragStop',function(self)
  if not self.dragging then return end
  self:StopMovingOrSizing();self.dragging=false
  local x,y=self:GetCenter();local mx,my=Minimap:GetCenter()
  if x and mx then
   IronWolvesGuildDB.minimapBagX=math.floor(x-mx+.5);IronWolvesGuildDB.minimapBagY=math.floor(y-my+.5)
   updatePosition();positionTray()
  end
 end)
 launcher:SetScript('OnClick',function(self)
  if self.dragging or IsShiftKeyDown() or not safe() then return end
  if tray:IsShown() then tray:Hide() else collect();positionTray();tray:Show() end
 end)
 launcher:SetScript('OnEnter',function(self)
  GameTooltip:SetOwner(self,'ANCHOR_LEFT');GameTooltip:AddLine('Iron Wolves | Minimap Bag',1,.78,.32)
  GameTooltip:AddLine('Click: show addon buttons',1,1,1);GameTooltip:AddLine('Shift + drag: move the bag',.95,.76,.35);GameTooltip:Show()
 end)
 launcher:SetScript('OnLeave',function()GameTooltip:Hide()end)
 updatePosition();positionTray()
 watcher=CreateFrame('Frame');watcher:RegisterEvent('PLAYER_REGEN_ENABLED')
 watcher:SetScript('OnEvent',function()if enabled() then Bag:Recover() end end)
 local elapsed=0
 watcher:SetScript('OnUpdate',function(_,dt)elapsed=elapsed+dt;if elapsed>=12 then elapsed=0;if enabled() and safe() then collect() end end end)
 if enabled() then launcher:Show();collect() else launcher:Hide() end
end
