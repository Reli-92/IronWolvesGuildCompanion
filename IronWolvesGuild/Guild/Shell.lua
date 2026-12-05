local _, IWL = ...
local S={}; IWL.GuildShell=S
local panel, scroll, body, chat, input, action, search
local mode
local function db() IronWolvesGuildDB.shell=IronWolvesGuildDB.shell or {chat={},blocked={}}; return IronWolvesGuildDB.shell end
local function label(p,x,y,w,font) local t=p:CreateFontString(nil,'OVERLAY',font or 'GameFontHighlight');t:SetPoint('TOPLEFT',x,y);t:SetWidth(w);t:SetJustifyH('LEFT');t:SetJustifyV('TOP');return t end
local function btn(p,text,x,y,w,fn) local b=CreateFrame('Button',nil,p,'UIPanelButtonTemplate');b:SetSize(w,24);b:SetPoint('TOPLEFT',x,y);b:SetText(text);b:SetScript('OnClick',fn);return b end
local function clean(s) return tostring(s or ''):gsub('|','||') end
local function officer() return IWL.Permissions:Can('officer_dashboard') end
local function profile(m) return IWL:IsOwnRosterCharacter(m.name) and IWL.Profiles:Own() or IWL.ProfileSync:Get(m.name) end
local function inset(parent,x,y,w,h,title)
 local f=CreateFrame('Frame',nil,parent,BackdropTemplateMixin and 'BackdropTemplate' or nil);f:SetPoint('TOPLEFT',x,y);f:SetSize(w,h)
 local bg=f:CreateTexture(nil,'BACKGROUND');bg:SetAllPoints();bg:SetColorTexture(.065,.055,.04,1)
 if f.SetBackdrop then f:SetBackdrop({edgeFile='Interface\\Tooltips\\UI-Tooltip-Border',edgeSize=12});f:SetBackdropBorderColor(.65,.51,.28,1) end
 label(f,10,-9,w-20,'GameFontNormal'):SetText(title);return f
end
local function bar(parent,x,y,w,name,r,g,b)
 local t=label(parent,x,y,95,'GameFontHighlightSmall');t:SetText(name);t:SetTextColor(r,g,b)
 local track=parent:CreateTexture(nil,'ARTWORK');track:SetPoint('TOPLEFT',x+100,y-2);track:SetSize(w,11);track:SetColorTexture(.15,.13,.10,1)
 local fill=parent:CreateTexture(nil,'OVERLAY');fill:SetPoint('LEFT',track,'LEFT');fill:SetHeight(11);fill:SetTexture('Interface\\TargetingFrame\\UI-StatusBar');fill:SetVertexColor(r,g,b)
 local n=label(parent,x+105+w,y,35,'GameFontNormalSmall')
 return function(v,max) fill:SetWidth(math.max(.01,w*v/math.max(1,max)));n:SetText(v) end
