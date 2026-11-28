local ADDON, IWL = ...
local C = IWL.Config
local Roll = {}
IWL.Roll = Roll

-- One official roll session at a time. Lifecycle:
--   Setup   : officer picks the eligible players (Loot Council decision)
--   Rolling : eligible players /roll 1-100; the addon records the first valid roll per player
--   Review  : provisional winner shown; officer verifies, then confirms (or reopens / voids)
--   (a tie goes straight back to Rolling for the tied players only)
-- Confirming applies pity, writes history, clears the session.

Roll.CATEGORIES = { "Primary", "Off-Spec", "Secondary" }

local PATTERN
local function GetPattern()
    if not PATTERN then
        local fmt = RANDOM_ROLL_RESULT or "%s rolls %d (%d-%d)"
        local p = fmt:gsub("%(", "%%("):gsub("%)", "%%)"):gsub("%-", "%%-"):gsub("%%s", "(.+)"):gsub("%%d", "(%%d+)")
        PATTERN = "^" .. p .. "$"
    end
    return PATTERN
end

function Roll:ParseCategory(text)
    text = (text or ""):lower()
    if text:find("secondary") or text:find("^sec") or text:find("collect") or text:find("xmog") then return "Secondary" end
    if text:find("off") or text:find("^os") then return "Off-Spec" end
    return "Primary"
end

function Roll:Get()
    return IWL.db and IWL.db.session or nil
end

function Roll:TimeLeft()
    local S = self:Get()
    if not S or S.status ~= "Rolling" then return 0 end
    return math.max(0, S.deadline - time())
end

-- Setup ----------------------------------------------------------------------

function Roll:Start(itemLink, category, knownQuality, automaticMinimumQuality)
    if IWL.Permissions and not IWL.Permissions:Can("loot_manage") then IWL:Print("Officer permission required for loot management."); return end
    if not IWL:RequireCouncil() then return end
    if self:Get() then
        IWL:Print("A roll is already in progress. Confirm or void it first.")
        return
    end
    local itemID = IWL:ItemIDFromLink(itemLink)
    if not itemID then
        IWL:Print("Usage: /iwl start [shift-click an item] [primary|offspec|secondary]")
        return
    end
    if not IWL:MasterLootActive() then
        IWL:Print("Master Looter was not confirmed by the game API. Run /iwl lootcheck and share the result.")
        return
    end
    local quality = type(knownQuality) == "number" and knownQuality or IWL:ItemQuality(itemLink)
    if quality == nil then
        IWL:Print("Item quality is not cached yet. Hover the item and try again.")
        return
    end
    if quality < (automaticMinimumQuality or IWL:MinimumQuality()) then
        IWL:Print("Item is below the configured minimum rarity. Use /iwl rarity rare|epic|all.")
        return
    end
    IWL.db.items[itemID] = itemLink
    IWL.db.session = {
        id = ("%d-%d"):format(time(), math.random(100000, 999999)),
        master = IWL:Me(),
        itemID = itemID,
        itemLink = itemLink,
        category = category or "Primary",
        status = "Setup",
        round = 1,
        participants = {},
        responses = {},
        interestDeadline = time() + 120,
        interestLocked = false,
        interestExtensions = 0,
        order = {},
        rounds = {},
        created = time(),
    }
    IWL:Print(("Roll created for %s (%s). Pick the eligible players, then Open Roll."):format(itemLink, IWL.db.session.category))
    IWL.UI:Refresh()
    IWL.UI:Show()
    if IWL.Comms and IWL.Comms.InviteInterest then IWL.Comms:InviteInterest(IWL.db.session) end
    return true
end

-- Interest collection is distinct from the later Blizzard /roll window.
function Roll:InterestLeft()
    local S=self:Get()
    if not S or S.status~="Setup" or S.interestLocked then return 0 end
    return math.max(0,(S.interestDeadline or 0)-time())
