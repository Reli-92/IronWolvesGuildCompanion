local _,IWL=...
local M={};IWL.Management=M
local function db()
 local d=IronWolvesGuildDB;d.management=d.management or {}
 local m=d.management;m.members=m.members or {};m.history=m.history or {};m.alts=m.alts or {};m.attendance=m.attendance or {};return m
end
function M:RefreshSoon()
 if self.refreshPending then return end;self.refreshPending=true
 C_Timer.After(1,function() self.refreshPending=false;if IWL.GuildUI then IWL.GuildUI:Refresh() end end)
end
function M:Sync()
 if not IWL:IsIronWolvesMember() then return end
 if self.lastSync and time()-self.lastSync<60 then return end
 self.lastSync=time();IWL.GuildRoster:Request();IWL.Profiles:CaptureSnapshot();IWL.GuildPresence:Query(true)
 if IWL.Games then IWL.Games:Init();IWL.Games:GemSend('REQ') end
 for i,m in ipairs(IWL.GuildRoster.members) do
  if m.online and not IWL:IsOwnRosterCharacter(m.name) then
   local name=m.name;C_Timer.After(i*2,function() if IWL:IsIronWolvesMember() then IWL.ProfileSync:Request(name) end end)
  end
 end
end
function M:Observe()
 if not IWL:IsIronWolvesMember() or not IWL.GuildRoster.ready then return end
 local d=db();local current={};local now=time()
 local function log(kind,name,detail) table.insert(d.history,1,{at=now,kind=kind,name=name,detail=detail});if #d.history>1000 then table.remove(d.history) end end
 for _,m in ipairs(IWL.GuildRoster.members) do
  local old=d.members[m.name];current[m.name]=true
  if old and old.rank~=m.rank then log('Rank',m.name,old.rank..' -> '..m.rank) elseif not old and d.baseline then log('Observed join',m.name,m.rank) end
  d.members[m.name]={rank=m.rank,lastSeen=m.online and now or (old and old.lastSeen),firstSeen=old and old.firstSeen or now}
 end
 -- Missing roster entries are not proof of departure; avoid false removals.
 d.baseline=true
