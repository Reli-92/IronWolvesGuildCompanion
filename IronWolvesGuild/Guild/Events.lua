local ADDON, IWL = ...
local f=CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("PLAYER_LOGIN")
f:RegisterEvent("GUILD_ROSTER_UPDATE")
f:RegisterEvent("PLAYER_GUILD_UPDATE")
f:SetScript("OnEvent",function(_,event,arg)
    if event=="ADDON_LOADED" and arg==ADDON then
        IWL.Profiles:Init()
        if IWL.Games then IWL.Games:Init() end
    elseif event=="PLAYER_LOGIN" then
        if IWL:IsIronWolvesMember() then IWL.GuildRoster:Request() end
    elseif event=="GUILD_ROSTER_UPDATE" or event=="PLAYER_GUILD_UPDATE" then
        if IWL:IsIronWolvesMember() then IWL.GuildRoster:Refresh() elseif IWL.GuildUI then IWL.GuildUI:Hide() end
    end
end)
SLASH_IRONWOLVESGUILD1="/iwg"
SLASH_IRONWOLVESGUILD2="/ironwolves"
SlashCmdList["IRONWOLVESGUILD"]=function()
    if not IWL:RequireIronWolves() then return end
    IWL.GuildUI:Toggle()
end