end
function Roll:LockInterest(reason)
    if not IWL:RequireCouncil() then return false end
    local S=self:Get()
    if not S or S.status~="Setup" or S.master~=IWL:Me() or S.interestLocked then return false end
    S.interestLocked=true
    for _,n in ipairs(IWL:GetGroupNames()) do
        if not S.responses[n] then S.responses[n]="Pass" end
    end
    if IWL.Comms then IWL.Comms:InterestState(S,"LOCK") end
    IWL:Print("Loot interest closed ("..(reason or "Council").."). Council may now finalize eligible rollers.")
    if IWL.UI then IWL.UI:Refresh() end
    return true
end
function Roll:ExtendInterest()
    if not IWL:RequireCouncil() then return false end
    local S=self:Get()
    if not S or S.status~="Setup" or S.master~=IWL:Me() or S.interestLocked then return false end
    S.interestDeadline=(S.interestDeadline or time())+60
    S.interestExtensions=(S.interestExtensions or 0)+1
    if IWL.Comms then IWL.Comms:InterestState(S,"TIME") end
    if IWL.UI then IWL.UI:Refresh() end
    return true
end
function Roll:CheckInterestDeadline()
    local S=self:Get()
    if S and S.master==IWL:Me() and S.status=="Setup" and not S.interestLocked and
       type(S.interestDeadline)=="number" and time()>=S.interestDeadline then
        self:LockInterest("120-second deadline")
    end
end

