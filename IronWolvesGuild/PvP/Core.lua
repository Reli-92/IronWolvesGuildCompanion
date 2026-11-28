local ADDON, IWL = ...
local P = {}; IWL.PvP = P
local function now() return (time and time()) or 0 end
local function player() return (UnitName and UnitName("player")) or "Unknown" end
local function db()
    IronWolvesGuildDB = IronWolvesGuildDB or {}
    IronWolvesGuildDB.pvp = IronWolvesGuildDB.pvp or {version=1, snapshots={}, events={}, observed={}, sequence=0}
    return IronWolvesGuildDB.pvp
end
local function stamp() return date and date("%Y-%m-%d %H:%M",now()) or tostring(now()) end
function P:Init()
    self.data=db()
    self:Snapshot()
end
function P:Snapshot()
    local d=db(); local me=player()
    local hk=nil
    if type(GetPVPLifetimeStats)=="function" then
        local ok, kills=pcall(GetPVPLifetimeStats)
        if ok and type(kills)=="number" then hk=kills end
    end
    d.snapshots[me]={name=me, lifetimeHK=hk, updated=now(), source=hk and "GetPVPLifetimeStats" or "Unavailable"}
    return hk
end
function P:Diagnostic()
    local funcs={"GetPVPLifetimeStats","GetPVPThisWeekStats","GetPVPYesterdayStats","GetBattlefieldScore","GetNumBattlefieldScores","GetBattlefieldStatus","CombatLogGetCurrentEventInfo","SendAddonMessage","RegisterAddonMessagePrefix"}
    IWL:Print("PvP API diagnostic (availability does not guarantee Forever compatibility):")
    for _,f in ipairs(funcs) do IWL:Print(f..": "..(type(_G[f])=="function" and "available" or "unavailable")) end
    local chat=_G.C_ChatInfo
    IWL:Print("C_ChatInfo.SendAddonMessage: "..(chat and type(chat.SendAddonMessage)=="function" and "available" or "unavailable"))
    IWL:Print("C_ChatInfo.RegisterAddonMessagePrefix: "..(chat and type(chat.RegisterAddonMessagePrefix)=="function" and "available" or "unavailable"))
    local hk=self:Snapshot()
    IWL:Print("Lifetime honorable kills: "..(hk and tostring(hk) or "unavailable").."; no historical World/BG split inferred.")
end
function P:CanConfirm()
    return IWL:IsGuildOfficer(player())
end
function P:AddEvent(title, attendee)
    if not self:CanConfirm() then IWL:Print("Only guild ranks 1-3 may confirm PvP events.");return end
    title=(title or ""):gsub("^%s+",""):gsub("%s+$","")
    attendee=(attendee or ""):gsub("^%s+",""):gsub("%s+$","")
    if #title<3 or #title>70 or #attendee<2 or #attendee>60 then IWL:Print("Usage: /iwg pvp event Event Name ; Character");return end
    local known=false
    for _,m in ipairs(IWL.GuildRoster.members or {}) do if IWL:Norm(m.name)==IWL:Norm(attendee) then known=true;attendee=m.name;break end end
    if not known then IWL:Print("Character not found in current guild roster. Refresh roster first.");return end
    local d=db();d.sequence=(d.sequence or 0)+1
    local id=player()..":"..tostring(now())..":"..tostring(d.sequence)
    d.events[id]={id=id,title=title,character=attendee,officer=player(),at=now(),status="local-confirmed"}
    IWL:Print("Locally confirmed: "..attendee.." attended "..title..". Not yet guild-synchronized.")
    if IWL.GuildUI then IWL.GuildUI:Refresh() end
end
function P:Rows(category)
    if category=="world" and self.Overlord then
        local ov=self.Overlord:Get()
        if ov.state=="ready" then
            local rows={}
            for _,m in ipairs(ov.members) do rows[#rows+1]={name=m.name,world=m.kills,captures=m.captures,source="Overlord"} end
            return rows
        end
    end
    local d=db();local result={};local names={}
    for _,m in ipairs(IWL.GuildRoster.members or {}) do names[IWL:Norm(m.name)]=true end
    local function row(name)
        local key=IWL:Norm(name)
        if not key or not names[key] then return nil end
        if not result[key] then result[key]={name=name,events=0,world=nil,bg=nil,lifetime=nil} end
        return result[key]
    end
    for _,v in pairs(d.snapshots or {}) do
        local r=row(v.name)
        if r and type(v.lifetimeHK)=="number" then r.lifetime=v.lifetimeHK end
    end
    for _,v in pairs(d.events or {}) do
        local r=row(v.character)
        if r then r.events=r.events+1 end
    end
    local out={};for _,v in pairs(result) do out[#out+1]=v end
    table.sort(out,function(a,b)
        local function val(r) return category=="events" and r.events or category=="overview" and r.events or -1 end
        if val(a)~=val(b) then return val(a)>val(b) end
        return a.name:lower()<b.name:lower()
    end)
    return out
end
function P:Status()
    local d=db();local events=0;for _ in pairs(d.events) do events=events+1 end
    local ov=self.Overlord and self.Overlord:Get()
    return "Local event records: "..events.." | Overlord: "..(ov and ov.state or "unavailable").." | Guild sync: not enabled"
end
