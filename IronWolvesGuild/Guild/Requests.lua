local ADDON,IWL=...
local R={};IWL.GuildRequests=R
local PREFIX="IWREQ490"
local CATS={"Dungeons","Quests / Leveling","PvP / Battlegrounds","Professions / Crafting","Group Activities","General Help"}
local function now() return (time and time()) or 0 end
local function norm(n) return IWL:Norm(n) end
local function member(n)
 if not IWL:IsIronWolvesMember() then return false end
 local key=norm(n);if not key then return false end
 local roster=IWL.GuildRoster and IWL.GuildRoster.members or {}
 for _,v in ipairs(roster) do
  if norm(v.name)==key then return true end
  local first=v.name and v.name:match("^(%S+)")
  if first and norm(first)==key then
   local matches=0
   for _,other in ipairs(roster) do if other.name and norm(other.name:match("^(%S+)"))==key then matches=matches+1 end end
   if matches==1 then return true end
  end
 end
 return false
end
local function encode(s,n)
 s=tostring(s or ""):sub(1,n or 120)
 return (s:gsub("%%","%%25"):gsub("|","%%7C"):gsub("\n"," "):gsub("\r"," "))
end
local function decode(s) return (tostring(s or ""):gsub("%%7C","|"):gsub("%%25","%%")) end
local function db()
 if not IronWolvesGuildDB then return nil end
 IronWolvesGuildDB.requests=IronWolvesGuildDB.requests or {}
 return IronWolvesGuildDB.requests
end
local function send(msg,channel,target)
 if not IWL:IsIronWolvesMember() or #msg>250 then return end
 local fn=(C_ChatInfo and C_ChatInfo.SendAddonMessage) or SendAddonMessage
 IWL.Transport:Send(PREFIX,msg,channel or "GUILD",target)
end
local function pack(r)
 return table.concat({"D",r.id,r.updated,r.category,encode(r.owner,50),r.status,encode(r.volunteer or "",50),encode(r.title,55),encode(r.description,95)},"|")
end
local function notify() if R.onChange then R.onChange() end end
function R:Init()
 if self.initialized then return end
 local reg=(C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix) or RegisterAddonMessagePrefix
 if reg then pcall(reg,PREFIX) end
 self.initialized=true
end
function R:List()
 local out={};for _,r in pairs(db() or {}) do out[#out+1]=r end
 table.sort(out,function(a,b) return (a.updated or 0)>(b.updated or 0) end)
 return out
end
function R:Create(cat,title,description)
 if not IWL:IsIronWolvesMember() then return false,"Iron Wolves membership required" end
 cat=tonumber(cat);title=tostring(title or ""):match("^%s*(.-)%s*$");description=tostring(description or "")
 if not cat or cat<1 or cat>#CATS or #title<3 or #title>55 or #description>95 then return false,"Title: 3-55 characters; description: up to 95" end
 local owner=UnitName("player");if not owner then return false,"Character unavailable" end
 local t=now();self.seq=(self.seq or 0)+1
 local id=encode(owner,30).."-"..t.."-"..self.seq
 local r={id=id,owner=owner,category=cat,title=title,description=description,status="OPEN",volunteer="",updated=t}
 db()[id]=r;send(pack(r));notify();return true
end
function R:Act(id,action)
 if not IWL:IsIronWolvesMember() then return end
 local r=db() and db()[id];if not r then return end
 local me=norm(UnitName("player"));local owner=norm(r.owner)==me
 if action=="CLAIM" and r.status=="OPEN" then
  r.status="CLAIMED";r.volunteer=UnitName("player")
 elseif action=="COMPLETE" and owner and r.status~="COMPLETED" then r.status="COMPLETED"
 elseif action=="REOPEN" and owner and r.status~="OPEN" then r.status="OPEN";r.volunteer=""
 elseif action=="UNCLAIM" and r.status=="CLAIMED" and (owner or norm(r.volunteer)==me) then r.status="OPEN";r.volunteer=""
 else return end
 r.updated=math.max(now(),(r.updated or 0)+1)
 send(pack(r));notify()
end
local lastSync=0
function R:RequestSync()
 if not IWL:IsIronWolvesMember() or now()-lastSync<120 then return end
 lastSync=now();send("Q")
end
function R:OnMessage(prefix,msg,channel,rawSender)
 if prefix~=PREFIX or not IWL:IsIronWolvesMember() or type(msg)~="string" or #msg>250 then return end
 if channel~="GUILD" and channel~="WHISPER" then return end
 local sender=norm(rawSender)
 if not sender or sender==norm(UnitName("player")) or not member(sender) then return end
 if msg=="Q" then
  local list=self:List()
  for i=1,math.min(15,#list) do
   local r=list[i]
   if C_Timer and C_Timer.After then C_Timer.After((i-1)*0.25,function()send(pack(r),"WHISPER",rawSender)end) end
  end
  return
 end
 local op,id,stamp,cat,owner,status,volunteer,title,description=strsplit("|",msg)
 if op~="D" or not id or #id>85 or not stamp or not cat then return end
 stamp=tonumber(stamp);cat=tonumber(cat)
 if not stamp or stamp>now()+300 or stamp<now()-2592000 or not cat or cat<1 or cat>#CATS then return end
 owner=decode(owner);volunteer=decode(volunteer);title=decode(title);description=decode(description)
 if #title<3 or #title>55 or #description>95 or #owner>50 or #volunteer>50 then return end
 if status~="OPEN" and status~="CLAIMED" and status~="COMPLETED" then return end
 if not member(owner) or (volunteer~="" and not member(volunteer)) then return end
 if not id:find("^"..owner:gsub("([^%w])","%%%1").."%-") then return end
 local store=db();if not store then return end
 local prev=store[id]
 -- Owner may publish all changes; other guild members can only claim an open
 -- request or release their own claim. This is validation, not cryptographic auth.
 if prev then
  if stamp<prev.updated or (stamp==prev.updated and channel~="WHISPER") then return end
  if norm(sender)~=norm(owner) then
   if norm(prev.owner)~=norm(owner) or cat~=prev.category or title~=prev.title or description~=prev.description then return end
   local claim=prev.status=="OPEN" and status=="CLAIMED" and norm(volunteer)==sender
   local release=prev.status=="CLAIMED" and norm(prev.volunteer)==sender and status=="OPEN" and volunteer==""
   if not claim and not release then return end
  end
 elseif norm(sender)~=norm(owner) then return end
 store[id]={id=id,updated=stamp,category=cat,owner=owner,status=status,volunteer=volunteer,title=title,description=description}
 notify()
end
R.categories=CATS
