local ADDON, IWL = ...
local C = IWL.Config

local HELP = {
    "|cff4fb3ffIron Wolves Loot commands|r",
    "/iwl               open the loot dashboard (all members)",
    "/iwl pity [name]   show item pity balances",
    "/iwl roll          roll 1-100 (same as /roll)",
    "/iwl lootcheck     show both loot-method APIs",
    "/iwl drops         list observed loot window items",
    "/iwl drop <number> prepare officer roll for observed item",
    "/iwl lootdiag      open live loot diagnostic window",
    "/iwl dashboard     open in-game loot dashboard",
    "/iwl history [n]   recent personal awards",
    "/iwl historyui     open personal award history",
    "/iwl export        copy personal awards as CSV",
    "|cffffff00Officers:|r",
    "/iwl start [item] [primary|offspec|secondary]",
    "/iwl rarity all|uncommon|rare|epic|legendary  (officers)",
    "/iwl elig add|remove <names...>  |  /iwl elig all  |  /iwl elig clear",
    "/iwl open  |  extend [minutes]  |  close  |  reopen  |  confirm  |  void [reason]",
    "/iwl setroll <name> <1-100> [reason]   manual fallback",
    "/iwl pity set <name> <itemID> <value> <reason>",
    "/iwl forfeit <name> [reason]",
    "/iwl guest add|remove <name>   mark a non-guild guest (no pity)",
    "/iwl history guild [n] | historyui guild | export guild",
    "/iwl audit [n]",
    "|cffffff00Leadership:|r",
    "/iwl officers set <names...>  |  /iwl officers list",
    "/iwl guest pity <name> on|off   authorize guest pity before the raid",
    "/iwl transfer <from> <to> <itemID> <reason>",
}