end
local classes={'WARRIOR','PALADIN','HUNTER','ROGUE','PRIEST','SHAMAN','MAGE','WARLOCK','DRUID'}
local function color(c) local v=RAID_CLASS_COLORS and RAID_CLASS_COLORS[c];return v and v.r or .8,v and v.g or .7,v and v.b or .4 end
local function makeOverview(parent)
 local f=CreateFrame('Frame',nil,parent);f:SetAllPoints();f:Hide()
 local summary=inset(f,12,-42,180,240,'Guild census');f.summary=label(summary,12,-38,156,'GameFontHighlight')
 local cl=inset(f,200,-42,420,240,'Classes');f.bars={}
 for i,c in ipairs(classes) do local r,g,b=color(c);f.bars[c]=bar(cl,12,-30-(i-1)*22,260,c:sub(1,1)..c:sub(2):lower(),r,g,b) end
 local lv=inset(f,628,-42,395,240,'Levels');f.levels={}
 for i=1,60 do local col=lv:CreateTexture(nil,'ARTWORK');col:SetPoint('BOTTOMLEFT',12+(i-1)*6,30);col:SetWidth(4);col:SetColorTexture(.85,.65,.25,1);f.levels[i]=col end
 for i=1,60,10 do label(lv,10+(i-1)*6,-215,25,'GameFontDisableSmall'):SetText(i) end
 local pr=inset(f,12,-290,1011,142,'Professions — members with shared data');f.prof={}
 for i,n in ipairs({'Alchemy','Blacksmithing','Enchanting','Engineering','Herbalism','Leatherworking','Mining','Skinning','Tailoring','Cooking','First Aid','Fishing'}) do f.prof[n]=bar(pr,12+math.floor((i-1)/4)*330,-30-((i-1)%4)*25,175,n,.79,.65,.34) end
 local act=inset(f,12,-440,490,150,'Activity');f.online=bar(act,12,-40,320,'Online',.35,.8,.3);f.offline=bar(act,12,-75,320,'Offline',.55,.55,.55)
 local hist=inset(f,510,-440,513,150,'Recent observed guild changes');f.history=label(hist,12,-30,485,'GameFontHighlightSmall')
 return f
