local _, root = ...
local ns = root.GuildInterface
local W = ns.Widgets
local Board = root.Bounties

function ns.UI.BuildBountyBoard(parent)
    local box = W.Box(parent)
    box:SetAllPoints()
    box:Hide()
    local title = W.Text(box, "GameFontNormal", "PvP bounty board")
    title:SetPoint("TOPLEFT", 12, -10)
    local hint = W.Text(box, "GameFontDisableSmall", "Bounties stay open for seven days. Posters review claims and handle rewards in game.")
    hint:SetPoint("LEFT", title, "RIGHT", 12, 0)
    local filterAll, selected, refresh, note
    local filter = W.Button(box, "Show history", function()
        filterAll = not filterAll
        selected = nil
        if note then note:SetText("") end
        refresh()
    end, 108, {small = true})
    filter:SetPoint("TOPLEFT", 12, -35)

    local detail = W.Box(box)
    detail:SetWidth(450)
    detail:SetPoint("TOPRIGHT", -10, -35)
    detail:SetPoint("BOTTOMRIGHT", -10, 10)
    local detailTitle = W.Text(detail, "GameFontNormal")
    detailTitle:SetPoint("TOPLEFT", 10, -8)
    local info = W.Text(detail, "GameFontHighlightSmall")
    info:SetPoint("TOPLEFT", 10, -31)
    info:SetPoint("RIGHT", -10, 0)
    info:SetJustifyH("LEFT")

    local status = W.Text(box, "GameFontDisableSmall")
    status:SetPoint("BOTTOMLEFT", 12, 12)
    status:SetPoint("RIGHT", detail, "LEFT", -8, 0)
    status:SetJustifyH("LEFT")
    local function result(ok, message, success)
        status:SetText(ok and success or message)
        refresh()
    end
    local function field(parentFrame, label, width, limit)
        local input = W.EditBox(parentFrame, width)
        input:SetMaxLetters(limit)
        W.Tooltip(input, label)
        return input
    end

    local form = CreateFrame("Frame", nil, box)
    form:SetPoint("TOPLEFT", 14, -63)
    form:SetSize(560, 25)
    local previous
    local inputs = {}
    for _, name in ipairs({"Target", "Zone", "Reward"}) do
        local label = W.Text(form, "GameFontNormalSmall", name)
        if previous then label:SetPoint("LEFT", previous, "RIGHT", 12, 0) else label:SetPoint("LEFT") end
        local input = field(form, name, 96, name == "Target" and 32 or 24)
        input:SetPoint("LEFT", label, "RIGHT", 5, 0)
        inputs[name] = input
        previous = input
    end
    local post = W.Button(form, "Post bounty", function()
        local id, err = Board:Post(inputs.Target:GetText(), inputs.Zone:GetText(), inputs.Reward:GetText())
        if id then
            selected, filterAll = id, false
            for _, input in pairs(inputs) do input:SetText("") end
        end
        result(id, err, "Bounty posted.")
    end, 90, {small = true})
    post:SetPoint("LEFT", previous, "RIGHT", 6, 0)

    local useTarget = W.Button(form, "Use target", function()
        local sighting = Board:Observe("target")
        if sighting then
            local enemy, reason = Board:ValidateTarget(sighting.name)
            if enemy then inputs.Target:SetText(enemy.name) end
            status:SetText(reason or "")
        else
            status:SetText("Select a player from the opposing faction.")
        end
    end, 84, {small = true})
    useTarget:SetPoint("TOPLEFT", 0, -27)
    local targetHint = W.Text(form, "GameFontDisableSmall", "Target or mouse over an opposing player once to post by name.")
    targetHint:SetPoint("LEFT", useTarget, "RIGHT", 8, 0)

    local empty = W.Text(box, "GameFontDisable")
    empty:SetPoint("TOPLEFT", 14, -131)
    local rows = W.ScrollList(box, 28, function(row)
        local button = CreateFrame("Button", nil, row)
        button:SetAllPoints()
        button:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
        button:SetScript("OnClick", function()
            selected = row.id
            note:SetText("")
            status:SetText("")
            refresh()
        end)
        row.label = W.Text(button, "GameFontHighlightSmall")
        row.label:SetPoint("LEFT", 6, 0)
        row.label:SetPoint("RIGHT", -6, 0)
        row.label:SetJustifyH("LEFT")
        row.label:SetWordWrap(false)
    end, function(row, record)
        row.id = record.id
        row.label:SetText(("%s  ·  %s  ·  %s"):format(record.target, record.reward, Board:Status(record)))
        row.label:SetTextColor(1, record.id == selected and .82 or 1, record.id == selected and .25 or 1)
    end)
    rows:SetPoint("TOPLEFT", 12, -124)
    rows:SetPoint("BOTTOMRIGHT", detail, "BOTTOMLEFT", -29, 22)

    local claimLabel = W.Text(detail, "GameFontNormalSmall", "Claim note")
    claimLabel:SetPoint("TOPLEFT", 10, -83)
    note = field(detail, "Describe the PvP kill", 245, 110)
    note:SetPoint("LEFT", claimLabel, "RIGHT", 8, 0)
    local claim = W.Button(detail, "Submit claim", function()
        local ok, err = Board:Claim(selected, note:GetText())
        if ok then note:SetText("") end
        result(ok, err, "Claim submitted for the poster to review.")
    end, 90, {small = true})
    claim:SetPoint("TOPLEFT", 10, -105)
    local cancel = W.Button(detail, "Cancel bounty", function()
        local id = selected
        ns.UI.Confirm("Cancel this bounty?", {run = function()
            local ok, err = Board:Resolve(id)
            if ok then filterAll = true end
            result(ok, err, "Bounty cancelled.")
        end}, "Cancel bounty", true)
    end, 112, {small = true})
    cancel:SetPoint("TOPLEFT", 10, -105)

    local claimHeading = W.Text(detail, "GameFontNormalSmall", "Submitted claims")
    claimHeading:SetPoint("TOPLEFT", 10, -141)
    local claims = W.ScrollList(detail, 48, function(row)
        row.text = W.Text(row, "GameFontHighlightSmall")
        row.text:SetPoint("TOPLEFT", 4, -3)
        row.text:SetPoint("RIGHT", -79, 0)
        row.text:SetJustifyH("LEFT")
        row.text:SetMaxLines(3)
        row.award = W.Button(row, "Award", function()
            local id, claimant = row.id, row.claimant
            ns.UI.Confirm("Award this bounty to " .. claimant .. "?", {run = function()
                local ok, err = Board:Resolve(id, claimant)
                if ok then filterAll = true end
                result(ok, err, "Award recorded. Deliver the reward in game.")
            end}, "Award bounty")
        end, 67, {small = true})
        row.award:SetPoint("RIGHT", -5, 0)
    end, function(row, entry)
        row.id, row.claimant = entry.id, entry.claimant
        row.text:SetText(entry.claimant .. "\n" .. entry.note)
        row.award:SetShown(Board:CanResolve(entry.record) == true)
    end)
    claims:Place(8, -159, -8, 8)
    refresh = function()
        local db, records = Board:Data(), {}
        local allowed = root:IsIronWolvesMember()
        filter:SetText(filterAll and "Show open" or "Show history")
        filter:SetEnabled(allowed)
        form:SetShown(allowed)
        for _, record in pairs(allowed and db.records or {}) do
            if (Board:Status(record) ~= "Open") == (filterAll == true) then records[#records + 1] = record end
        end
        table.sort(records, function(a, b)
            if a.created ~= b.created then return a.created > b.created end
            return a.id > b.id
        end)
        empty:SetText(allowed and (filterAll and "No bounty history." or "No open bounties.") or "Guild membership required.")
        empty:SetShown(#records == 0)
        local record
        for _, item in ipairs(records) do if item.id == selected then record = item; break end end
        record = record or records[1]
        selected = record and record.id
        rows:SetItems(records)
        detailTitle:SetText(record and record.target or "Bounty details")
        local state = record and Board:Status(record)
        info:SetText(record and ("Reward · %s\nZone · %s\n%s · Posted by %s%s"):format(
            record.reward, record.zone ~= "" and record.zone or "Any", state, record.owner,
            record.winner and ("\nAwarded to " .. record.winner)
                or (state == "Open" and ("\nCloses " .. date("%b %d %H:%M", Board:Deadline(record))) or "")) or "Select a bounty to view its details.")
        local canResolve = not not Board:CanResolve(record)
        local canClaim = state == "Open" and not canResolve
        claimLabel:SetShown(canClaim); note:SetShown(canClaim); claim:SetShown(canClaim)
        cancel:SetShown(canResolve)
        local claimRows = {}
        if canResolve then
            for name, entry in pairs(db.claims[selected] or {}) do
                claimRows[#claimRows + 1] = {id = selected, claimant = name, note = entry.note, at = entry.at, record = record}
            end
            table.sort(claimRows, function(a, b)
                if a.at ~= b.at then return a.at < b.at end
                return a.claimant < b.claimant
            end)
        end
        claimHeading:SetShown(canResolve)
        claimHeading:SetText(#claimRows > 0 and "Submitted claims" or "No claims submitted.")
        claims:SetItems(claimRows)
    end
    box.Refresh = refresh
    box:SetScript("OnShow", function() Board:Request(); refresh() end)
    return box
end