local function Words(s)
    local t = {}
    for w in (s or ""):gmatch("%S+") do t[#t + 1] = w end
    return t
end

local function Rest(words, from)
    return table.concat(words, " ", from)
end

local function Handler(msg)
    if not IWL:RequireIronWolves() then return end
    msg = msg or ""
    local link = msg:match("(|c[^|]*|Hitem:.-|h%[.-%]|h|r)")
    local words = Words(link and msg:gsub("|c[^|]*|Hitem:.-|h%[.-%]|h|r", "") or msg)
    local cmd = (words[1] or ""):lower()
    local R = IWL.Roll

    if cmd == "" then
        IWL.UI:Toggle()

    elseif cmd == "dashboard" or cmd == "ui" then
        IWL.UI:Toggle()

    elseif cmd == "help" or cmd == "?" then
        for _, line in ipairs(HELP) do print(line) end

    elseif cmd == "lootdiag" then
        if IWL.LootDiagnostics then IWL.LootDiagnostics:Show() end

    elseif cmd == "lootcheck" then
        local method, partyMaster, raidMaster, err = IWL:LootMethodDiagnostics()
        IWL:Print(("Loot API: method=%s, partyMaster=%s, raidMaster=%s, error=%s; recognizedMaster=%s"):format(
            tostring(method), tostring(partyMaster), tostring(raidMaster), tostring(err), tostring(IWL:MasterLootActive())))
        local modern, modernMaster, modernErr = IWL:ForeverLootMethodDiagnostics()
        IWL:Print(("Forever API: method=%s, master=%s, error=%s"):format(tostring(modern), tostring(modernMaster), tostring(modernErr)))
        if Enum and type(Enum.LootMethod) == "table" then
            for key, value in pairs(Enum.LootMethod) do IWL:Print("Enum.LootMethod " .. tostring(key) .. "=" .. tostring(value)) end
        end
        if type(GetNumPartyMembers) == "function" then
            IWL:Print("Party members (API): " .. tostring(GetNumPartyMembers()))
        end
        if type(GetNumRaidMembers) == "function" then
            IWL:Print("Raid members (API): " .. tostring(GetNumRaidMembers()))
        end

    elseif cmd == "drops" then
        if IWL.LootBridge then IWL.LootBridge:Scan("manual"); IWL.LootBridge:List() end

    elseif cmd == "drop" then
        if IWL.LootBridge then IWL.LootBridge:Start(words[2]) end

    elseif cmd == "roll" then
        if RandomRoll then RandomRoll(1, 100) else IWL:Print("Use /roll.") end

    elseif cmd == "pity" then
        local sub = (words[2] or ""):lower()
        if sub == "set" then
            IWL:AdminSetPity(tonumber(words[4]), words[3], words[5], Rest(words, 6))
        else
            local who = words[2]
            if who and not IWL:IsOfficer(IWL:Me()) and IWL:Norm(who) ~= IWL:Me() then
                IWL:Print("Members can only view their own pity.")
                return
            end
            IWL.UI:ShowPity(who)
        end

    elseif cmd == "historyui" then
        IWL.UI:ShowHistory(words[2] == "guild")

    elseif cmd == "export" then
        IWL.UI:ShowExport(words[2] == "guild")

    elseif cmd == "history" then
        local guild = words[2] == "guild"
        local limit = math.max(1, tonumber(words[guild and 3 or 2]) or 10)
        local shown = 0
        for index = #IWL.db.history, 1, -1 do
            local r = IWL.db.history[index]
            if IWL:CanViewLootAward(r, guild) then
                IWL:Print(("%s  %s -> %s  (%s%s)"):format(date("%m/%d %H:%M", r.time or time()),
                    r.itemLink or IWL:ItemDisplay(r.itemID), r.winner or "?", r.category or "?",
                    r.total and (", total " .. r.total) or ""))
                shown = shown + 1
                if shown >= limit then break end
            end
        end
        if shown == 0 then IWL:Print("No confirmed awards in this history.") end

    elseif cmd == "audit" then
        if not IWL:RequireOfficer() then return end
        local n = tonumber(words[2]) or 15
        local a = IWL.db.audit
        if #a == 0 then IWL:Print("Audit log is empty.") end
        for i = math.max(1, #a - n + 1), #a do
            local e = a[i]
            IWL:Print(("%s %s %s item=%s char=%s %s->%s %s"):format(date("%m/%d %H:%M", e.time), e.by or "?", e.action,
                tostring(e.item or "-"), tostring(e.char or "-"), tostring(e.old or "-"), tostring(e.new or "-"), tostring(e.reason or "")))
        end

    elseif cmd == "rarity" then
        local labels = { all=0, common=1, uncommon=2, rare=3, epic=4, legendary=5 }
        local q = labels[(words[2] or ""):lower()]
        if q == nil then
            IWL:Print("Minimum item rarity: " .. tostring(IWL:MinimumQuality()) .. " (0=all, 2=uncommon, 3=rare, 4=epic, 5=legendary). /iwl rarity rare|epic|all")
        elseif IWL:RequireOfficer() then
            IWL.db.minQuality = q
            IWL:Audit("minimum_rarity", { quality=q })
            IWL:Print("Minimum item rarity set to " .. (words[2] or ""))
        end

    elseif cmd == "start" then
        if not link then IWL:Print("Usage: /iwl start [shift-click an item] [primary|offspec|secondary]"); return end
        R:Start(link, R:ParseCategory(Rest(words, 2)))

    elseif cmd == "elig" then
        if not IWL:RequireOfficer() then return end
        local sub = (words[2] or ""):lower()
        if sub == "all" then R:SelectAll()
        elseif sub == "clear" then R:ClearEligible()
        elseif sub == "add" or sub == "remove" then
            for i = 3, #words do R:SetEligible(words[i], sub == "add") end
        else IWL:Print("Usage: /iwl elig add|remove <names...> | all | clear") end

    elseif cmd == "open" then R:Open()
    elseif cmd == "extend" then R:Extend((tonumber(words[2]) or 5) * 60)
    elseif cmd == "close" then R:CloseNow()
    elseif cmd == "reopen" then R:Extend()
    elseif cmd == "confirm" then R:Confirm()
    elseif cmd == "void" then R:Void(Rest(words, 2))
    elseif cmd == "setroll" then R:ManualRoll(words[2], words[3], Rest(words, 4))

    elseif cmd == "forfeit" then IWL:ForfeitPity(words[2], Rest(words, 3))

    elseif cmd == "transfer" then IWL:TransferPity(words[2], words[3], tonumber(words[4]), Rest(words, 5))

    elseif cmd == "guest" then
        if not IWL:RequireOfficer() then return end
        local sub, name = (words[2] or ""):lower(), IWL:Norm(words[3])
        if sub == "pity" then
            if not IWL:RequireLeader() then return end
            if not name then IWL:Print("Specify a guest character."); return end
            if IWL.Roll:Get() then IWL:Print("Guest pity authorization must be configured before a roll session begins."); return end
            if words[4] ~= "on" and words[4] ~= "off" then IWL:Print("Use on or off."); return end
            local on = (words[4] or ""):lower() == "on"
            IWL.db.guestPity[name or ""] = on or nil
            IWL:Audit("GUEST_PITY", { char = name, enabled = on })
            IWL:Print(("Guest pity for %s: %s. (Must be set before the raid starts.)"):format(tostring(name), on and "ON" or "off"))
        elseif (sub == "add" or sub == "remove") and name then
            IWL.db.guests[name] = (sub == "add") or nil
            IWL:Audit("GUEST", { char = name, enabled = (sub == "add") })
            IWL:Print(("%s marked as %s."):format(name, sub == "add" and "a guest" or "a guild member"))
        else IWL:Print("Usage: /iwl guest add|remove <name>  |  /iwl guest pity <name> on|off") end

    elseif cmd == "officers" or cmd == "officer" then
        local sub = (words[2] or ""):lower()
        if sub == "list" then
            local names = {}
            for n in pairs(IWL.db.officers) do names[#names + 1] = n end
            table.sort(names)
            IWL:Print("Leaders: " .. table.concat(C.LEADERS, ", "))
            IWL:Print("Officers: " .. (#names > 0 and table.concat(names, ", ") or "(none)"))
        elseif sub == "set" then
            if not IWL:RequireLeader() then return end
            local officers = {}
            for i = 3, #words do local k = IWL:Norm(words[i]); if k then officers[k] = true end end
            IWL.db.officers = officers
            IWL:Audit("OFFICERS_SET", { reason = Rest(words, 3) })
            IWL.Comms:BroadcastOfficers()
            IWL:Print("Officer list updated and broadcast.")
        else IWL:Print("Usage: /iwl officers list | set <names...>") end

    else
        IWL:Print("Unknown command. Type /iwl help")
    end
end

SLASH_IRONWOLVESLOOT1 = "/iwl"
SLASH_IRONWOLVESLOOT2 = "/ironloot"
SlashCmdList["IRONWOLVESLOOT"] = Handler