end
local function officer() return IWL.Permissions:Can('officer_dashboard') end
function M:Attendance(label)
 if not officer() or not IWL:IsIronWolvesMember() then return end
 local names={};for _,unit in ipairs(IWL:GetGroupUnits()) do if UnitExists(unit) then local n=UnitName(unit);if n and IWL:IsGuildMemberName(n) then names[#names+1]=n end end end
 table.insert(db().attendance,1,{at=time(),label=label,names=names});self:Render()
end
local frame,output,search,mode,entry
local function button(parent,label,x,y,w,fn)
 local b=CreateFrame('Button',nil,parent,'UIPanelButtonTemplate');b:SetSize(w,25);b:SetPoint('TOPLEFT',x,y);b:SetText(label);b:SetScript('OnClick',fn);return b
end
function M:Render()
 if not frame or not frame:IsShown() then return end
 if not IWL:IsIronWolvesMember() then frame:Hide();return end
 local d=db();local lines={};local function add(s) lines[#lines+1]=s end
 local q=(search:GetText() or ''):lower();local function match(s) return q=='' or s:lower():find(q,1,true) end
 if mode=='Diagnostics' then
  local t=IWL.Transport;add('Queued: '..(#t.high+#t.normal)..' | Sent: '..t.sent..' | Failed: '..t.failed..' | Retries: '..t.retried..' | Dropped: '..t.dropped)
  add('Last sync requested: '..(self.lastSync and date('%c',self.lastSync) or 'Not yet'));add(IWL.GuildPresence:UpdateStatus())
  for _,m in ipairs(IWL.GuildRoster.members) do local p=IWL.ProfileSync:Get(m.name);if match(m.name) then add(m.name..' | '..IWL.GuildPresence:Status(m.name,m.online)..' | Profile: '..(p and p.snapshotUpdated and date('%c',p.snapshotUpdated) or 'Not received')) end end
 elseif mode=='Professions' then
  for _,m in ipairs(IWL.GuildRoster.members) do local p=IWL:IsOwnRosterCharacter(m.name) and IWL.Profiles:Own() or IWL.ProfileSync:Get(m.name);for _,v in ipairs(p and p.professions or {}) do local s=m.name..' | '..v.name..' '..v.skill..'/'..v.maxSkill;if match(s) then add(s) end end end
 elseif mode=='Roster history' and officer() then
  for _,r in ipairs(d.history) do local s=date('%Y-%m-%d',r.at)..' | '..r.kind..' | '..r.name..' | '..r.detail;if match(s) then add(s) end end
 elseif mode=='Activity' and officer() then
  for n,r in pairs(d.members) do if match(n) then add(n..' | Last observed online: '..(r.lastSeen and date('%Y-%m-%d',r.lastSeen) or 'Unknown')) end end
 elseif mode=='Raiding' then
  if officer() then for _,r in ipairs(d.attendance) do add(date('%Y-%m-%d %H:%M',r.at)..' | '..r.label..' | '..table.concat(r.names,', ')) end else add('Attendance records are local to officers.') end
 elseif mode=='Mains / Alts' then
  for n,main in pairs(d.alts) do if match(n..' '..main) then add(n..' -> '..main) end end
 end
 if #lines==0 then add('No matching records available.') end
 output:SetText(table.concat(lines,'\n'));output:SetHeight(math.max(420,#lines*18))
end
function M:Show(which)
 if not IWL:RequireIronWolves() then return end
 if not frame then
  frame=CreateFrame('Frame','IronWolvesManagementFrame',UIParent,'BackdropTemplate');frame:SetSize(850,600);frame:SetPoint('CENTER');frame:SetFrameStrata('DIALOG');frame:SetMovable(true);frame:EnableMouse(true);frame:RegisterForDrag('LeftButton');frame:SetScript('OnDragStart',frame.StartMoving);frame:SetScript('OnDragStop',frame.StopMovingOrSizing)
  frame:SetBackdrop({bgFile='Interface\\Buttons\\WHITE8X8',edgeFile='Interface\\Tooltips\\UI-Tooltip-Border',edgeSize=12});frame:SetBackdropColor(.06,.045,.025,.98);frame:SetBackdropBorderColor(.75,.55,.2,1)
  local title=frame:CreateFontString(nil,'OVERLAY','GameFontNormalLarge');title:SetPoint('TOPLEFT',15,-15);title:SetText('IRON WOLVES | Guild Management')
  local close=CreateFrame('Button',nil,frame,'UIPanelCloseButton');close:SetPoint('TOPRIGHT');close._iwlClose=true
  for i,n in ipairs({'Diagnostics','Professions','Roster history','Activity','Raiding','Mains / Alts'}) do local name=n;button(frame,name,12+(i-1)*138,-45,134,function() mode=name;M:Render() end) end
  search=CreateFrame('EditBox',nil,frame,'InputBoxTemplate');search:SetSize(220,25);search:SetPoint('TOPLEFT',20,-80);search:SetAutoFocus(false);search:SetScript('OnTextChanged',function() M:Render() end);search:SetScript('OnEscapePressed',function(s)s:ClearFocus() end)
  button(frame,'Sync now',255,-80,100,function() M:Sync();M:Render() end)
  entry=CreateFrame('EditBox',nil,frame,'InputBoxTemplate');entry:SetSize(220,25);entry:SetPoint('TOPLEFT',20,-115);entry:SetAutoFocus(false);entry:SetScript('OnEscapePressed',function(s)s:ClearFocus() end)
  button(frame,'Record attendance',255,-115,145,function() M:Attendance(entry:GetText()~='' and entry:GetText() or 'Raid') end)
  button(frame,'Set my main',410,-115,120,function() local n=entry:GetText();if IWL:IsGuildMemberName(n) then db().alts[IWL:Me()]=n;M:Render() end end)
  local hint=frame:CreateFontString(nil,'OVERLAY','GameFontHighlightSmall');hint:SetPoint('TOPLEFT',20,-147);hint:SetText('Search above. Second field: raid label or main name. Records are local unless shared by existing modules.')
  local scroll=CreateFrame('ScrollFrame',nil,frame,'UIPanelScrollFrameTemplate');scroll:SetPoint('TOPLEFT',20,-175);scroll:SetPoint('BOTTOMRIGHT',-35,20)
  local child=CreateFrame('Frame',nil,scroll);child:SetSize(780,420);scroll:SetScrollChild(child)
  output=child:CreateFontString(nil,'OVERLAY','GameFontHighlight');output:SetPoint('TOPLEFT');output:SetWidth(770);output:SetJustifyH('LEFT');output:SetJustifyV('TOP');output:SetWordWrap(true)
  hooksecurefunc(output,'SetHeight',function(_,h) child:SetHeight(h) end)
 end
 mode=which or mode or 'Diagnostics';frame:Show();self:Render()
end
local f=CreateFrame('Frame');f:RegisterEvent('GUILD_ROSTER_UPDATE');f:RegisterEvent('PLAYER_EQUIPMENT_CHANGED');f:RegisterEvent('PLAYER_LOGIN')
f:SetScript('OnEvent',function(_,event)
 if event=='GUILD_ROSTER_UPDATE' then C_Timer.After(1,function() M:Observe() end)
 elseif event=='PLAYER_LOGIN' then C_Timer.After(35,function() M:Observe() end)
 elseif not M.gearPending then M.gearPending=true;C_Timer.After(10,function() M.gearPending=false;if IWL:IsIronWolvesMember() then IWL.Profiles:CaptureSnapshot() end end) end
end)
SLASH_IWLMANAGEMENT1='/iwmanage';SlashCmdList.IWLMANAGEMENT=function() M:Show() end
