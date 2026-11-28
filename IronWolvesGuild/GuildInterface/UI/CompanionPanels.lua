local _, IWL = ...
local ns = IWL.GuildInterface
local W = ns.Widgets
local Panels = {}
ns.CompanionPanels = Panels

local function title(box, text)
    local heading = W.Text(box, "GameFontNormal", text)
    heading:SetPoint("TOPLEFT", 10, -8)
    return heading
end

local function columns(parent, template, specs, header)
    local cells = {}
    for i, spec in ipairs(specs) do
        local cell = W.Text(parent, template, header and spec[1] or nil)
        cell:SetWordWrap(false)
        cell:SetJustifyH("LEFT")
        if i == 1 then
            cell:SetPoint("LEFT", 6, 0)
        else
            cell:SetPoint("LEFT", parent, "RIGHT", -spec[2], 0)
            if cells[i - 1] then cells[i - 1]:SetPoint("RIGHT", cell, "LEFT", -8, 0) end
        end
        cells[i] = cell
    end
    cells[#cells]:SetPoint("RIGHT", -6, 0)
    return cells
end

local function tablePanel(box, specs, top, empty, tooltip)
    local header = CreateFrame("Frame", nil, box)
    header:SetHeight(20)
    header:SetPoint("TOPLEFT", 8, -top)
    columns(header, "GameFontNormalSmall", specs, true)
    local emptyText = W.Text(box, "GameFontDisable", empty)
    emptyText:SetPoint("TOPLEFT", header, "BOTTOMLEFT", 6, -12)
    local list = W.ScrollList(box, 24, function(row)
        row.cells = columns(row, "GameFontHighlightSmall", specs)
        if tooltip then
            row:EnableMouse(true)
            row:SetScript("OnEnter", function(self)
                if self.attendance then
                    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                    GameTooltip:AddLine(self.attendance.label)
                    local absent = self.attendance.absent or {}
                    GameTooltip:AddDoubleLine("Present", self.attendance.absent and "Absent" or "—")
                    for i = 1, math.max(#self.attendance.names, #absent) do
                        GameTooltip:AddDoubleLine(self.attendance.names[i] or " ", absent[i] or " ")
                    end
                    GameTooltip:Show()
                    return
                end
                if not IWL:ValidItem(self.itemID) then return end
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetHyperlink("item:" .. self.itemID)
                GameTooltip:Show()
            end)
            row:SetScript("OnLeave", function() GameTooltip:Hide() end)
        end
    end, function(row, entry)
        row.itemID, row.attendance = entry.itemID, entry.attendance
        for i, cell in ipairs(row.cells) do cell:SetText(entry[i] or "") end
    end)
    list:Place(8, -top - 21, -8, 8)
    header:SetPoint("RIGHT", list, "RIGHT")
    local function refresh(entries, message)
        emptyText:SetText(message or empty)
        emptyText:SetShown(#entries == 0)
        list:SetItems(entries)
    end
    return refresh, list
end

function Panels.Pity(box)
    local heading = title(box, "Item pity")
    local hint = W.Text(box, "GameFontDisableSmall",
        ("Each eligible loss adds +%d per item, up to +%d. Winning resets the bonus."):format(
            IWL.Config.PITY_STEP, IWL.Config.PITY_CAP))
    hint:SetPoint("LEFT", heading, "RIGHT", 12, 0)
    local show = tablePanel(box, {{"Item"}, {"Current pity", 120}}, 36, "No recorded rolls or pity balances.", true)
    return {
        Refresh = function()
            local name = (IWL:CanViewGuildLootHistory() and box.character) or IWL:Me()
            heading:SetText(name .. " · Item pity")
            local totals = {}
            for _, entry in ipairs(IWL:PityList(name)) do totals[entry.itemID] = entry.value end
            for itemID in pairs((IWL.db.rolledItems or {})[name] or {}) do
                totals[itemID] = totals[itemID] or 0
            end
            for _, award in ipairs(IWL.db.history) do
                if IWL:ValidItem(award.itemID) then
                    if IWL:Norm(award.winner) == name then totals[award.itemID] = totals[award.itemID] or 0 end
                    for _, participant in ipairs(award.participants or {}) do
                        if participant.rolled and IWL:Norm(participant.name) == name then
                            totals[award.itemID] = totals[award.itemID] or 0
                            break
                        end
                    end
                end
            end
            local rows = {}
            for itemID, value in pairs(totals) do
                rows[#rows + 1] = { IWL:ItemDisplay(itemID), ("+%d"):format(value), itemID = itemID, value = value }
            end
            table.sort(rows, function(a, b)
                if a.value ~= b.value then return a.value > b.value end
                return a.itemID < b.itemID
            end)
            show(rows)
        end,
    }
end

function Panels.History(box, guild)
    title(box, guild and "Guild loot history" or "My loot history")
    local searchLabel = W.Text(box, "GameFontNormalSmall", "Search")
    searchLabel:SetPoint("TOPLEFT", 10, -35)
    local search = W.EditBox(box, 210)
    search:SetPoint("LEFT", searchLabel, "RIGHT", 8, 0)
    W.Button(box, "Export CSV", function() IWL.UI:ShowExport(guild) end, 94, {small = true}):SetPoint("TOPRIGHT", -9, -7)
    local show, list = tablePanel(box, {
        {"Item"}, {"Awarded to", 350}, {"Instance", 250}, {"Date", 105},
    }, 54, "No loot awards recorded.", true)
    local function refresh()
        local query, records = search:GetText():lower(), {}
        for _, award in ipairs(IWL.db.history) do
            if IWL:CanViewLootAward(award, guild) then
                local item = award.itemLink or (IWL:ValidItem(award.itemID) and IWL:ItemDisplay(award.itemID)) or "Unknown item"
                local instance = award.instance or "Unknown"
                local winner = award.winner or "Unknown"
                if query == "" or (item .. " " .. instance .. " " .. winner):lower():find(query, 1, true) then
                    records[#records + 1] = {item, winner, instance, date("%b %d %H:%M", award.time or time()),
                        itemID = award.itemID, at = award.time or 0}
                end
            end
        end
        table.sort(records, function(a, b) return a.at > b.at end)
        show(records, query ~= "" and "No awards match your search." or nil)
    end
    search:SetScript("OnTextChanged", function()
        list:SetVerticalScroll(0)
        refresh()
    end)
    return {Refresh = refresh}
end

local function teamPicker(box, choose)
    local picker
    picker = W.MenuButton(box, "Select team", function()
        local teams = IWL.RaidTeams:Data()
        local keys, items = {}, {}
        for key in pairs(teams) do keys[#keys + 1] = key end
        table.sort(keys)
        for _, key in ipairs(keys) do
            local teamKey = key
            items[#items + 1] = {text = teams[key].name, onClick = function() choose(teamKey) end}
        end
        if #items == 0 then items[1] = {text = "No raid teams", disabled = true} end
        return items
    end, 172, 172)
    picker:SetPoint("TOPLEFT", 9, -31)
    return picker
end

function Panels.Teams(box)
    local raid = IWL.RaidTeams
    title(box, "Raid teams")
    local key, refresh
    local picker = teamPicker(box, function(teamKey) key = teamKey; refresh() end)
    local teamName = W.EditBox(box, 132)
    teamName:SetPoint("LEFT", picker, "RIGHT", 12, 0)
    teamName:SetMaxLetters(32)
    W.Tooltip(teamName, "Team name", "Enter a name for the new raid team.")
    local member = W.EditBox(box, 132)
    local memberLabel = W.Text(box, "GameFontNormalSmall", "Guild character")
    memberLabel:SetPoint("TOPLEFT", 12, -65)
    member:SetPoint("LEFT", memberLabel, "RIGHT", 8, 0)
    member:SetMaxLetters(64)
    W.Tooltip(member, "Guild character", "Enter a name from the guild roster.")
    local status = W.Text(box, "GameFontDisableSmall")
    status:SetPoint("TOPLEFT", 10, -87)
    local function create()
        local newKey, err = raid:Create(teamName:GetText())
        status:SetText(err or "Team created.")
        if newKey then key = newKey; teamName:SetText(""); refresh() end
    end
    local function add()
        local ok, err = raid:SetMember(key, member:GetText(), true)
        status:SetText(err or "Member added.")
        if ok then member:SetText(""); refresh() end
    end
    local createButton = W.Button(box, "Create team", create, 92, {small = true})
    createButton:SetPoint("LEFT", teamName, "RIGHT", 5, 0)
    local addButton = W.Button(box, "Add member", add, 92, {small = true})
    addButton:SetPoint("LEFT", member, "RIGHT", 5, 0)
    local header = W.Text(box, "GameFontNormalSmall", "Team members")
    header:SetPoint("TOPLEFT", 14, -108)
    local empty = W.Text(box, "GameFontDisable")
    empty:SetPoint("TOPLEFT", 14, -136)
    local list = W.ScrollList(box, 26, function(row)
        row.name = W.Text(row, "GameFontHighlightSmall")
        row.name:SetPoint("LEFT", 6, 0)
        row.remove = W.Button(row, "Remove", function()
            local _, err = raid:SetMember(row.team, row.member, false)
            status:SetText(err or "Member removed.")
            refresh()
        end, 72, {small = true})
        row.remove:SetPoint("RIGHT", -6, 0)
    end, function(row, entry)
        row.team, row.member = entry.team, entry.name
        row.name:SetText(entry.name)
        row.remove:SetShown(raid:CanEdit())
    end)
    list:Place(8, -127, -8, 8)
    refresh = function()
        local teams = raid:Data()
        local team = teams[key]
        picker:SetText(team and team.name or "Select team")
        local canEdit = raid:CanEdit()
        for _, control in ipairs({teamName, createButton, memberLabel, member, addButton, status}) do control:SetShown(canEdit) end
        addButton:SetEnabled(team ~= nil)
        local rows = {}
        if team then
            for name in pairs(team.members) do rows[#rows + 1] = {name = name, team = key} end
            table.sort(rows, function(a, b) return a.name < b.name end)
        end
        empty:SetText(team and "This team has no members." or "Select a team to view its roster.")
        empty:SetShown(#rows == 0)
        list:SetItems(rows)
    end
    return {Refresh = refresh, OnShow = function() raid:Request() end}
end

function Panels.Attendance(box)
    local raid = IWL.RaidTeams
    title(box, "Raid attendance")
    local key, refresh
    local picker = teamPicker(box, function(teamKey) key = teamKey; refresh() end)
    local raidName = W.EditBox(box, 132)
    raidName:SetPoint("LEFT", picker, "RIGHT", 12, 0)
    raidName:SetMaxLetters(48)
    W.Tooltip(raidName, "Raid label", "Optional. Uses the current raid instance by default.")
    local status = W.Text(box, "GameFontDisableSmall")
    status:SetPoint("TOPLEFT", 10, -61)
    local recordButton = W.Button(box, "Record current raid", function()
        local ok, err = raid:Record(key, raidName:GetText())
        status:SetText(err or "Attendance recorded.")
        if ok then raidName:SetText(""); refresh() end
    end, 128, {small = true})
    recordButton:SetPoint("LEFT", raidName, "RIGHT", 5, 0)
    local legacy = W.Button(box, "Earlier records", function() key = false; refresh() end, 102, {small = true})
    legacy:SetPoint("LEFT", recordButton, "RIGHT", 8, 0)
    local show = tablePanel(box, {{"Raid"}, {"Present", 245}, {"Absent", 175}, {"Recorded", 100}},
        80, "No attendance recorded for this team.", true)
    local detail = W.Text(box, "GameFontDisableSmall", "Hover a record to see who attended.")
    detail:SetPoint("LEFT", box, "TOPLEFT", 170, -14)
    refresh = function()
        local teams, attendance = raid:Data()
        local selected = teams[key]
        picker:SetText(selected and selected.name or key == false and "Earlier records" or "Select team")
        recordButton:SetEnabled(selected ~= nil and raid:CanEdit())
        local rows = {}
        for _, record in ipairs(attendance) do
            if (key and record.team == key) or (key == false and not record.team) then
                local absent = record.absent
                rows[#rows + 1] = { record.label, #record.names, absent and #absent or "—",
                    date("%b %d %H:%M", record.at), attendance = record }
            end
        end
        show(rows, key == nil and "Select a team to view its attendance." or nil)
    end
    return {Refresh = refresh, OnShow = function() raid:Request() end}
end

function Panels.Games(box)
    title(box, "Gem Blast guild leaderboard")
    local games = IWL.Games
    local show = tablePanel(box, {{"Player"}, {"Level", 170}, {"High score", 90}},
        36, "No guild scores recorded.")
    local reset = W.Button(box, "Reset leaderboard", function()
        games:ConfirmGemLeaderboardReset()
    end, 130, {small = true})
    reset:SetPoint("TOPRIGHT", -9, -7)
    local function refresh()
        local rows = {}
        for _, score in ipairs(games:GemLeaderboardEntries()) do
            rows[#rows + 1] = {score.name, score.level or games:GetGemLevel(score.score), score.score}
            if #rows == 10 then break end
        end
        reset:SetShown(IWL:IsOfficer())
        show(rows)
    end
    return {
        Refresh = refresh,
        OnShow = function()
            games:Init()
            local score = games.db.games.gemMatch.guildHighScore or 0
            if score > 0 then games:RecordGemLeaderboard(games:GetGemPlayerName(), games:GetGemLevel(score), score) end
            games:GemSend("REQ")
        end,
    }
end
