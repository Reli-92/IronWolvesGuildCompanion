local ADDON, IWL = ...
local G = {}
-- Use Blizzard's own dialog art and button templates, not flat color overlays.
local function NativePanel(parent, inset)
    local opaque=parent:CreateTexture(nil,"BACKGROUND");opaque:SetAllPoints();opaque:SetColorTexture(.065,.055,.04,1)
    local skin=CreateFrame("Frame",nil,parent,BackdropTemplateMixin and "BackdropTemplate" or nil)
    skin:SetPoint("TOPLEFT",inset,-inset);skin:SetPoint("BOTTOMRIGHT",-inset,inset)
    skin:SetFrameLevel(parent:GetFrameLevel())
    if skin.SetBackdrop then
        skin:SetBackdrop({bgFile="Interface\\DialogFrame\\UI-DialogBox-Background",edgeFile="Interface\\DialogFrame\\UI-DialogBox-Border",tile=true,tileSize=32,edgeSize=24,insets={left=6,right=6,top=6,bottom=6}})
        skin:SetBackdropColor(.65,.60,.50,1)
    end
    return skin
end

IWL.GuildUI = G
local frame, tabs, content, rows, heading, detail, subtitle
local active="Chat"
local names={"Chat","Roster","Events","Overview","Professions","Bank","Hall of Fame","Info & Log","Ranks","Blacklist","Dashboard","Officer","PvP","Games","Teams","Requests","Settings"}
local shellPages={Chat=true,Overview=true,Professions=true,Bank=true,["Hall of Fame"]=true,["Info & Log"]=true,Ranks=true,Blacklist=true}
local selected=nil
local bagToggle, professionAutoToggle, professionShareToggle, professionRefreshButton, professionStatus
local settingsControls, settingsSearch, settingsCategoryButtons, settingsDescription, settingsHeadings, settingsSearchLabel
local priorityButton, raiseButton, priorityHelp, raiseHelp
local settingsCategory="All"
local settingsCategories={"All","Professions","Minimap & Interface","Window"}
local dashboardBioEdit, dashboardBioMessage, dashboardBioCard, dashboardRefreshButton
local dashboardProfessionText
-- Keep typing in edit boxes from triggering gameplay bindings.
-- Some Forever clients may not expose SetPropagateKeyboardInput.
local function configureTextInput(edit)
    edit:SetAutoFocus(false)
    edit:EnableKeyboard(true)
    if edit.SetPropagateKeyboardInput then
        edit:SetPropagateKeyboardInput(false)
    end
    edit:HookScript("OnEditFocusGained", function(self)
        if self.SetPropagateKeyboardInput then self:SetPropagateKeyboardInput(false) end
    end)
    edit:HookScript("OnEnterPressed", function(self) self:ClearFocus() end)
    edit:HookScript("OnHide", function(self) self:ClearFocus() end)
end
-- Use an actual UI texture instead of Unicode emoji (unsupported by WoW fonts).
local function memberStatusColor(m)
    if not m.online then return 0.91, 0.23, 0.23 end
    if m.away then return 0.96, 0.77, 0.20 end
    return 0.20, 0.86, 0.40
end
local function memberStatusText(m)
    if not m.online then return "Offline" end
    if m.away then return "Away" end
    return "Online"
end
local function memberStatusLabel(m)
    if not m.online then return "Offline" end
    if m.away then return "Away" end
    return "Online"
end
local profileBack, searchBox, filterButton, rosterHeader, rosterColumns, rosterSearchLabel
local profilePanel, profileTitle, profileDetails, profileProfessions, profileAbout, aboutEdit, saveAbout, captureProfessions, profileNote, profileArmory
local dashboardCards = {}
local armory
local rosterFilter="All"
local filteredMembers={}
local function button(parent,label,width,click)
    local b=CreateFrame("Button",nil,parent,"UIPanelButtonTemplate")
    b:SetSize(width,23); b:SetText(label); b:SetScript("OnClick",click); return b
end
local function line(parent,x,y,width)
    local t=parent:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
    t:SetPoint("TOPLEFT",x,y);t:SetWidth(width);t:SetJustifyH("LEFT");return t
