local ADDON, IWL = ...
local C = IWL.Config
local Comms = {}
IWL.Comms = Comms

local lastRequest = {}
local inviteSeen = {}
local function shortName(n)
    return type(n)=="string" and n:match("^(%S+)") or nil
end
local function sameCharacter(a,b)
    if not a or not b then return false end
    return IWL:Norm(a)==IWL:Norm(b) or (shortName(a) and shortName(b) and IWL:Norm(shortName(a))==IWL:Norm(shortName(b)))
end

local function clean(s)
    return (tostring(s or ""):gsub("|", "/"))
end

function Comms:Init()
    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
        local ok, result = pcall(C_ChatInfo.RegisterAddonMessagePrefix, C.PREFIX)
        IWL:Print("Loot communications prefix "..tostring(C.PREFIX)..": "..(ok and tostring(result) or "registration error: "..tostring(result)))
    end
end

function Comms:Send(msg, channel, target)
    return IWL.Transport:Send(C.PREFIX,msg,channel,target,msg:match('^L[IQTR]\124')~=nil or msg:match('^[AP]\124')~=nil)
end

-- Interactive loot invitations. Guild addon traffic is used only to notify players;
-- the master records actual Blizzard /roll system messages, never client-supplied numbers.
function Comms:InviteRoll(S)
    if not S or S.master ~= IWL:Me() then return end
    local names = {}
    for _, n in ipairs(S.order or {}) do
        if S.participants[n] and S.participants[n].active then names[#names+1] = n end
    end
    if #names == 0 then return end
    local payload = table.concat({ "LI", clean(S.id), tostring(S.itemID),
        tostring(S.deadline or 0), tostring(S.round or 1),
        clean(S.category), table.concat(names, ",") }, "|")
    -- PARTY/RAID delivery reaches grouped players even if guild messaging is filtered.
    -- The recipient still validates the sender's officer status and group membership.
    local channel = IsInRaid and IsInRaid() and "RAID" or "PARTY"
    self:Send(payload, channel)
    -- Individual whispers avoid clients that do not deliver PARTY/RAID addon traffic.
    -- A duplicate invite is ignored by the receiver using session ID and round.
    local sent, failed = 0, 0
    for _, n in ipairs(names) do
        if n ~= IWL:Me() then
            local target = n
            -- Use the actual party/raid character name, not a roster display
            -- name that may include a WoW Forever surname.
            for _, unit in ipairs(IWL:GetGroupUnits()) do
                if UnitExists(unit) then
                    local actual = UnitName(unit)
                    if actual and sameCharacter(actual, n) then
                        target = actual; break
                    end
                end
            end
            if self:Send(payload, "WHISPER", target) then sent=sent+1 else failed=failed+1 end
        end
    end
    IWL:Print("Roll invitation sent: "..channel..", "..sent.." whispers, "..failed.." failed. Waiting for acknowledgments.")
    -- A selected master also gets the popup locally (addon messages don't echo).
    if IWL.RollInvite then IWL.RollInvite:Receive(S.master, S.id, S.itemID,
        S.deadline, S.round, S.category, names) end
end

-- Interest collection begins when the loot session is prepared. Only the master
-- originates requests, and the receiver verifies group membership and council authority.
function Comms:InviteInterest(S)
    if not S or S.master ~= IWL:Me() then return end
    local channel = IsInRaid and IsInRaid() and "RAID" or "PARTY"
    -- Include a plain item name: remote clients may not have item data cached.
    local itemName = type(S.itemLink)=="string" and S.itemLink:match("%[([^%]]+)%]")
    if not itemName and C_Item and type(C_Item.GetItemInfo)=="function" then
        local ok, name=pcall(C_Item.GetItemInfo,S.itemID)
        if ok then itemName=name end
    end
    if not itemName and type(GetItemInfo)=="function" then
        local ok, name=pcall(GetItemInfo,S.itemID)
        if ok then itemName=name end
    end
    local payload = table.concat({"LQ",clean(S.id),tostring(S.itemID),clean(itemName),tostring(S.interestDeadline or 0)},"|")
    self:Send(payload,channel)
    for _, unit in ipairs(IWL:GetGroupUnits()) do
        if UnitExists(unit) and UnitName(unit) and not sameCharacter(UnitName(unit),IWL:Me()) then
            self:Send(payload,"WHISPER",UnitName(unit))
        end
    end
    if IWL.LootInterest then IWL.LootInterest:Receive(IWL:Me(),S.id,S.itemID,S.itemLink,S.interestDeadline) end
end

function Comms:InterestState(S, action)
    if not S or S.master~=IWL:Me() then return end
    local msg=table.concat({"LT",clean(S.id),action,tostring(S.interestDeadline or 0)},"|")
    local channel=IsInRaid and IsInRaid() and "RAID" or "PARTY"
    self:Send(msg,channel)
    for _,unit in ipairs(IWL:GetGroupUnits()) do
        if UnitExists(unit) and UnitName(unit) and not sameCharacter(UnitName(unit),IWL:Me()) then
            self:Send(msg,"WHISPER",UnitName(unit))
        end
    end
    if IWL.LootInterest then IWL.LootInterest:UpdateState(S.id,action,S.interestDeadline) end
end

-- Outgoing ---------------------------------------------------------------------

function Comms:BroadcastPity(itemID, name, value, why)
    self:Send(table.concat({ "P", itemID, clean(name), value, clean(why) }, "|"), "GUILD")
end

function Comms:SendAward(rec, channel, target)
    local fields = {
        "A", clean(rec.id), rec.time, rec.itemID, clean(rec.winner), clean(rec.category),
        rec.roll or 0, rec.pity or 0, rec.total or 0, clean(rec.confirmedBy),
    }
    local legacy = table.concat(fields, "|")
    if rec.instance then fields[11] = clean(rec.instance) end
    local message = table.concat(fields, "|")
    self:Send(#message <= 255 and message or legacy, channel, target)
end

function Comms:BroadcastAward(rec, changes)
    for _, c in ipairs(changes) do self:BroadcastPity(rec.itemID, c.name, c.value, "roll") end
    if rec.category == "Secondary" then
        for _, participant in ipairs(rec.participants or {}) do
            if participant.rolled and not participant.guest then
                self:Send(("PR|%d|%s"):format(rec.itemID, clean(participant.name)), "GUILD")
            end
        end
    end
    self:SendAward(rec, "GUILD")
end

function Comms:BroadcastOfficers()
    local names = {}
    for n in pairs(IWL.db.officers) do names[#names + 1] = n end
    table.sort(names)
    self:Send("O|" .. table.concat(names, ","), "GUILD")
end

function Comms:RequestSync()
    if C_Timer and C_Timer.After then
        C_Timer.After(8, function() Comms:Send("R", "GUILD") end)
    end
end

-- Council appointments are synchronized by the Iron King, not inferred from officer rank.
function Comms:BroadcastCouncil(channel, target)
    if IWL:GuildRankIndex(IWL:Me()) ~= 0 then return end
    local names = {}
    for n, enabled in pairs(IWL.db.council or {}) do
        if enabled and IWL:GuildRankIndex(n) and IWL:GuildRankIndex(n) <= 3 then names[#names+1] = n end
    end
    table.sort(names)
    self:Send("LC|" .. table.concat(names, ","), channel or "GUILD", target)
end

-- Incoming ---------------------------------------------------------------------
-- Pity and award updates are only accepted from authorized officers. The officer list
-- is only accepted from guild leaders (names in Config.LEADERS).

function Comms:OnRequest(rawSender, sender)
    if not IWL:CanManageEligibility(IWL:Me()) or not IWL:IsGuildMemberName(sender) then return end
    local now = time()
    if lastRequest[sender] and now - lastRequest[sender] < 60 then return end
    lastRequest[sender] = now
    local delay = math.random() * 3
    C_Timer.After(delay, function()
        for itemID, t in pairs(IWL.db.pity) do
            if t[sender] then
                Comms:Send(table.concat({ "P", itemID, sender, t[sender], "sync" }, "|"), "WHISPER", rawSender)
            end
        end
        local guild = IWL.Permissions:IsOfficerIndex(IWL:GuildRankIndex(sender))
        local count = 0
        for index = #IWL.db.history, 1, -1 do
            local record = IWL.db.history[index]
            if record.id and IWL:ValidItem(record.itemID) and (guild or IWL:Norm(record.winner) == sender) then
                Comms:SendAward(record, "WHISPER", rawSender)
                count = count + 1
                if count >= 100 then break end
            end
        end
        if IWL:GuildRankIndex(IWL:Me()) == 0 then
            Comms:BroadcastCouncil("WHISPER", rawSender)
            local names = {}
            for n in pairs(IWL.db.officers) do names[#names + 1] = n end
            table.sort(names)
            Comms:Send("O|" .. table.concat(names, ","), "WHISPER", rawSender)
        end
    end)
end

function Comms:OnMessage(prefix, msg, channel, rawSender)
    if prefix ~= C.PREFIX or type(msg) ~= "string" then return end
    local sender = IWL:Norm(rawSender)
    if not sender or sameCharacter(sender, IWL:Me()) then return end
    local op, a, b, c, d, e, f, g, h, i, j = strsplit("|", msg)

    if op == "LQ" then
        if not IWL:IsIronWolvesMember() then return end
        local grouped=false
        for _, unit in ipairs(IWL:GetGroupUnits()) do
            if UnitExists(unit) and sameCharacter(UnitName(unit),rawSender) then grouped=true;break end
        end
        if not grouped then return end
        -- Only a verified Iron King or appointed council member may initiate loot.
        if not IWL:CanManageEligibility(sender) then return end
        if IWL.LootInterest then IWL.LootInterest:Receive(sender,a,tonumber(b),c,tonumber(d)) end
    elseif op == "LT" then
        if not IWL:IsIronWolvesMember() or not IWL:CanManageEligibility(sender) then return end
        local grouped=false
        for _,unit in ipairs(IWL:GetGroupUnits()) do
            if UnitExists(unit) and sameCharacter(UnitName(unit),rawSender) then grouped=true;break end
        end
        if not grouped then return end
        if IWL.LootInterest then IWL.LootInterest:UpdateState(a,b,tonumber(c)) end
    elseif op == "LR" then
        local S=IWL.Roll and IWL.Roll:Get()
        if not S or S.id~=a or S.master~=IWL:Me() or S.status~="Setup" or S.interestLocked or (S.interestDeadline and time()>=S.interestDeadline) then return end
        local choice=b
        if choice~="Need" and choice~="Off Spec" and choice~="Pass" and choice~="Disenchant" then return end
        local grouped=false
        for _, unit in ipairs(IWL:GetGroupUnits()) do
            if UnitExists(unit) and sameCharacter(UnitName(unit),rawSender) then grouped=true;break end
        end
        if not grouped then return end
        local matched=sender
        for _, name in ipairs(IWL:GetGroupNames()) do
            if sameCharacter(name,sender) then matched=name;break end
        end
        S.responses=S.responses or {}
        -- Duplicate PARTY/RAID + WHISPER messages must not repeat processing.
        if S.responses[matched] == choice then return end
        S.responses[matched]=choice
        if choice=="Pass" and S.participants[matched] then
            IWL.Roll:SetEligible(matched,false)
        end
        if IWL.UI then IWL.UI:Refresh() end
    elseif op == "LA" then
        -- Invitation acknowledgment: useful for troubleshooting transport, never a roll result.
        if IWL.Roll and IWL.Roll:Get() and IWL.Roll:Get().master == IWL:Me() then
            local S = IWL.Roll:Get()
            local participant = S.participants[sender]
            if not participant then
                for name, p in pairs(S.participants) do if sameCharacter(name, sender) then participant=p; break end end
            end
            if a == S.id and tonumber(b) == S.round and participant then
                participant.invited = true
                IWL:Print("Roll popup acknowledged by "..sender..".")
                if IWL.UI then IWL.UI:Refresh() end
            end
        end
    elseif op == "LI" then
        -- Trust only an actual grouped guild officer, verified from the unit's guild rank.
        -- WoW Forever roster display names may contain surnames, so do not rely on
        -- a cached exact-name guild roster lookup for the sender.
        if not IWL:IsIronWolvesMember() then return end
        local authorized = false
        local matched = false
        local officerIndex = nil
        for _, unit in ipairs(IWL:GetGroupUnits()) do
            if UnitExists(unit) and sameCharacter(UnitName(unit), rawSender) then
                matched = true
                local guild, _, rank = GetGuildInfo(unit)
                if guild == "Iron Wolves" and type(rank) == "number" then
                    officerIndex = rank
                else
                    -- Guild roster can contain the Forever surname; only accept a
                    -- unique match, and never grant rank from a name prefix alone.
                    local count = GetNumGuildMembers and GetNumGuildMembers() or 0
                    local found, ambiguous = nil, false
                    for i=1,count do
                        local rosterName, _, idx = GetGuildRosterInfo(i)
                        if rosterName and sameCharacter(rosterName, rawSender) then
                            if found ~= nil then ambiguous=true; break end
                            found=idx
                        end
                    end
                    if not ambiguous then officerIndex=found end
                end
                authorized = type(officerIndex)=="number" and (officerIndex==0 or (officerIndex<=3 and IWL:IsCouncil(sender)))
                break
            end
        end
        if not matched or not authorized then
            IWL:Print("Loot invitation rejected from "..tostring(rawSender)..": grouped="..tostring(matched)..", officer="..tostring(authorized)..", rank="..tostring(officerIndex)..", channel="..tostring(channel))
            return
        end
        local inviteKey = tostring(a)..":"..tostring(d)
        if not inviteSeen[inviteKey] then
            inviteSeen[inviteKey] = true
            IWL:Print("Loot invitation received from "..sender.." via "..tostring(channel)..".")
        end
        local names = {}
        for n in (f or ""):gmatch("[^,]+") do names[#names+1] = IWL:Norm(n) end
        if IWL.RollInvite then IWL.RollInvite:Receive(sender, a, tonumber(b),
            tonumber(c), tonumber(d), e, names) end
    elseif op == "R" then
        self:OnRequest(rawSender, sender)
    elseif op == "LC" then
        if IWL:GuildRankIndex(sender) ~= 0 then return end
        local council = {}
        for n in (a or ""):gmatch("[^,]+") do
            local k = IWL:Norm(n)
            if k and IWL:GuildRankIndex(k) and IWL:GuildRankIndex(k) <= 3 then council[k] = true end
        end
        IWL.db.council = council
        if IWL.UI and IWL.UI.CheckInstancePrompt then IWL.UI:CheckInstancePrompt() end
    elseif op == "O" then
        if not IWL:IsLeader(sender) then return end
        local officers = {}
        for n in (a or ""):gmatch("[^,]+") do
            local k = IWL:Norm(n)
            if k then officers[k] = true end
        end
        IWL.db.officers = officers
    elseif op == "P" then
        if not IWL:CanManageEligibility(sender) then return end
        local itemID, name, value = tonumber(a), IWL:Norm(b), tonumber(c)
        if not itemID or not name or not value then return end
        -- Members keep only their own balances; officers keep everyone's.
        if name == IWL:Me() or IWL:CanManageEligibility(IWL:Me()) then
            IWL:SetPity(itemID, name, value, "sync (" .. clean(d) .. ")", sender)
            if d == "roll" then IWL.UI:Refresh() end
        end
    elseif op == "PR" then
        if channel ~= "GUILD" or not IWL:CanManageEligibility(sender) then return end
        local name = IWL:Norm(b)
        if name == IWL:Me() then
            IWL:RecordLootRoll(tonumber(a), name)
            IWL.UI:Refresh()
        end
    elseif op == "A" then
        if channel ~= "GUILD" and channel ~= "WHISPER" then return end
        if not IWL:IsIronWolvesMember() or not IWL:CanManageEligibility(sender) then return end
        local itemID, winner = tonumber(c), IWL:Norm(d)
        if not a or a == "" or not IWL:ValidItem(itemID) or not winner then return end
        if not IWL:CanViewGuildLootHistory() and winner ~= IWL:Me() then return end
        IWL:RecordLootRoll(itemID, winner)
        for _, record in ipairs(IWL.db.history) do
            if record.id == a then
                if not record.instance and j and j ~= "" then record.instance = j end
                IWL.UI:Refresh()
                return
            end
        end
        table.insert(IWL.db.history, {
            id = a, time = tonumber(b) or time(), itemID = itemID, winner = d, category = e,
            roll = tonumber(f), pity = tonumber(g), total = tonumber(h), confirmedBy = i,
            instance = j ~= "" and j or nil, synced = true,
        })
        IWL.UI:Refresh()
    end
end
