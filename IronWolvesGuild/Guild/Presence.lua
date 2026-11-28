local ADDON, IWL = ...
local Presence = {seen={}, lastPing=0, lastReply=0, warned=false, latest='0.8.1'}
IWL.GuildPresence = Presence
local PREFIX = 'IWGC5'
local LOCAL_VERSION = '0.8.1'
local function newer(remote, localVersion)
 local r,l={},{}
 for n in tostring(remote or ''):gmatch('%d+') do r[#r+1]=tonumber(n) end
 for n in tostring(localVersion or ''):gmatch('%d+') do l[#l+1]=tonumber(n) end
 if #r==0 or #l==0 then return false end
 for i=1,math.max(#r,#l) do
  if (r[i] or 0)~=(l[i] or 0) then return (r[i] or 0)>(l[i] or 0) end
 end
 return false
end
local function now() return time() end
local function nameKey(n)
 if type(n)~='string' then return nil end
 return (n:match('^([^%- ]+)') or n):lower()
end
function Presence:Init()
 if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
  pcall(C_ChatInfo.RegisterAddonMessagePrefix,PREFIX)
 elseif RegisterAddonMessagePrefix then pcall(RegisterAddonMessagePrefix,PREFIX) end
 self.seen[nameKey(UnitName('player'))]={at=now(),version=LOCAL_VERSION}
end
function Presence:Send(message,channel,target)
 if not IWL:IsIronWolvesMember() then return end
 local send=C_ChatInfo and C_ChatInfo.SendAddonMessage or SendAddonMessage
 IWL.Transport:Send(PREFIX,message,channel or 'GUILD',target)
end
function Presence:Query(force)
 if not IWL:IsIronWolvesMember() then return end
 if not (IWL.GuildRoster and IWL.GuildRoster.ready) then
  if IWL.GuildRoster then IWL.GuildRoster:Refresh() end
  if not (IWL.GuildRoster and IWL.GuildRoster.ready) then return end
 end
 if not force and now()-self.lastPing<120 then return end
 if force and now()-self.lastPing<30 then return end
 self.lastPing=now()
 self:Send('Q|'..LOCAL_VERSION,'GUILD')
end
function Presence:OnMessage(prefix,msg,channel,sender)
 if prefix~=PREFIX or not IWL:IsIronWolvesMember() then return end
 local key=nameKey(sender)
 if not key then return end
 -- Never infer guild membership from a message alone; only accept names in our roster.
 local found=false
 local matches=0
 if IWL.GuildRoster and not IWL.GuildRoster.ready then IWL.GuildRoster:Refresh() end
 for _,m in ipairs(IWL.GuildRoster and IWL.GuildRoster.members or {}) do
  if nameKey(m.name)==key and m.online then found=true;matches=matches+1 end
 end
 if not found or matches~=1 then return end
 local kind,version=msg:match('^(%a)|([%d%.]+)$')
 if kind~='Q' and kind~='A' then return end
 self.seen[key]={at=now(),version=version}
 if newer(version,self.latest) then self.latest=version end
 if newer(version,LOCAL_VERSION) and not self.warned then
  self.warned=true
  if IWL.Print then IWL:Print('A newer Guild Companion version was detected: v'..version..' (installed: v'..LOCAL_VERSION..'). Please update from your guild distribution channel.') end
  if UIErrorsFrame and UIErrorsFrame.AddMessage then UIErrorsFrame:AddMessage('Iron Wolves Guild Companion update available: v'..version,1,.75,.2) end
 end
 if kind=='Q' and now()-self.lastReply>=20 then
  self.lastReply=now()
  if C_Timer and C_Timer.After then
   C_Timer.After(math.random(1,4),function() Presence:Send('A|'..LOCAL_VERSION,'GUILD') end)
  else self:Send('A|'..LOCAL_VERSION,'GUILD') end
 end
 if IWL.GuildUI then
  if IWL.GuildUI.updateLabel then IWL.GuildUI.updateLabel:SetText(self:UpdateStatus()) end
  if IWL.GuildUI.RefreshPresence then IWL.GuildUI:RefreshPresence() end
 end
end
function Presence:Status(name,online)
 if not online then return 'Offline' end
 local record=self.seen[nameKey(name)]
 if record and now()-record.at<=3900 then return 'v'..record.version end
 return 'Unknown'
end

function Presence:UpdateStatus()
 if newer(self.latest,LOCAL_VERSION) then return 'Update available: v'..self.latest..'  |  Installed: v'..LOCAL_VERSION end
 return 'Installed: v'..LOCAL_VERSION..'  |  Latest detected: v'..self.latest
end
