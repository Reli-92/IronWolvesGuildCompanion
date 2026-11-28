local ADDON, IWL = ...
local P = {}
IWL.Permissions = P
-- Guild ranks shown as 1-10 in the game are indexed 0-9 by the API.
-- Trial Knight Commanders (index 3) have the same addon officer access as Lords (index 2).
function P:IsOfficerIndex(index)
    return type(index)=="number" and index>=0 and index<=3
end
function P:PlayerRankIndex()
    if IsInGuild and not IsInGuild() then return nil end
    if GetGuildInfo then
        local ok, _, _, index = pcall(GetGuildInfo,"player")
        if ok and type(index)=="number" then return index end
    end
    local name=UnitName and UnitName("player")
    if name and IWL.GuildRoster and IWL.GuildRoster.members then
        for _,m in ipairs(IWL.GuildRoster.members) do
            if m.name==name or m.name:match("^[^-]+") == name then return m.index end
        end
    end
    return nil
end
function P:Can(action)
    local rank=self:PlayerRankIndex()
    if action=="guild_admin" then return rank==0 end
    if action=="senior_admin" then return type(rank)=="number" and rank<=1 end
    if action=="loot_manage" then return rank==0 or (self:IsOfficerIndex(rank) and IWL:IsCouncil(IWL:Me())) end
    if action=="officer_dashboard" or action=="activity_manage" then return self:IsOfficerIndex(rank) end
    if action=="roster_view" or action=="own_pity" or action=="public_history" then return true end
    return false
end
