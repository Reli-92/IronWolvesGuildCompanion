local ADDON, IWL = ...
local f=CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("PLAYER_LOGIN")
f:RegisterEvent("GUILD_ROSTER_UPDATE")
f:RegisterEvent("PLAYER_GUILD_UPDATE")
f:SetScript("OnEvent",function(_,event,arg)
    if event=="ADDON_LOADED" and arg==ADDON then
        IWL.Profiles:Init()
        if IWL.GuildRequests then IWL.GuildRequests:Init() end
        IWL.PvP:Init()
        if IWL.Games then IWL.Games:Init() end
    elseif event=="PLAYER_LOGIN" then
        if IWL:IsIronWolvesMember() then IWL.GuildRoster:Request() end
    elseif event=="GUILD_ROSTER_UPDATE" or event=="PLAYER_GUILD_UPDATE" then
        if IWL:IsIronWolvesMember() then IWL.GuildRoster:Refresh() elseif IWL.GuildUI then IWL.GuildUI:Hide() end
    end
end)
SLASH_IRONWOLVESGUILD1="/iwg"
SLASH_IRONWOLVESGUILD2="/ironwolves"
SlashCmdList["IRONWOLVESGUILD"]=function(msg)
    if not IWL:RequireIronWolves() then return end
    msg=msg or ""
    if msg:match("^%s*pvp%s+diagnostic%s*$") then IWL.PvP:Diagnostic();return end
    local title,attendee=msg:match("^%s*pvp%s+event%s+(.+)%s*;%s*(.-)%s*$")
    if title then IWL.PvP:AddEvent(title,attendee);return end
    if msg:match("^%s*pvp%s*$") then IWL.PvP:ShowUI();return end
    IWL.GuildUI:Toggle()
end

SLASH_IRONWOLVESPVP1="/iwpvp"
SlashCmdList["IRONWOLVESPVP"]=function() if IWL:RequireIronWolves() then IWL.PvP:ShowUI() end end