end
local function updateOverview(f,members,count,online)
 local cc,ll,pp,total={},{},{},0
 for _,m in ipairs(members) do local c=m.classFile or (m.class or ''):upper();cc[c]=(cc[c] or 0)+1;local l=tonumber(m.level) or 0;total=total+l;ll[l]=(ll[l] or 0)+1;local p=profile(m);local seen={};for _,v in ipairs(p and p.professions or {}) do if v.name and not seen[v.name] then pp[v.name]=(pp[v.name] or 0)+1;seen[v.name]=true end end end
 f.summary:SetText(count..' members\n\nOnline: '..online..'\nOffline: '..(count-online)..'\n\nAverage level: '..string.format('%.1f',total/math.max(1,count)))
 local max=1;for _,n in pairs(cc) do max=math.max(max,n) end;for c,fn in pairs(f.bars) do fn(cc[c] or 0,max) end
 max=1;for _,n in pairs(ll) do max=math.max(max,n) end;for i,col in ipairs(f.levels) do local n=ll[i] or 0;col:SetHeight(math.max(1,165*n/max));if n>0 then col:Show() else col:Hide() end end
 max=1;for _,n in pairs(pp) do max=math.max(max,n) end;for n,fn in pairs(f.prof) do fn(pp[n] or 0,max) end
 f.online(online,count);f.offline(count-online,count)
 local lines={};if officer() then for i,r in ipairs((IronWolvesGuildDB.management or {}).history or {}) do if i>6 then break end;lines[#lines+1]=clean(tostring(r.kind)..'  '..tostring(r.name)) end end;f.history:SetText(#lines>0 and table.concat(lines,'\n') or 'No accessible history recorded.')
end
function S:Create(parent)
 panel=CreateFrame('Frame',nil,parent);panel:SetAllPoints();panel:Hide()
 local bg=panel:CreateTexture(nil,'BACKGROUND');bg:SetAllPoints();bg:SetColorTexture(.075,.065,.045,1)
 self.overview=makeOverview(panel)
 self.sidebar=inset(panel,755,-42,268,550,'Online members');self.sidebar.rows={}
 for i=1,25 do self.sidebar.rows[i]=label(self.sidebar,10,-30-(i-1)*20,248,'GameFontHighlightSmall') end
 self.title=label(panel,12,-10,950,'GameFontNormalLarge')
 search=CreateFrame('EditBox',nil,panel,'InputBoxTemplate');search:SetSize(250,25);search:SetPoint('TOPLEFT',18,-40);search:SetAutoFocus(false);search:SetScript('OnTextChanged',function() S:Render() end);search:SetScript('OnEscapePressed',function(s)s:ClearFocus()end)
 scroll=CreateFrame('ScrollFrame',nil,panel,'UIPanelScrollFrameTemplate');scroll:SetPoint('TOPLEFT',12,-80);scroll:SetPoint('BOTTOMRIGHT',-32,45)
 local child=CreateFrame('Frame',nil,scroll);child:SetSize(980,500);scroll:SetScrollChild(child);self.child=child
 body=label(child,5,-5,970);body:SetWordWrap(true)
 input=CreateFrame('EditBox',nil,panel,'InputBoxTemplate');input:SetSize(700,26);input:SetPoint('BOTTOMLEFT',18,10);input:SetAutoFocus(false)
 input:SetScript('OnEscapePressed',function(s)s:ClearFocus()end)
 input:SetScript('OnEnterPressed',function(s) if mode=='Chat' and IWL:IsIronWolvesMember() and s:GetText()~='' then SendChatMessage(s:GetText(),'GUILD');s:SetText('');s:ClearFocus() end end)
 action=btn(panel,'Action',290,-40,180,function() if mode=='Bank' then if IWL.Management then IWL.Management:Show() end elseif mode=='Info & Log' then S:Native() elseif mode=='Blacklist' and officer() then local n=input:GetText();if n~='' then db().blocked[n]={at=time()};input:SetText('');S:Render() end elseif mode=='Professions' and IWL.Management then IWL.Management:Sync() end end)
end
function S:Hide() if panel then panel:Hide();input:ClearFocus();search:ClearFocus() end end
function S:Show(parent,page) if not panel then self:Create(parent) end;mode=page;panel:Show();self:Render() end
function S:Render()
 if not panel or not panel:IsShown() or not IWL:IsIronWolvesMember() then return end
 self.title:SetText(mode);local lines={};local q=(search:GetText() or ''):lower()
 local function add(s) lines[#lines+1]=s end
 local function match(s) return q=='' or s:lower():find(q,1,true) end
 local members=IWL.GuildRoster.members or {};local count,online=IWL.GuildRoster:Counts()
 input:Hide();action:Hide();search:Show();self.overview:Hide();self.sidebar:Hide();scroll:Show();scroll:ClearAllPoints();scroll:SetPoint('TOPLEFT',12,-80);scroll:SetPoint('BOTTOMRIGHT',-32,45);body:SetWidth(970);self.child:SetWidth(980)
 if mode=='Chat' then
  search:Hide();input:Show();self.sidebar:Show();scroll:ClearAllPoints();scroll:SetPoint('TOPLEFT',12,-42);scroll:SetPoint('BOTTOMRIGHT',-300,45);body:SetWidth(710);self.child:SetWidth(720);local list={};for _,m in ipairs(members) do if m.online then list[#list+1]=m end end;table.sort(list,function(a,b)return a.level>b.level end);for i,t in ipairs(self.sidebar.rows) do local m=list[i];if m then local r,g,b=color(m.classFile);t:SetText(m.level..'  '..clean(m.name)..'  '..clean(m.zone));t:SetTextColor(r,g,b) else t:SetText('') end end;add('|cffffcc66Guild chat  •  '..online..' / '..count..' online|r');add('')
  for _,r in ipairs(db().chat) do add('|cff888888'..date('%m/%d %H:%M',r.at)..'|r  |cffffcc66['..clean(r.name)..']|r  |cff40ff40'..clean(r.text)..'|r') end
 elseif mode=='Overview' then
  search:Hide();scroll:Hide();self.overview:Show();updateOverview(self.overview,members,count,online);return
 elseif mode=='Professions' then
  action:SetText('Sync profiles');action:Show();add('|cffffcc66Member  /  Profession  /  Skill|r');for _,m in ipairs(members) do local p=profile(m);for _,v in ipairs(p and p.professions or {}) do local s=m.name..'  /  '..tostring(v.name)..'  /  '..tostring(v.skill)..'/'..tostring(v.maxSkill);if match(s) then add(clean(s)) end end end
 elseif mode=='Info & Log' then
  action:SetText('Blizzard guild window');action:Show();add('|cffffcc66Message of the day|r');add(clean(GetGuildRosterMOTD and GetGuildRosterMOTD() or 'Unavailable'));add('');add('|cffffcc66Guild information|r');add(clean(GetGuildInfoText and GetGuildInfoText() or 'Unavailable'));add('');add('|cffffcc66Locally observed guild history|r');if officer() then for _,r in ipairs((IronWolvesGuildDB.management or {}).history or {}) do local s=date('%Y-%m-%d',r.at)..'  '..r.kind..'  '..r.name..'  '..r.detail;if match(s) then add(clean(s)) end end else add('Officer access required for local history.') end
 elseif mode=='Ranks' then
  add('|cffffcc66Guild ranks and members|r');local ranks={};for _,m in ipairs(members) do ranks[m.index or 99]=m.rank end;for i=0,99 do if ranks[i] then add('');add('|cffffcc66'..(i+1)..'. '..clean(ranks[i])..'|r');for _,m in ipairs(members) do if m.index==i and match(m.name) then add('    '..clean(m.name)..'  •  '..m.level) end end end end
 elseif mode=='Blacklist' then
  if officer() then input:Show();action:SetText('Add local entry');action:Show();add('Local officer watchlist — not shared or enforced. Enter character name below.');for n,r in pairs(db().blocked) do if match(n) then add(clean(n)..'  •  '..date('%Y-%m-%d',r.at)) end end else add('Officer access required.') end
 elseif mode=='Bank' then
  search:Hide();add('Guild bank data is not yet integrated. No balance or transaction history is available.');add('Use Blizzard’s guild bank at a banker for authoritative data.')
 elseif mode=='Hall of Fame' then
  add('|cffffcc66Shared equipment profiles|r');for _,m in ipairs(members) do local p=profile(m);if p and p.equipment and match(m.name) then local n=0;for _ in pairs(p.equipment) do n=n+1 end;add(clean(m.name)..'  •  Level '..m.level..'  •  '..n..' shared equipment slots') end end;add('');add('Find game scores in Games and PvP stats in Hall of Fame.')
 end
 if #lines==0 then add('No records available.') end
 body:SetText(table.concat(lines,'\n'));self.child:SetHeight(math.max(500,(body:GetStringHeight() or 0)+20));if mode=='Chat' then scroll:SetVerticalScroll(scroll:GetVerticalScrollRange()) end
end
local events=CreateFrame('Frame');events:RegisterEvent('CHAT_MSG_GUILD');events:SetScript('OnEvent',function(_,_,msg,sender) if not IWL:IsIronWolvesMember() or not IronWolvesGuildDB then return end;local t=db().chat;t[#t+1]={at=time(),name=sender,text=msg};while #t>500 do table.remove(t,1) end;if mode=='Chat' then S:Render() end end)
function S:Native() self.bypass=true;IWL.GuildUI:Hide();if ToggleGuildFrame then ToggleGuildFrame() elseif ToggleCommunitiesFrame then ToggleCommunitiesFrame() end;self.bypass=false end
local function redirect()
 if S.bypass or not IWL:IsIronWolvesMember() or (InCombatLockdown and InCombatLockdown()) then return end
 if IronWolvesGuildDB and IronWolvesGuildDB.nativeGuildWindow then return end
 local native=GuildFrame or CommunitiesFrame
 if native and native:IsShown() then native:Hide();IWL.GuildUI:Toggle() end
end
SLASH_IWLNATIVE1='/iwlnative';SlashCmdList.IWLNATIVE=function() S:Native() end
SLASH_IWLGUILDHOOK1='/iwlguildhook';SlashCmdList.IWLGUILDHOOK=function() IronWolvesGuildDB.nativeGuildWindow=not IronWolvesGuildDB.nativeGuildWindow;IWL:Print('Native guild window: '..tostring(IronWolvesGuildDB.nativeGuildWindow)) end