function Roll:SetEligible(name, on)
    if IWL.Permissions and not IWL.Permissions:Can("loot_manage") then IWL:Print("Officer permission required for loot management."); return end
    if not IWL:RequireCouncil() then return false end
    local S = self:Get()
    if not S or S.status ~= "Setup" then return false end
    name = IWL:Norm(name)
    if not name then return false end
    if on then
        local choice = S.responses and S.responses[name]
        -- Need, Off Spec, and Disenchant are council-selectable interest types.
        -- Pass is not a request to roll. The council reviews priority manually.
        if choice == "Pass" then
            IWL:Print(name.." passed on this item."); return false
        end
        if not choice then IWL:Print(name.." has not submitted an interest response yet."); return false end
        if S.participants[name] then return true end
        local guest = IWL.db.guests[name]
        if guest == nil then guest = (IWL:IsGuildMemberName(name) ~= true) end
        S.participants[name] = {
            name = name,
            guest = guest and true or false,
            pityAuth = IWL.db.guestPity[name] and true or false,
            active = true,
        }
        S.order[#S.order + 1] = name
    else
        S.participants[name] = nil
        for i, n in ipairs(S.order) do
            if n == name then table.remove(S.order, i) break end
        end
    end
    IWL.UI:Refresh()
    return true
end

function Roll:SelectAll()
    if IWL.Permissions and not IWL.Permissions:Can("loot_manage") then IWL:Print("Officer permission required for loot management."); return end
    if not IWL:RequireCouncil() then return end
    for _, name in ipairs(IWL:GetGroupNames()) do self:SetEligible(name, true) end
end

function Roll:ClearEligible()
    if IWL.Permissions and not IWL.Permissions:Can("loot_manage") then IWL:Print("Officer permission required for loot management."); return end
    if not IWL:RequireCouncil() then return end
    local S = self:Get()
    if not S or S.status ~= "Setup" then return end
    S.participants, S.order = {}, {}
    IWL.UI:Refresh()
end

-- Rolling --------------------------------------------------------------------

function Roll:ActiveNames()
    local S = self:Get()
    local names = {}
    for _, name in ipairs(S.order) do
        if S.participants[name].active then names[#names + 1] = name end
    end
    return names
end

function Roll:Open()
    if IWL.Permissions and not IWL.Permissions:Can("loot_manage") then IWL:Print("Officer permission required for loot management."); return end
    if not IWL:RequireCouncil() then return end
    local S = self:Get()
    if not S or S.status ~= "Setup" then return end
    if #S.order == 0 then IWL:Print("Select at least one eligible player first."); return end
    if not S.interestLocked then self:LockInterest("roll opened") end
    S.status = "Rolling"
    S.deadline = time() + C.ROLL_WINDOW
    local list = table.concat(S.order, ", ")
    if #list > 180 then list = list:sub(1, 177) .. "..." end
    IWL:Announce(("[Iron Wolves Loot] ROLL for %s (%s). Eligible: %s."):format(S.itemLink, S.category, list))
    IWL:Announce(("Type /roll (1-100) within %d minutes. Your item pity is added automatically."):format(C.ROLL_WINDOW / 60))
    if IWL.Comms and IWL.Comms.InviteRoll then IWL.Comms:InviteRoll(S) end
    IWL.UI:Refresh()
end

function Roll:EffectivePity(S, p)
    if S.category == "Secondary" then return 0 end
    if p.guest and not p.pityAuth then return 0 end
    if S.round > 1 and not C.TIE_REROLL_USES_PITY then return 0 end
    return IWL:GetPity(S.itemID, p.name)
end

function Roll:RecordRoll(name, roll, source, force)
    local S = self:Get()
    if not S or S.status ~= "Rolling" then return false end
    if type(roll) ~= "number" or roll ~= math.floor(roll) or roll < 1 or roll > 100 then return false end
    local p = S.participants[name]
    if not p or not p.active then return false end
    if p.roll then return false end                       -- one roll per round
    if not force and time() > S.deadline then return false end -- missed the window
    p.roll = roll
    p.rolledAt = time()
    p.source = source
    p.pity = self:EffectivePity(S, p)
    p.total = roll + p.pity
    if S.round == 1 then p.rolled1 = true end
    IWL:Print(("%s rolled %d (+%d pity = %d)."):format(name, roll, p.pity, p.total))
    local waiting = false
    for _, n in ipairs(S.order) do
        local q = S.participants[n]
        if q.active and not q.roll then waiting = true break end
    end
    if not waiting then self:Close("all rolls received") end
    IWL.UI:Refresh()
    return true
end

-- Only the officer who opened the roll records rolls (so they are never counted twice).
function Roll:OnSystemMessage(text)
    local S = self:Get()
    if not S or S.status ~= "Rolling" or S.master ~= IWL:Me() then return end
    if type(text) ~= "string" then return end
    local who, roll, lo, hi = text:match(GetPattern())
    if not who then return end
    if tonumber(lo) ~= 1 or tonumber(hi) ~= 100 then return end
    local name = IWL:Norm(who)
    -- WoW Forever may print a surname while UnitName and the party roster use
    -- the first name. Match only if the first name is unique among eligible players.
    if not S.participants[name] then
        local first = IWL:Norm((who or ""):match("^(%S+)"))
        local match, count = nil, 0
        for _, n in ipairs(S.order) do
            if S.participants[n] and S.participants[n].active and
                IWL:Norm(n:match("^(%S+)")) == first then
                match, count = n, count + 1
            end
        end
        if count == 1 then name = match end
    end
    self:RecordRoll(name, tonumber(roll), "roll", false)
end

-- Officer fallback for outages / technical problems; always audited.
function Roll:ManualRoll(name, roll, reason)
    if IWL.Permissions and not IWL.Permissions:Can("loot_manage") then IWL:Print("Officer permission required for loot management."); return end
    if not IWL:RequireCouncil() then return end
    local S = self:Get()
    if not S or S.status ~= "Rolling" then IWL:Print("There is no open roll. Use Reopen first."); return end
    if S.master ~= IWL:Me() then IWL:Print("Only the session operator may enter manual rolls."); return end
    name, roll = IWL:Norm(name), tonumber(roll)
    if not name or not roll or roll ~= math.floor(roll) or roll < 1 or roll > 100 or not reason or not reason:match("%S") then
        IWL:Print("Usage: /iwl setroll <name> <1-100> <required reason>"); return
    end
    if self:RecordRoll(name, roll, "manual", true) then
        IWL:Audit("MANUAL_ROLL", { session = S.id, item = S.itemID, char = name, roll = roll, reason = reason })
    else
        IWL:Print(name .. " is not eligible or has already rolled.")
    end
end

local function Snapshot(S)
    local snap = {}
    for _, name in ipairs(S.order) do
        local p = S.participants[name]
        if p.active and p.roll then
            snap[#snap + 1] = { name = name, roll = p.roll, pity = p.pity, total = p.total, round = S.round }
        end
    end
    return snap
end

function Roll:Close(reason)
    if IWL.Permissions and not IWL.Permissions:Can("loot_manage") then IWL:Print("Officer permission required for loot management."); return end
    if not IWL:RequireCouncil() then return end
    local S = self:Get()
    if not S or S.status ~= "Rolling" or S.master ~= IWL:Me() then return end
    local best, tied = -1, {}
    for _, name in ipairs(S.order) do
        local p = S.participants[name]
        if p.active and p.roll then
            if p.total > best then best, tied = p.total, { name }
            elseif p.total == best then tied[#tied + 1] = name end
        end
    end
    S.rounds[#S.rounds + 1] = Snapshot(S)
    if #tied == 0 then
        S.status, S.provisional = "Review", nil
        IWL:Announce("[Iron Wolves Loot] No valid rolls were received for " .. S.itemLink .. ".")
    elseif #tied == 1 then
        local p = S.participants[tied[1]]
        S.status, S.provisional = "Review", tied[1]
        IWL:Announce(("[Iron Wolves Loot] Provisional winner for %s: %s (roll %d + pity %d = %d). Awaiting officer confirmation."):format(
            S.itemLink, tied[1], p.roll, p.pity, p.total))
    else
        self:StartTieRound(tied, best)
    end
    IWL.UI:Refresh()
end

function Roll:StartTieRound(tied, best)
    local S = self:Get()
    local isTied = {}
    for _, n in ipairs(tied) do isTied[n] = true end
    for _, name in ipairs(S.order) do
        local p = S.participants[name]
        p.active = isTied[name] or false
        if p.active then p.roll, p.pity, p.total = nil, nil, nil end
    end
    S.round = S.round + 1
    if not S.interestLocked then self:LockInterest("roll opened") end
    S.status = "Rolling"
    S.provisional = nil
    S.deadline = time() + C.ROLL_WINDOW
    IWL:Announce(("[Iron Wolves Loot] TIE at %d for %s between %s. Only tied players reroll."):format(best, S.itemLink, table.concat(tied, ", ")))
    if IWL.Comms and IWL.Comms.InviteRoll then IWL.Comms:InviteRoll(S) end
end

function Roll:Tick()
    local S = self:Get()
    if S and S.status == "Rolling" and S.master == IWL:Me() and time() >= S.deadline then
        self:Close("time expired")
    end
    IWL.UI:Refresh()
end

function Roll:Resume()
    if IWL.Permissions and not IWL.Permissions:Can("loot_manage") then IWL:Print("Officer permission required for loot management."); return end
    if self.ticker then return end
    if C_Timer and C_Timer.NewTicker then
        self.ticker = C_Timer.NewTicker(1, function() Roll:Tick() end)
    end
end

-- Officer controls -------------------------------------------------------------

-- Extension while rolling, or reopening after the window closed (before confirmation).
function Roll:Extend(seconds)
    seconds = seconds or C.EXTEND_STEP or 300
    if IWL.Permissions and not IWL.Permissions:Can("loot_manage") then IWL:Print("Officer permission required for loot management."); return end
    if not IWL:RequireCouncil() then return end
    if type(seconds) ~= "number" or seconds ~= math.floor(seconds) or seconds < 1 or seconds > 3600 then IWL:Print("Extension must be 1-3600 seconds."); return end
    local S = self:Get()
    if not S or S.master ~= IWL:Me() then IWL:Print("Only the session operator may extend rolls."); return end
    if S.status == "Rolling" then
        S.deadline = S.deadline + seconds
    elseif S.status == "Review" then
        S.status, S.provisional = "Rolling", nil
        S.deadline = time() + seconds
    else
        return
    end
    IWL:Audit("EXTEND", { session = S.id, item = S.itemID, seconds = seconds })
    IWL:Announce(("[Iron Wolves Loot] Roll for %s extended; %d more minute(s)."):format(S.itemLink, math.floor(seconds / 60)))
    IWL.UI:Refresh()
end

function Roll:CloseNow()
    if IWL.Permissions and not IWL.Permissions:Can("loot_manage") then IWL:Print("Officer permission required for loot management."); return end
    if not IWL:RequireCouncil() then return end
    local S = self:Get()
    if not S or S.master ~= IWL:Me() then IWL:Print("Only the session operator may close rolls."); return end
    self:Close("closed by officer")
end

function Roll:Confirm()
    if IWL.Permissions and not IWL.Permissions:Can("loot_manage") then IWL:Print("Officer permission required for loot management."); return end
    if not IWL:RequireCouncil() then return end
    if not self:Get() or self:Get().master ~= IWL:Me() then IWL:Print("Only the session operator may confirm awards."); return end
    local S = self:Get()
    if not S or S.status ~= "Review" or not S.provisional then
        IWL:Print("There is no provisional winner to confirm.")
        return
    end
    for _, h in ipairs(IWL.db.history) do
        if h.id == S.id then IWL:Print("This roll was already confirmed."); return end
    end
    local winner = S.provisional
    local wp = S.participants[winner]
    local changes = {}

    -- Pity: only for Primary / Off-Spec, only players who were eligible, actually rolled, and are
    -- guild members (or leadership-authorized guests). Winner resets, everyone else who rolled +5.
    if S.category ~= "Secondary" then
        for _, name in ipairs(S.order) do
            local p = S.participants[name]
            if p.rolled1 and (not p.guest or p.pityAuth) then
                local old = IWL:GetPity(S.itemID, name)
                local new = (name == winner) and 0 or math.min(C.PITY_CAP, old + C.PITY_STEP)
                IWL:SetPity(S.itemID, name, new, ("roll %s: %s"):format(S.id, name == winner and "won" or "lost"))
                changes[#changes + 1] = { name = name, value = new }
            end
        end
    end

    local participants = {}
    for _, name in ipairs(S.order) do
        local p = S.participants[name]
        if p.rolled1 and not p.guest then IWL:RecordLootRoll(S.itemID, name) end
        participants[#participants + 1] = { name = name, guest = p.guest, rolled = p.rolled1 or false }
    end
    local instanceName, instanceType, difficultyID, difficultyName, _, _, _, instanceID
    if GetInstanceInfo then
        instanceName, instanceType, difficultyID, difficultyName, _, _, _, instanceID = GetInstanceInfo()
    end
    local rec = {
        instance = (instanceType == "raid" or instanceType == "party") and instanceName or "Outside Instance",
        instanceType = instanceType or "none", instanceID = instanceID or 0,
        difficulty = difficultyName or tostring(difficultyID or ""),
        id = S.id, time = time(), itemID = S.itemID, itemLink = S.itemLink, category = S.category,
        winner = winner, roll = wp.roll, pity = wp.pity, total = wp.total,
        confirmedBy = IWL:Me(), rounds = S.rounds, participants = participants,
    }
    table.insert(IWL.db.history, rec)
    IWL:Audit("AWARD_CONFIRMED", {session = S.id, item = S.itemID, char = winner, category = S.category})
    IWL.db.session = nil
    if IWL.LootBridge then IWL.LootBridge:PrepareNext() end
    IWL.Comms:BroadcastAward(rec, changes)
    IWL:Announce(("[Iron Wolves Loot] %s awarded to %s (roll %d + pity %d = %d). Confirmed by %s."):format(
        rec.itemLink, winner, rec.roll, rec.pity, rec.total, rec.confirmedBy))
    IWL.UI:Refresh()
end

function Roll:Void(reason)
    if IWL.Permissions and not IWL.Permissions:Can("loot_manage") then IWL:Print("Officer permission required for loot management."); return end
    if not IWL:RequireCouncil() then return end
    local S = self:Get()
    if not S or S.master ~= IWL:Me() then IWL:Print("Only the session operator may void rolls."); return end
    IWL:Audit("VOID_ROLL", { session = S.id, item = S.itemID, status = S.status, reason = reason or "" })
    IWL.db.session = nil
    if IWL.LootBridge then IWL.LootBridge:PrepareNext() end
    IWL:Announce("[Iron Wolves Loot] Roll for " .. S.itemLink .. " was cancelled by an officer. No pity changed.")
    IWL.UI:Refresh()
end
