local ADDON, IWL = ...
-- Window focus manager: never touches loot records or gameplay state.
local Focus = { counter = 30, frames = {} }
IWL.WindowFocus = Focus

function Focus:Raise(window)
    if not window or window._iwlEmbedded then return end
    -- All companion windows share a strata; level decides which is on top.
    if window.SetFrameStrata then
        local db=IronWolvesGuildDB or {}
        local priority=(window.GetName and window:GetName()=="IronWolvesGuildMainFrame") and (db.windowPriority or "HIGH") or "DIALOG"
        if priority~="MEDIUM" and priority~="HIGH" and priority~="DIALOG" then priority="HIGH" end
        window:SetFrameStrata(priority)
        if window.SetToplevel then window:SetToplevel(true) end
    end
    self.counter = self.counter + 20
    -- Prevent runaway frame levels after extended sessions.
    if self.counter > 3000 then
        local visible = {}
        for _, f in ipairs(self.frames) do
            if f and f.IsShown and f:IsShown() and f ~= window then
                table.insert(visible, f)
            end
        end
        table.sort(visible, function(a,b) return a:GetFrameLevel() < b:GetFrameLevel() end)
        local level = 30
        for _, f in ipairs(visible) do
            f:SetFrameLevel(level)
            level = level + 20
        end
        self.counter = level
    end
    window:SetFrameLevel(self.counter)
end

function Focus:Register(window)
    if not window or window._iwlEmbedded or window._ironWolvesFocusRegistered then return end
    window._ironWolvesFocusRegistered = true
    table.insert(self.frames, window)
    if window.HookScript then
        window:HookScript("OnShow", function(f) Focus:Raise(f) end)
        window:HookScript("OnMouseDown", function(f) if (IronWolvesGuildDB or {}).raiseOnClick~=false then Focus:Raise(f) end end)
    else
        local priorShow = window:GetScript("OnShow")
        window:SetScript("OnShow", function(f, ...)
            if priorShow then priorShow(f, ...) end
            Focus:Raise(f)
        end)
        local priorMouse = window:GetScript("OnMouseDown")
        window:SetScript("OnMouseDown", function(f, ...)
            if priorMouse then priorMouse(f, ...) end
            Focus:Raise(f)
        end)
    end
end

-- Frames are created lazily. Watch their creation without replacing any module methods.
local names = {
    "IronWolvesGuildMainFrame", "IronWolvesLootFrame",
    "IronWolvesLootCouncilFrame", "IronWolvesLootPityFrame",
    "IronWolvesLootHistoryFrame", "IronWolvesLootExportFrame",
    "IronWolvesLootInstancePrompt"
}
local watcher = CreateFrame("Frame")
watcher.elapsed = 0
watcher:SetScript("OnUpdate", function(self, dt)
    self.elapsed = self.elapsed + dt
    if self.elapsed < .2 then return end
    self.elapsed = 0
    for _, name in ipairs(names) do
        local f = _G[name]
        if f then Focus:Register(f) end
    end
end)