end
function G:Create()
    if not IWL:IsIronWolvesMember() then return end
    if frame then return end
    frame=CreateFrame("Frame","IronWolvesGuildMainFrame",UIParent,BackdropTemplateMixin and "BackdropTemplate" or nil)
    NativePanel(frame,0)
    frame:SetFrameStrata("DIALOG")
    frame:SetSize(1080,810);frame:SetPoint("CENTER");frame:SetMovable(true);frame:EnableMouse(true)
    frame:RegisterForDrag("LeftButton");frame:SetScript("OnDragStart",frame.StartMoving)
    frame:SetScript("OnDragStop",frame.StopMovingOrSizing)
    frame:Hide()
    if UISpecialFrames then table.insert(UISpecialFrames,"IronWolvesGuildMainFrame") end
    -- Explicit close button: some Forever clients do not expose the template's close control.
    local exit=CreateFrame("Button",nil,frame,"UIPanelCloseButton")
    exit:SetPoint("TOPRIGHT",-8,-8)
    exit:SetFrameLevel(frame:GetFrameLevel()+10)
    exit:SetScript("OnClick",function() frame:Hide() end)
    local portrait=frame:CreateTexture(nil,"ARTWORK")
    portrait:SetTexture("Interface\\CharacterFrame\\UI-Character-Portrait-Border")
    portrait:SetSize(80,80);portrait:SetPoint("TOPLEFT",5,-2)
    local crest=frame:CreateTexture(nil,"ARTWORK")
    crest:SetTexture("Interface\\AddOns\\IronWolvesGuild\\Textures\\IronWolvesGoldCrest")
    crest:SetSize(48,48);crest:SetPoint("TOPLEFT",20,-16)
    local title=frame:CreateFontString(nil,"OVERLAY","GameFontNormalLarge")
    title:SetPoint("TOPLEFT",84,-18);title:SetText("Iron Wolves - Guild Companion");title:SetTextColor(1,.78,.32)
    subtitle=frame:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
    subtitle:SetPoint("TOPLEFT",85,-39);subtitle:SetText("Guild Rank: Loading...");subtitle:SetTextColor(0.96,0.81,0.52)
    local updateLabel=frame:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
    updateLabel:SetPoint("TOPRIGHT",-65,-40)
    updateLabel:SetWidth(370);updateLabel:SetJustifyH("RIGHT")
    updateLabel:SetTextColor(1,.76,.36)
    updateLabel:SetText(IWL.GuildPresence and IWL.GuildPresence:UpdateStatus() or "Installed: v0.8.1")
    G.updateLabel=updateLabel
    local manage=button(frame,"Management",110,function() if IWL.Management then IWL.Management:Show() end end)
    manage:SetPoint("TOPRIGHT",-65,-12)
    local native=button(frame,"Blizzard UI",110,function() if IWL.GuildShell then IWL.GuildShell:Native() end end);native:SetPoint("TOPRIGHT",-185,-12)
    tabs={}

    for i,name in ipairs(names) do
        local ok,b=pcall(CreateFrame,"Button",nil,frame,"CharacterFrameTabButtonTemplate")
        if not ok then b=CreateFrame("Button",nil,frame,"UIPanelButtonTemplate") else b.iwlNativeTab=true end
        b:SetText(name);b:SetSize(108,28);b:SetScript("OnClick",function() if name=="Officer" and not (IWL.Permissions and IWL.Permissions:Can("officer_dashboard")) then return end; active=name;if name~="Roster" then selected=nil end;G:Refresh() end)
        b:SetPoint("BOTTOMLEFT",20+((i-1)%9)*115, 12+math.floor((i-1)/9)*26)
        local glow=b:CreateTexture(nil,"OVERLAY");glow:SetAllPoints();glow:SetColorTexture(1,.75,.18,.23);glow:Hide();b.iwlGlow=glow
        tabs[i]=b
    end
    content=CreateFrame("Frame",nil,frame)
    content:SetPoint("TOPLEFT",20,-82);content:SetPoint("BOTTOMRIGHT",-20,72)
    NativePanel(content,0)
    heading=line(content,5,-8,1000)
    detail=line(content,5,-44,1000)
    detail:SetJustifyV("TOP")
    -- Roster wheel navigation keeps the 12 visible buttons and avoids clipping.
    local rosterWheel=CreateFrame("Frame",nil,content)
    rosterWheel:SetPoint("TOPLEFT",5,-82)
    rosterWheel:SetPoint("BOTTOMRIGHT",-25,38)
    rosterWheel:EnableMouseWheel(true)
    rosterWheel:SetScript("OnMouseWheel",function(_,delta)
        if active~="Roster" or selected then return end
        local total=#filteredMembers
        G.scrollOffset=math.max(0,math.min(math.max(0,total-12),(G.scrollOffset or 0)-(delta*3)))
        G:Refresh()
    end)
    G.rosterWheel=rosterWheel
    -- Column-based roster: no space-padded labels (proportional WoW fonts misalign those).
    rows={}
    local columns={
        {x=15,w=96,field="status"},
        {x=122,w=255,field="name"},
        {x=391,w=65,field="level"},
        {x=465,w=135,field="class"},
        {x=610,w=200,field="rank"},
        {x=820,w=155,field="addon"},
    }
    for i=1,12 do
        local idx=i
        local b=CreateFrame("Button",nil,content)
        b:SetSize(985,29)
        b:SetPoint("TOPLEFT",5,-145-(i-1)*30)
        b:RegisterForClicks("LeftButtonUp")
        b:SetScript("OnClick",function()
            local m=G.visible and G.visible[idx]
            if m then selected=m.name;active="Roster";G:Refresh() end
        end)
        b:EnableMouseWheel(true)
        b:SetScript("OnMouseWheel",function(_,delta)
            local total=#filteredMembers
            G.scrollOffset=math.max(0,math.min(math.max(0,total-12),(G.scrollOffset or 0)-(delta*3)))
            G:Refresh()
        end)
        local bg=b:CreateTexture(nil,"BACKGROUND")
        bg:SetAllPoints();bg:SetTexture("Interface\\Buttons\\WHITE8X8")
        bg:SetVertexColor(i%2==0 and .12 or .17,i%2==0 and .105 or .15,.09,.8)
        local hover=b:CreateTexture(nil,"HIGHLIGHT")
        hover:SetAllPoints();hover:SetTexture("Interface\\Buttons\\WHITE8X8")
        hover:SetVertexColor(.48,.30,.07,.33)
        local bottom=b:CreateTexture(nil,"BORDER")
        bottom:SetTexture("Interface\\Buttons\\WHITE8X8")
        bottom:SetPoint("BOTTOMLEFT",0,0);bottom:SetPoint("BOTTOMRIGHT",0,0)
        bottom:SetHeight(1);bottom:SetVertexColor(.34,.24,.09,.7)
        b.cells={}
        for _,col in ipairs(columns) do
            local t=b:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
            t:SetPoint("LEFT",b,"LEFT",col.x,0)
            t:SetWidth(col.w);t:SetJustifyH("LEFT")
            t:SetWordWrap(false)
            b.cells[col.field]=t
        end
        -- Textured status dot; separate from font glyphs for WoW Forever compatibility.
        local dot=b:CreateTexture(nil,"OVERLAY")
        dot:SetSize(12,12)
        dot:SetPoint("LEFT",b,"LEFT",15,0)
        dot:SetTexture("Interface\\AddOns\\IronWolvesGuild\\Textures\\StatusDot.tga")
        b.statusDot=dot
        b.cells.status:SetPoint("LEFT",b,"LEFT",33,0)
        b.cells.status:SetWidth(76)
        rows[i]=b
    end
    profileBack=button(content,"< Back to Roster",155,function() selected=nil;G:Refresh() end)
    profileBack:SetPoint("TOPLEFT",5,-83)
    -- Member profile detail page: a readable card, not a separate main tab.
    profilePanel=CreateFrame("Frame",nil,content)
    profilePanel:SetPoint("TOPLEFT",5,-120);profilePanel:SetSize(985,465)
    local bg=profilePanel:CreateTexture(nil,"BACKGROUND")
    bg:SetAllPoints();bg:SetTexture("Interface\\Buttons\\WHITE8X8");bg:SetVertexColor(.09,.073,.045,.96)
    local rim=profilePanel:CreateTexture(nil,"BORDER")
    rim:SetTexture("Interface\\Buttons\\WHITE8X8");rim:SetPoint("TOPLEFT",0,0);rim:SetPoint("TOPRIGHT",0,0);rim:SetHeight(2);rim:SetVertexColor(.75,.52,.17,1)
    profileTitle=line(profilePanel,20,-18,925)
    profileTitle:SetFontObject("GameFontNormalLarge")
    profileDetails=line(profilePanel,20,-65,370)
    profileProfessions=line(profilePanel,20,-173,370)
    profileAbout=line(profilePanel,20,-282,370)
    profileNote=line(profilePanel,20,-444,925)
    aboutEdit=CreateFrame("EditBox",nil,profilePanel,"InputBoxTemplate")
    aboutEdit:SetSize(310,26);aboutEdit:SetPoint("TOPLEFT",20,-340);aboutEdit:SetAutoFocus(false)
    aboutEdit:SetMaxLetters(500)
    configureTextInput(aboutEdit)
    aboutEdit:SetScript("OnEscapePressed",function(self) self:ClearFocus() end)
    saveAbout=button(profilePanel,"Save My Bio",130,function()
        if IWL.Profiles and IWL.Profiles:SetAbout(aboutEdit:GetText()) then
            profileNote:SetText("Biography saved. Sharing follows your privacy setting.")
            G:Refresh()
        end
    end)
    saveAbout:SetPoint("TOPLEFT",20,-376)
    captureProfessions=button(profilePanel,"Capture My Professions",215,function()
        if IWL.Profiles then
            local ok,result=IWL.Profiles:CaptureSnapshot()
            profileNote:SetText(ok and "Professions captured locally; sharing is not yet enabled." or tostring(result))
            G:Refresh()
        end
    end)
    captureProfessions:SetPoint("TOPLEFT",160,-376)
    captureProfessions:SetWidth(215)
    if IWL.ProfileArmory then profileArmory=IWL.ProfileArmory:Create(profilePanel) end
    profilePanel:Hide()
    rosterHeader=line(content,5,-115,990)
    rosterHeader:SetTextColor(1,.78,.32)
    rosterHeader:SetText("")
    rosterColumns={}
    for _,col in ipairs({{x=20,t="STATUS"},{x=127,t="CHARACTER"},{x=396,t="LEVEL"},{x=470,t="CLASS"},{x=615,t="GUILD RANK"},{x=825,t="COMPANION"}}) do
        local t=content:CreateFontString(nil,"OVERLAY","GameFontNormalSmall")
        t:SetPoint("TOPLEFT",col.x,-115);t:SetText(col.t);t:SetTextColor(1,.75,.32)
        rosterColumns[#rosterColumns+1]=t
    end
    rosterSearchLabel=content:CreateFontString(nil,"OVERLAY","GameFontNormalSmall")
    rosterSearchLabel:SetPoint("TOPLEFT",8,-57)
    rosterSearchLabel:SetText("Search:");rosterSearchLabel:SetTextColor(1,.75,.32)
    searchBox=CreateFrame("EditBox",nil,content,"InputBoxTemplate")
    searchBox:SetSize(300,25);searchBox:SetPoint("TOPLEFT",92,-51)
    configureTextInput(searchBox)
    searchBox:SetScript("OnTextChanged",function() G.scrollOffset=0;if active=="Roster" and not selected then G:Refresh() end end)
    searchBox:SetScript("OnEscapePressed",function(self)self:ClearFocus()end)
    filterButton=button(content,"Rank: All",145,function()
        local options={"All","Officers","Members","Iron King","Iron Warden","Iron Lord","Iron Knight Commander","Iron Paragon","Iron Champion","Iron Knight","Iron Squire","Iron Sentinel","Iron Page"}
        local n=1;for i,v in ipairs(options) do if v==rosterFilter then n=i;break end end
        rosterFilter=options[(n%#options)+1];G.scrollOffset=0;G:Refresh()
    end)
    filterButton:SetPoint("TOPLEFT",420,-51)
    local prev=button(content,"Previous",100,function()G.scrollOffset=math.max(0,(G.scrollOffset or 0)-12);G:Refresh()end)
    prev:SetPoint("BOTTOMLEFT",5,6);G.prev=prev
    local nextB=button(content,"Next",100,function()G.scrollOffset=(G.scrollOffset or 0)+12;G:Refresh()end)
    nextB:SetPoint("BOTTOMLEFT",115,6);G.next=nextB
    local position=line(content,770,-55,220)
    G.position=position
    local refresh=button(content,"Refresh Roster",130,function()IWL.GuildRoster:Request()end)
    refresh:SetPoint("BOTTOMRIGHT",-5,6);G.refresh=refresh
    local loot=button(content,"Open Loot Manager",180,function()IWL.UI:Show()end)
    loot:SetPoint("TOPLEFT",5,-100);G.loot=loot
    local pity=button(content,"My Item Pity",130,function()IWL.UI:ShowPity()end)
    pity:SetPoint("TOPLEFT",195,-100);G.pity=pity
    local pvp=button(content,"Open PvP Leaderboards",185,function()IWL.PvP:ShowUI()end)
    pvp:SetPoint("TOPLEFT",5,-135);G.pvp=pvp
    local gamesLeaderboard=button(content,"Gem Blast Leaderboard",205,function() if IWL.Games then IWL.Games:ToggleGemLeaderboard() end end)
    gamesLeaderboard:SetPoint("TOPLEFT",5,-245);G.gamesLeaderboard=gamesLeaderboard
    G.gameButtons={}
    for i,game in ipairs({
      {"Play Gem Blast",function() IWL.Games:ToggleGemGame(true) end},
      {"Play Iron Mines",function() IWL.Games:ToggleMinesweeper(true) end},
      {"Play Wolf Solitaire",function() IWL.Games:ToggleSolitaire(true) end},
    }) do
      local b=button(content,game[1],185,game[2]);b:SetPoint("TOPLEFT",5+(i-1)*200,-155)
      G.gameButtons[#G.gameButtons+1]=b
    end
    local gowEvents=button(content,"Open Guild Events",185,function()if IWL.GoW then IWL.GoW:Show("Events") end end)
    gowEvents:SetPoint("TOPLEFT",5,-100);G.gowEvents=gowEvents
    local gowTeams=button(content,"Open Guild Teams",185,function()if IWL.GoW then IWL.GoW:Show("Teams") end end)
    gowTeams:SetPoint("TOPLEFT",5,-100);G.gowTeams=gowTeams
    local history=button(content,"Loot History",130,function()if IWL.UI.ShowHistory then IWL.UI:ShowHistory() else IWL.UI:Show() end end)
    history:SetPoint("TOPLEFT",335,-100);G.history=history
    local bagSlider, bagSliderLabel
    bagToggle=button(content,'',310,function()
        if IWL.MinimapBag then IWL.MinimapBag:SetEnabled(not (IronWolvesGuildDB and IronWolvesGuildDB.minimapBagEnabled));G:Refresh() end
    end)
    bagToggle:SetPoint('TOPLEFT',5,-125)
    bagSliderLabel=content:CreateFontString(nil,'OVERLAY','GameFontNormal')
    bagSliderLabel:SetPoint('TOPLEFT',10,-178)
    bagSliderLabel:SetTextColor(0.91,0.69,0.28)
    bagSlider=CreateFrame('Slider','IronWolvesMinimapBagOpacitySlider',content,'OptionsSliderTemplate')
    bagSlider:SetPoint('TOPLEFT',20,-210)
    bagSlider:SetWidth(260)
    bagSlider:SetMinMaxValues(0,80)
    bagSlider:SetValueStep(5)
    if bagSlider.SetObeyStepOnDrag then bagSlider:SetObeyStepOnDrag(true) end
    local low=_G[bagSlider:GetName()..'Low'];if low then low:SetText('0%') end
    local high=_G[bagSlider:GetName()..'High'];if high then high:SetText('80%') end
    local label=_G[bagSlider:GetName()..'Text'];if label then label:SetText('') end
    bagSlider:SetScript('OnValueChanged',function(_,value)
        local percent=math.floor(value/5+0.5)*5
        bagSliderLabel:SetText('Tray background opacity: '..percent..'%')
        if IWL.MinimapBag then IWL.MinimapBag:SetOpacity(percent/100) end
    end)
    G.bagSlider=bagSlider;G.bagSliderLabel=bagSliderLabel
    -- Settings are searchable and grouped; manual refresh lives on the Dashboard.
    settingsControls={}
    local function settingsLine(x,y,w,text,color)
        local t=line(content,x,y,w);t:SetText(text)
        if color then t:SetTextColor(color[1],color[2],color[3]) end
        settingsControls[#settingsControls+1]=t
        return t
    end
    settingsSearchLabel=settingsLine(10,-82,220,"SEARCH SETTINGS",{1,.77,.35})
    settingsSearch=CreateFrame("EditBox",nil,content,"InputBoxTemplate")
    settingsSearch:SetSize(420,25);settingsSearch:SetPoint("TOPLEFT",15,-102)
    configureTextInput(settingsSearch);settingsSearch:SetMaxLetters(90)
    settingsSearch:SetScript("OnEscapePressed",function(self)self:ClearFocus()end)
    settingsSearch:SetScript("OnTextChanged",function()if active=="Settings" then G:Refresh() end end)
    settingsControls[#settingsControls+1]=settingsSearch
    settingsCategoryButtons={}
    for i,category in ipairs(settingsCategories) do
        local categoryButton=button(content,category,i==3 and 180 or 130,function()
            settingsCategory=category;G:Refresh()
        end)
        categoryButton:SetPoint("TOPLEFT",10+(i-1)*155,-143)
        settingsCategoryButtons[#settingsCategoryButtons+1]=categoryButton
        settingsControls[#settingsControls+1]=categoryButton
    end
    settingsHeadings={
        professions=settingsLine(10,-199,850,"PROFESSIONS",{1,.77,.35}),
        minimap=settingsLine(10,-370,850,"MINIMAP & INTERFACE",{1,.77,.35}),
        window=settingsLine(10,-515,850,"WINDOW PRIORITY",{1,.77,.35})
    }
    priorityButton=button(content,"",330,function()
        IronWolvesGuildDB=IronWolvesGuildDB or {}
        local current=IronWolvesGuildDB.windowPriority or "HIGH"
        IronWolvesGuildDB.windowPriority=(current=="MEDIUM" and "HIGH") or (current=="HIGH" and "DIALOG") or "MEDIUM"
        if IWL.WindowFocus then IWL.WindowFocus:Raise(frame) end
        G:Refresh()
    end)
    priorityButton:SetPoint("TOPLEFT",15,-543)
    raiseButton=button(content,"",330,function()
        IronWolvesGuildDB=IronWolvesGuildDB or {}
        IronWolvesGuildDB.raiseOnClick=not (IronWolvesGuildDB.raiseOnClick~=false)
        G:Refresh()
    end)
    raiseButton:SetPoint("TOPLEFT",15,-579)
    priorityHelp=settingsLine(355,-548,530,"Window layer: Normal / High / Always on Top. High is recommended.")
    raiseHelp=settingsLine(355,-584,530,"Raise Companion when clicked; opening it always brings it forward.")
    settingsControls[#settingsControls+1]=priorityButton
    settingsControls[#settingsControls+1]=raiseButton
    professionAutoToggle=button(content,"",330,function()
        if IWL.Profiles then
            local settings=IWL.Profiles:Settings()
            IWL.Profiles:SetAutoRefresh(not settings.autoProfessionRefresh)
            G:Refresh()
        end
    end)
    professionAutoToggle:SetPoint("TOPLEFT",15,-226)
    professionShareToggle=button(content,"",330,function()
        if IWL.Profiles then
            local settings=IWL.Profiles:Settings()
            IWL.Profiles:SetSharing(not settings.shareProfessions)
            G:Refresh()
        end
    end)
    professionShareToggle:SetPoint("TOPLEFT",15,-293)
    local autoDesc=settingsLine(365,-230,625,"Read your own professions automatically, at most once per hour while logged in.")
    local shareDesc=settingsLine(365,-297,625,"Allow future guild profile sharing. No data is broadcast in this beta.")
    settingsDescription={auto=autoDesc,share=shareDesc}
    bagToggle:ClearAllPoints();bagToggle:SetPoint("TOPLEFT",15,-399)
    G.bagSlider:ClearAllPoints();G.bagSlider:SetPoint("TOPLEFT",25,-494)
    G.bagSliderLabel:ClearAllPoints();G.bagSliderLabel:SetPoint("TOPLEFT",15,-469)
    local bagDesc=settingsLine(365,-403,625,"Collect compatible minimap buttons into one expandable bag.")
    local opacityDesc=settingsLine(365,-476,625,"Change the tray background opacity without dimming addon icons.")
    settingsDescription.bag=bagDesc;settingsDescription.opacity=opacityDesc
    settingsControls[#settingsControls+1]=professionAutoToggle
    settingsControls[#settingsControls+1]=professionShareToggle
    settingsControls[#settingsControls+1]=bagToggle
    settingsControls[#settingsControls+1]=G.bagSlider
    settingsControls[#settingsControls+1]=G.bagSliderLabel
    -- Member-first dashboard: self information and local personal loot records.
    local function card(x,y,w,h,titleText)
        local panel=CreateFrame("Frame",nil,content)
        panel:SetPoint("TOPLEFT",x,y);panel:SetSize(w,h)
        local bg=panel:CreateTexture(nil,"BACKGROUND")
        bg:SetAllPoints();bg:SetTexture("Interface\\Buttons\\WHITE8X8");bg:SetVertexColor(.075,.06,.035,.94)
        local edge=panel:CreateTexture(nil,"BORDER")
        edge:SetTexture("Interface\\Buttons\\WHITE8X8")
        edge:SetPoint("TOPLEFT",0,0);edge:SetPoint("TOPRIGHT",0,0);edge:SetHeight(2);edge:SetVertexColor(.76,.52,.16,1)
        local label=panel:CreateFontString(nil,"OVERLAY","GameFontNormal")
        label:SetPoint("TOPLEFT",12,-12);label:SetText(titleText);label:SetTextColor(1,.79,.38)
        local body=panel:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
        body:SetPoint("TOPLEFT",12,-36);body:SetWidth(w-24);body:SetJustifyH("LEFT");body:SetJustifyV("TOP")
        dashboardCards[#dashboardCards+1]=panel
        panel:Hide()
        return panel,body
    end
    local playerCard,playerBody=card(475,-7,255,145,"YOUR CHARACTER")
    local guildCard,guildBody=card(740,-7,255,145,"GUILD AT A GLANCE")
    local pityCard,pityBody=card(475,-162,255,178,"YOUR ITEM PITY")
    local awardsCard,awardsBody=card(740,-162,255,178,"YOUR RECENT LOOT")
    local pityOpen=button(pityCard,"View All Pity",135,function() if IWL.UI then IWL.UI:ShowPity() end end)
    pityOpen:SetPoint("BOTTOMLEFT",12,10)
    local awardsOpen=button(awardsCard,"Full Loot History",155,function() if IWL.UI and IWL.UI.ShowHistory then IWL.UI:ShowHistory() end end)
    awardsOpen:SetPoint("BOTTOMLEFT",12,10)
    local professionCard,professionBody=card(475,-351,520,125,"MY PROFESSIONS")
    dashboardProfessionText=professionBody
    professionRefreshButton=button(professionCard,"Refresh Character Profile",190,function()
        if IWL.Profiles then
            local ok,result=IWL.Profiles:CaptureSnapshot()
            professionStatus=tostring(result)
            G:Refresh()
        end
    end)
    professionRefreshButton:SetPoint("BOTTOMRIGHT",-12,10)
    dashboardBioCard=card(475,-483,520,118,"MY CHARACTER BIO")
    dashboardBioEdit=CreateFrame("EditBox",nil,dashboardBioCard,"InputBoxTemplate")
    dashboardBioEdit:SetSize(475,27);dashboardBioEdit:SetPoint("TOPLEFT",15,-36)
    dashboardBioEdit:SetMaxLetters(500);configureTextInput(dashboardBioEdit)
    dashboardBioEdit:SetScript("OnEscapePressed",function(self)self:ClearFocus()end)
    local bioSave=button(dashboardBioCard,"Save Biography",155,function()
        if IWL.Profiles and IWL.Profiles:SetAbout(dashboardBioEdit:GetText()) then
            dashboardBioMessage:SetText("Biography saved. Shared on request if enabled.")
            dashboardBioEdit:ClearFocus()
        end
    end)
    bioSave:SetPoint("TOPLEFT",15,-70)
    dashboardBioMessage=dashboardBioCard:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
    dashboardBioMessage:SetPoint("TOPLEFT",180,-78)
    dashboardBioMessage:SetWidth(480);dashboardBioMessage:SetJustifyH("LEFT")
    dashboardBioMessage:SetText("Only Iron Wolves members using Companion can request your profile.")
    G.dashboard={player=playerBody,guild=guildBody,pity=pityBody,awards=awardsBody}
    if IWL.Armory then armory=IWL.Armory:Create(content) end
    if IWL.GuildCalendar then IWL.GuildCalendar:Create(content) end
    if IWL.RequestsUI then IWL.RequestsUI:Create(content) end
    self:Refresh()
end
function G:Hide() if frame then frame:Hide() end end
function G:RefreshPresence()
 if frame and frame:IsShown() and active=="Roster" and not selected then self:Refresh() end
end
function G:Refresh()
    if not frame then return end
    if not IWL:IsIronWolvesMember() then frame:Hide();return end
    for _,b in ipairs(rows) do b:Hide() end
    local isOfficer = IWL.Permissions and IWL.Permissions:Can("officer_dashboard")
    if active=="Officer" and not isOfficer then active="Dashboard" end
    if tabs and tabs[12] then if isOfficer then tabs[12]:Show() else tabs[12]:Hide() end end
    -- Keep the selected tab visually distinct, including after roster refreshes.
    for i,b in ipairs(tabs) do
        local selectedTab = names[i] == active
        if b.iwlNativeTab and selectedTab and PanelTemplates_SelectTab then
            PanelTemplates_SelectTab(b)
        elseif b.iwlNativeTab and not selectedTab and PanelTemplates_DeselectTab then
            PanelTemplates_DeselectTab(b)
        end
        local font = b:GetFontString()
        if font then
            if selectedTab then font:SetTextColor(1,0.94,0.70)
            else font:SetTextColor(1,0.78,0.32) end
        end
        if b.iwlGlow then if selectedTab then b.iwlGlow:Show() else b.iwlGlow:Hide() end end
        b:SetAlpha(1)
    end
    -- Prefer the player's actual guild rank from the client; use the
    -- existing roster cache when the API hasn't populated rank data yet.
    local rank
    if IsInGuild and IsInGuild() then
        if GetGuildInfo then
            local ok, guildName, guildRank = pcall(GetGuildInfo,"player")
            if ok and type(guildRank)=="string" and guildRank~="" then rank=guildRank end
        end
        if not rank and IWL.GuildRoster and IWL.GuildRoster.members then
            local playerName = UnitName and UnitName("player")
            if playerName then
                for _,member in ipairs(IWL.GuildRoster.members) do
                    if member.name and member.name:match("^[^-]+") == playerName then
                        if member.rank and member.rank~="Unknown" then rank=member.rank end
                        break
                    end
                end
            end
        end
    end
    if subtitle then subtitle:SetText("Guild Rank: "..(rank or ((IsInGuild and IsInGuild()) and "Updating roster..." or "Not in a guild"))) end
    if IWL.GuildCalendar then IWL.GuildCalendar:Hide() end
    if IWL.RequestsUI then IWL.RequestsUI:Hide() end
    for _,panel in ipairs(dashboardCards) do panel:Hide() end
    if armory then armory:Hide() end
    G.position:SetText("");if profilePanel then profilePanel:Hide() end;if profileArmory then profileArmory:Hide() end;if profileBack then profileBack:Hide();if active~="Roster" or selected then searchBox:Hide() end;filterButton:Hide();rosterHeader:Hide();if rosterColumns then for _,c in ipairs(rosterColumns) do c:Hide() end end;if rosterSearchLabel then rosterSearchLabel:Hide() end end;G.rosterWheel:Hide();G.prev:Hide();G.next:Hide();G.refresh:Hide();G.loot:Hide();G.pity:Hide();G.history:Hide();G.pvp:Hide();G.gamesLeaderboard:Hide();if G.gameButtons then for _,b in ipairs(G.gameButtons) do b:Hide() end end;G.gowEvents:Hide();G.gowTeams:Hide();if bagToggle then bagToggle:Hide() end;if G.bagSlider then G.bagSlider:Hide();G.bagSliderLabel:Hide() end;if settingsControls then for _,control in ipairs(settingsControls) do if control~=settingsSearch or active~="Settings" then control:Hide() end end end
    local roster=IWL.GuildRoster
    local count,online,officers=roster:Counts()
    if IWL.GuildShell then IWL.GuildShell:Hide() end
    if shellPages[active] and IWL.GuildShell then
        heading:SetText("");detail:SetText("");IWL.GuildShell:Show(content,active)
    elseif active=="Dashboard" then
        heading:SetText("");detail:SetText("")
        for _,panel in ipairs(dashboardCards) do panel:Show() end
        if armory then armory:Show();IWL.Armory:Refresh() end
        if dashboardBioEdit and not dashboardBioEdit:HasFocus() then
            local ownProfile=IWL.Profiles and IWL.Profiles:Get(UnitName("player"))
            dashboardBioEdit:SetText((ownProfile and ownProfile.about) or "")
        end
        local name=UnitName and UnitName("player") or "Unknown"
        local level=UnitLevel and UnitLevel("player") or "?"
        local className=UnitClass and UnitClass("player") or "Unknown"
        local zone=GetRealZoneText and GetRealZoneText() or (GetZoneText and GetZoneText()) or "Unknown"
        local playerRank=rank or "Unknown"
        local status="Online"
        G.dashboard.player:SetText(("|cffffd98a%s|r\nLevel %s  %s\nGuild Rank: %s\nZone: %s\nStatus: %s"):format(tostring(name),tostring(level),tostring(className),tostring(playerRank),tostring(zone),status))
        if dashboardProfessionText then
            local personal=IWL.Profiles and IWL.Profiles:Get(UnitName("player"))
            local summary=IWL.Profiles and IWL.Profiles:ProfessionText(personal) or "Not available"
            dashboardProfessionText:SetText(summary..(professionStatus and ("\n"..professionStatus) or ""))
        end
        local guild=GetGuildInfo and GetGuildInfo("player") or "Not in a guild"
        local motd=GetGuildRosterMOTD and GetGuildRosterMOTD() or ""
        if #motd>80 then motd=motd:sub(1,77).."..." end
        G.dashboard.guild:SetText(("|cffffd98a%s|r\nMembers: %d   Online: %d\nOfficers (ranks 1-4): %d\n\nMOTD: %s"):format(tostring(guild),count,online,officers,motd~="" and motd or "Not available"))
        local who=IWL.Me and IWL:Me() or name
        local pityList=IWL.PityList and IWL.db and IWL.db.pity and IWL:PityList(who) or {}
        if #pityList==0 then
            G.dashboard.pity:SetText("No active item pity recorded.\n\nPity is tracked separately for each item and character.")
        else
            local lines={}
            for i=1,math.min(3,#pityList) do
                local item=pityList[i]
                local display=IWL.ItemDisplay and IWL:ItemDisplay(item.itemID) or ("Item "..tostring(item.itemID))
                lines[#lines+1]=display.."  |cff67ee85+"..tostring(item.value).."|r"
            end
            if #pityList>3 then lines[#lines+1]="...and "..(#pityList-3).." more" end
            G.dashboard.pity:SetText(table.concat(lines,"\n"))
        end
        local awards={}
        if IWL.db and type(IWL.db.history)=="table" then
            for i=#IWL.db.history,1,-1 do
                local rec=IWL.db.history[i]
                if rec and rec.winner and IWL.Norm and IWL:Norm(rec.winner)==who then
                    awards[#awards+1]=rec
                    if #awards>=3 then break end
                end
            end
        end
        if #awards==0 then
            G.dashboard.awards:SetText("No confirmed loot awards for this character in local history.")
        else
            local lines={}
            for _,rec in ipairs(awards) do
                local display=rec.itemLink or (IWL.ItemDisplay and IWL:ItemDisplay(rec.itemID)) or "Unknown item"
                lines[#lines+1]=display.."\n|cffbba477"..(rec.instance or "Unknown instance").."|r"
            end
            G.dashboard.awards:SetText(table.concat(lines,"\n"))
        end
    elseif active=="Roster" then
        heading:SetText("Guild Roster — "..count.." members")
        if selected then
            local found=nil
            for _,m in ipairs(roster.members or {}) do if m.name==selected then found=m;break end end
            profileBack:Show()
            detail:SetText("")
            if found then
                profilePanel:Show()
                if IWL.ProfileSync and not IWL:IsOwnRosterCharacter(found.name) then IWL.ProfileSync:Request(found.name) end
                if IWL.ProfileArmory then IWL.ProfileArmory:Show(found.name) end
                profileTitle:SetText(found.name.."  |  "..(found.rank or "Guild Member"))
                profileDetails:SetText("CHARACTER INFORMATION\n\nLevel: "..tostring(found.level or "?").."\nClass: "..tostring(found.class or "?").."\nZone: "..tostring(found.zone or "Unknown").."\nStatus: "..memberStatusLabel(found).."\nCompanion: "..(IWL.GuildPresence and IWL.GuildPresence:Status(found.name,found.online) or "Unknown").."\n\nMain / Alt: Not verified")
                local own=IWL.IsOwnRosterCharacter and IWL:IsOwnRosterCharacter(found.name)
                local personal=IWL.Profiles and (own and IWL.Profiles:Own() or (IWL.ProfileSync and IWL.ProfileSync:Get(found.name)))
                profileProfessions:SetText("PROFESSIONS\n\n"..(IWL.Profiles and IWL.Profiles:ProfessionText(personal) or "Not available"))
                profileAbout:SetText("MEMBER BIO\n"..((personal and personal.about and personal.about~="") and personal.about or "No biography shared."))
                if own then
                    aboutEdit:Show();saveAbout:Show();captureProfessions:Show()
                    if not aboutEdit:HasFocus() then aboutEdit:SetText(personal and personal.about or "") end
                    profileNote:SetText("Your profile is saved locally and can be shared with Iron Wolves members.")
                else
                    aboutEdit:Hide();saveAbout:Hide();captureProfessions:Hide()
                    profileNote:SetText("Member profile: shared snapshot when available; unavailable details are not invented.")
                end
            else
                detail:SetText("Character no longer found in the current guild roster.")
            end
        else
            detail:SetText("")
            searchBox:Show();filterButton:Show();rosterHeader:Show();G.rosterWheel:Show();if rosterColumns then for _,c in ipairs(rosterColumns) do c:Show() end end;if rosterSearchLabel then rosterSearchLabel:Show() end
            filterButton:SetText("Rank: "..rosterFilter)
            local term=string.lower(searchBox:GetText() or "")
            filteredMembers={}
            for _,m in ipairs(roster.members or {}) do
                local rank=m.rank or ""
                local rankOK=rosterFilter=="All" or (rosterFilter=="Officers" and IWL.Permissions and IWL.Permissions:IsOfficerIndex(m.index)) or (rosterFilter=="Members" and type(m.index)=="number" and m.index>=4) or rank==rosterFilter
                local match=term=="" or string.find(string.lower(m.name or ""),term,1,true) or string.find(string.lower(rank),term,1,true) or string.find(string.lower(m.class or ""),term,1,true)
                if rankOK and match then filteredMembers[#filteredMembers+1]=m end
            end
            local total=#filteredMembers
            local offset=math.max(0,math.min(G.scrollOffset or 0,math.max(0,total-12)))
            G.scrollOffset=offset
            G.position:SetText("Showing "..(total>0 and offset+1 or 0).."-"..math.min(total,offset+12).." of "..total)
            rosterHeader:SetText("")
            G.visible={}
            for i=1,12 do
                local m=filteredMembers[offset+i]
                if m then
                    G.visible[i]=m
                    local cells=rows[i].cells
                    cells.status:SetText(memberStatusText(m))
                    local r,g,b=memberStatusColor(m)
                    rows[i].statusDot:SetVertexColor(r,g,b,1)
                    rows[i].statusDot:Show()
                    cells.status:SetTextColor(r,g,b)
                    cells.name:SetText(m.name or "?")
                    cells.name:SetTextColor(1,.84,.53)
                    cells.level:SetText(tostring(m.level or "—"))
                    cells.level:SetTextColor(.94,.84,.67)
                    cells.class:SetText(m.class or "?")
                    cells.class:SetTextColor(.91,.78,.54)
                    cells.rank:SetText(m.rank or "?")
                    cells.rank:SetTextColor(1,.78,.32)
                    local presence=IWL.GuildPresence and IWL.GuildPresence:Status(m.name,m.online) or "Unknown"
                    cells.addon:SetText(presence)
                    cells.addon:SetTextColor(presence:sub(1,1)=="v" and .35 or .70,presence:sub(1,1)=="v" and .91 or .70,.44)
                    rows[i]:Show()
                end
            end
            if offset>0 then G.prev:Show() end
            if offset+12<total then G.next:Show() end
            G.refresh:Show()
            if IWL.GuildPresence then IWL.GuildPresence:Query() end
        end
    elseif active=="Officer" then
        heading:SetText("Officer Operations")
        detail:SetText("Manage official loot sessions, Loot Council, rolls and guild-wide award history.\n\nPersonal item pity and recent awards remain available to all members on their Dashboard.")
        if isOfficer then G.history:Show() end;if IWL.Permissions:Can("loot_manage") then G.loot:Show() end
    elseif active=="PvP" then
        heading:SetText("Guild PvP Rankings")
        detail:SetText("Separate World PvP, Battlegrounds and confirmed Guild PvP Events, plus combined overview.\n\nPvP stats are local until a verified synchronization method is available.\n\nUse the button below to open the PvP leaderboard.")
        G.pvp:Show()
    elseif active=="Games" then
        heading:SetText("Guild Games & Leaderboards")
        detail:SetText("Iron Wolves Arcade: Gem Blast, Iron Mines, and Wolf Solitaire.\n\nGem Blast has a separate guild high-score leaderboard; Iron Mines and Wolf Solitaire retain personal records.")
        if IWL.Games then IWL.Games:Init() end
        if G.gameButtons then for _,b in ipairs(G.gameButtons) do b:Show() end end
        G.gamesLeaderboard:Show()
    elseif active=="Events" then
        heading:SetText("");detail:SetText("")
        if IWL.GuildCalendar then IWL.GuildCalendar:Show() end
    elseif active=="Requests" then
        heading:SetText("");detail:SetText("")
        if IWL.RequestsUI then IWL.RequestsUI:Show() end
    elseif active=="Teams" then
        heading:SetText("Guilds of WoW — Teams")
        detail:SetText("View official guild teams and their membership from the imported Guilds of WoW export.\n\nThis beta includes a dated export snapshot, not automatic live synchronization.")
        G.gowTeams:Show()
    else
        heading:SetText("Settings")
        detail:SetText("Search and browse settings by category. Changes are saved automatically.")
        local query=(settingsSearch:GetText() or ""):lower()
        local function matches(category,...)
            if settingsCategory~="All" and settingsCategory~=category then return false end
            if query=="" then return true end
            for i=1,select("#",...) do
                if tostring(select(i,...)):lower():find(query,1,true) then return true end
            end
            return category:lower():find(query,1,true)~=nil
        end
        settingsSearchLabel:Show();settingsSearch:Show()
        for i,b in ipairs(settingsCategoryButtons) do
            b:SetText((settingsCategory==settingsCategories[i] and "[ " or "")..settingsCategories[i]..(settingsCategory==settingsCategories[i] and " ]" or ""))
            b:Show()
        end
        local settings=IWL.Profiles and IWL.Profiles:Settings() or {}
        local auto=matches("Professions","automatic profession updates","hourly","refresh","capture")
        local share=matches("Professions","share profession information","privacy","guild","synchronization")
        if auto or share then settingsHeadings.professions:Show() end
        if auto then
            professionAutoToggle:SetText("Auto-update professions: "..(settings.autoProfessionRefresh and "ON" or "OFF"))
            professionAutoToggle:Show();settingsDescription.auto:Show()
        end
        if share then
            professionShareToggle:SetText("Share professions: "..(settings.shareProfessions and "ON" or "OFF"))
            professionShareToggle:Show();settingsDescription.share:Show()
        end
        local windowVisible=matches("Window","window priority","layer","focus","raise","on top","click")
        if windowVisible then
            settingsHeadings.window:Show()
            priorityButton:SetText("Window priority: "..((IronWolvesGuildDB and IronWolvesGuildDB.windowPriority) or "HIGH"))
            raiseButton:SetText("Raise on click: "..((not IronWolvesGuildDB or IronWolvesGuildDB.raiseOnClick~=false) and "ON" or "OFF"))
            priorityButton:Show();raiseButton:Show();priorityHelp:Show();raiseHelp:Show()
        end
        local bag=matches("Minimap & Interface","minimap bag","buttons","tray")
        local opacity=matches("Minimap & Interface","tray opacity","transparency","background","slider")
        if bag or opacity then settingsHeadings.minimap:Show() end
        if bag then
            bagToggle:SetText('Minimap Bag: '..((IronWolvesGuildDB and IronWolvesGuildDB.minimapBagEnabled) and 'ON' or 'OFF'))
            bagToggle:Show();settingsDescription.bag:Show()
        end
        if opacity then
            local alpha=IWL.MinimapBag and IWL.MinimapBag:GetOpacity() or 0.22
            G.bagSlider:SetValue(math.floor(alpha*20+0.5)*5)
            G.bagSlider:Show();G.bagSliderLabel:Show();settingsDescription.opacity:Show()
        end
    end
end
function G:Show()
    if not IWL:RequireIronWolves() then return end
    self:Create()
    if IronWolvesPvPFrame then IronWolvesPvPFrame:Hide() end
    frame:Show();if IWL.WindowFocus then IWL.WindowFocus:Register(frame);IWL.WindowFocus:Raise(frame) end;IWL.GuildRoster:Request();if IWL.GuildRequests then IWL.GuildRequests:RequestSync() end;self:Refresh()
end
function G:Toggle()
    if not IWL:RequireIronWolves() then return end
    self:Create();if frame:IsShown() then frame:Hide() else self:Show() end
end

function G:OpenPage(name) self:Create(); active=name; selected=nil; self:Show() end
