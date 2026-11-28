local ADDON, IWL = ...
local S = {}; IWL.ProfileSync = S
-- Read-only guild sharing: the client is not a trusted authority. No rank, officer,
-- loot or identity privileges are ever granted from profile messages.
local PREFIX = "IWPROFILE1"
local lastRequest, lastReply = {}, {}
local function clock() return (time and time()) or 0 end
local function norm(name) return IWL:Norm(name) end
local function safe(value,limit)
    value=tostring(value or ""):sub(1,limit or 180)
    return (value:gsub("%%","%%25"):gsub("|","%%7C"):gsub("\n","%%0A"):gsub("\r",""))
end
local function uns(value)
    return (tostring(value or ""):gsub("%%0A","\n"):gsub("%%7C","|"):gsub("%%25","%%"))
end
local function send(message,channel,target)
    if not IWL:IsIronWolvesMember() then return end
    local fn=(C_ChatInfo and C_ChatInfo.SendAddonMessage) or SendAddonMessage
    IWL.Transport:Send(PREFIX,message,channel,target)
end
local function member(name)
    if not IWL:IsIronWolvesMember() then return false end
    local wanted=norm(name)
    if not wanted then return false end
    local roster=IWL.GuildRoster and IWL.GuildRoster.members or {}
    for _,v in ipairs(roster) do
        if norm(v.name)==wanted then return true end
        -- Surnames are supported only when unique; never use this for officer authority.
        local first=v.name and v.name:match("^(%S+)")
        if first and norm(first)==wanted then
            local n=0
            for _,other in ipairs(roster) do
                if other.name and norm(other.name:match("^(%S+)"))==wanted then n=n+1 end
            end
            if n==1 then return true end
        end
    end
    return false
end
function S:Init()
    if self.ready then return end
    local register=(C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix) or RegisterAddonMessagePrefix
    if register then pcall(register,PREFIX) end
    self.ready=true
end
function S:Get(name)
    local db=IronWolvesGuildDB
    if not db or not db.sharedProfiles then return nil end
    local key=norm(name)
    if db.sharedProfiles[key or ""] then return db.sharedProfiles[key] end
    -- Forever roster surnames: only match a short sender name when unique.
    local first=name and name:match("^(%S+)%s+%S+")
    if first and member(name) then return db.sharedProfiles[norm(first) or ""] end
    return nil
end
function S:Request(name)
    if not member(name) or IWL:IsOwnRosterCharacter(name) then return end
    local key=norm(name);local t=clock()
    if lastRequest[key] and t-lastRequest[key]<120 then return end
    lastRequest[key]=t
    -- Ask guild members, not a web endpoint. Only the profile owner responds.
    send("Q|"..safe(name,80).."|"..tostring((self:Get(name) or {}).snapshotUpdated or 0),"GUILD")
end
function S:OnMessage(prefix,msg,channel,rawSender)
    if prefix~=PREFIX or not IWL:IsIronWolvesMember() or type(msg)~="string" or #msg>255 then return end
    if channel~="GUILD" and channel~="WHISPER" then return end
    local sender=norm(rawSender)
    if not sender or sender==norm(UnitName("player")) or not member(sender) then return end
    local op,a,b,c,d= strsplit("|",msg)
    if op=="Q" then
        if not IWL:IsOwnRosterCharacter(uns(a)) then return end
        local t=clock()
        if lastReply[sender] and t-lastReply[sender]<120 then return end
        lastReply[sender]=t
        local own=IWL.Profiles and IWL.Profiles:Own()
        if not own then return end
        local settings=IWL.Profiles:Settings()
        if settings.shareProfessions==false then return end
        -- No recipes, account identifiers, notes, officer data or private data.
        local stamp=tonumber(own.snapshotUpdated or own.updated or t) or t
        send("H|"..stamp.."|"..safe(own.class,30).."|"..tostring(own.level or 0),"WHISPER",rawSender)
        local bio=safe(own.about,500)
        -- 180-byte chunks preserve addon message length limits.
        for i=1,4 do
            local part=bio:sub((i-1)*175+1,i*175)
            if part~="" then send("B|"..stamp.."|"..i.."|"..part,"WHISPER",rawSender) end
        end
        for i,prof in ipairs(own.professions or {}) do
            if i<=6 then send("P|"..stamp.."|"..safe(prof.name,55).."|"..(tonumber(prof.skill) or 0).."|"..(tonumber(prof.maxSkill) or 0),"WHISPER",rawSender) end
        end
        -- Item links are not broadcast: many links exceed the message budget.
        -- Send item IDs and quality; receiver can resolve icon and tooltip from cache.
        for slot,gear in pairs(own.equipment or {}) do
            local itemID=gear.link and gear.link:match("item:(%d+)")
            if itemID and tonumber(slot) and tonumber(slot)<=19 then
                send("E|"..stamp.."|"..slot.."|"..itemID.."|"..(tonumber(gear.quality) or -1),"WHISPER",rawSender)
            end
        end
    elseif channel=="WHISPER" and (op=="H" or op=="B" or op=="P" or op=="E") then
        local stamp=tonumber(a)
        if not stamp or stamp<1 or stamp>clock()+300 or clock()-stamp>2592000 then return end
        IronWolvesGuildDB.sharedProfiles=IronWolvesGuildDB.sharedProfiles or {}
        local key=sender
        local p=IronWolvesGuildDB.sharedProfiles[key]
        if not p or (p.snapshotUpdated or 0)<stamp then
            p={snapshotUpdated=stamp,professions={},equipment={},parts={}}
            IronWolvesGuildDB.sharedProfiles[key]=p
        end
        if p.snapshotUpdated~=stamp then return end
        if op=="H" then p.class=uns(b);p.level=tonumber(c)
        elseif op=="B" then
            local idx=tonumber(b)
            if idx and idx>=1 and idx<=4 and #(c or "")<=175 then
                p.parts[idx]=c;local parts={}
                for i=1,4 do if p.parts[i] then parts[#parts+1]=p.parts[i] end end
                p.about=uns(table.concat(parts)):sub(1,500)
            end
        elseif op=="P" then
            if #p.professions<6 then
                local name=uns(b)
                if #name<=55 then p.professions[#p.professions+1]={name=name,skill=tonumber(c) or 0,maxSkill=tonumber(d) or 0} end
                p.professionsUpdated=stamp
            end
        elseif op=="E" then
            local slot,id,quality=tonumber(b),tonumber(c),tonumber(d)
            if slot and slot>=1 and slot<=19 and id and id>0 then
                local link="item:"..id
                local icon=GetItemIcon and GetItemIcon(id)
                p.equipment[slot]={link=link,icon=icon,quality=quality}
            end
        end
        if IWL.Management then IWL.Management:RefreshSoon() end
    end
end
