local ADDON, IWL = ...
local P = IWL.PvP
local O = {}
P.Overlord = O

local function guildName()
    if type(GetGuildInfo) ~= "function" then return nil end
    local ok, name = pcall(GetGuildInfo, "player")
    if ok and type(name) == "string" and name ~= "" then return name end
end
local function rosterSet()
    local names = {}
    for _, member in ipairs((IWL.GuildRoster and IWL.GuildRoster.members) or {}) do
        local key = IWL:Norm(member.name)
        if key then names[key] = member.name end
    end
    return names
end
function O:Read()
    local result = {state="missing", members={}, guild=nil, rating=nil, summary=nil, fetched=(time and time()) or 0}
    if type(_G.Overlord) ~= "table" or type(_G.Overlord.Leaderboard) ~= "table" then
        result.state="missing"
        if type(IsAddOnLoaded)=="function" then
            local ok, loaded=pcall(IsAddOnLoaded,"Overlord")
            if ok and loaded then result.state="unsupported" end
        end
        return result
    end
    local lb = _G.Overlord.Leaderboard
    if type(lb.GetGuildMembers) ~= "function" then result.state="unsupported"; return result end
    local guild = guildName()
    result.guild = guild
    if not guild then result.state="not-in-guild"; return result end
    local ok, members = pcall(lb.GetGuildMembers, lb, guild)
    if not ok then result.state="error"; return result end
    if type(lb.GetGuildRating) == "function" then
        local success, rating = pcall(lb.GetGuildRating, lb, guild)
        if success and type(rating)=="table" then
            result.rating={points=tonumber(rating.points),kills=tonumber(rating.kills),zones=tonumber(rating.zones),outposts=tonumber(rating.outposts),keeps=tonumber(rating.keeps)}
        end
    end
    if type(lb.GetGuildMembersSummary) == "function" then
        local success, summary = pcall(lb.GetGuildMembersSummary, lb, guild)
        if success and type(summary)=="table" then result.summary=summary end
    end
    if type(members) ~= "table" then result.state="rebuilding"; return result end
    local roster=rosterSet()
    for _, member in ipairs(members) do
        if type(member)=="table" and type(member.name)=="string" then
            local key=IWL:Norm(member.name)
            if key and roster[key] then
                result.members[#result.members+1]={name=roster[key], kills=math.max(0,tonumber(member.kills) or 0),captures=math.max(0,tonumber(member.captures) or 0),source="Overlord"}
            end
        end
    end
    table.sort(result.members,function(a,b) if a.kills~=b.kills then return a.kills>b.kills end return a.name<b.name end)
    result.state="ready"
    return result
end
function O:Refresh()
    self.current=self:Read()
    return self.current
end
function O:Get()
    return self.current or self:Refresh()
end
