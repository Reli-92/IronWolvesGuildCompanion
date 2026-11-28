local ADDON, IWL = ...
local C = {}; IWL.GuildCalendar = C
local panel, title, monthText, statusText, detail, selectedText, prev, nextB, todayB, refreshB, gowB, blizzB
local cells, bars, overflowLabels = {}, {}, {}
local month, year, selectedDay, selectedEvent
local showGoW, showBlizzard = true, true
local ready, lastRequest, lastLoaded = false, -9999, nil
local status = "Blizzard calendar not loaded"
local blizzardEvents = {}
local months={"January","February","March","April","May","June","July","August","September","October","November","December"}
local weekdays={"SUN","MON","TUE","WED","THU","FRI","SAT"}
local function font(parent,style)
 local f=parent:CreateFontString(nil,"OVERLAY",style or "GameFontHighlightSmall");f:SetJustifyH("LEFT");return f
end
local function button(parent,label,w,action)
 local b=CreateFrame("Button",nil,parent,"UIPanelButtonTemplate");b:SetSize(w,23);b:SetText(label);b:SetScript("OnClick",action);return b
end
local function apiReady()
 return type(C_Calendar)=="table" and type(C_Calendar.OpenCalendar)=="function" and type(C_Calendar.GetMonthInfo)=="function" and type(C_Calendar.GetNumDayEvents)=="function" and type(C_Calendar.GetDayEvent)=="function"
end
local function request(force)
 if not apiReady() then status="Blizzard calendar API unavailable";return end
 if not force and GetTime()-lastRequest<60 then return end
 -- Respect the same one-minute guard even on manual refresh.
 if GetTime()-lastRequest<60 then status="Refresh available shortly";return end
 lastRequest=GetTime()
 local ok=pcall(C_Calendar.OpenCalendar)
 -- Some Forever clients populate month data without firing CALENDAR_UPDATE_EVENT_LIST.
 -- Read the current month after the request instead of depending on that event alone.
 if ok and type(C_Calendar.GetMonthInfo)=="function" then
  local infoOK, info=pcall(C_Calendar.GetMonthInfo,0)
  if infoOK and type(info)=="table" and info.year and info.month then
   ready=true
  end
 end
 status=ok and (ready and "Blizzard calendar available" or "Waiting for Blizzard calendar") or "Blizzard calendar request failed"
 if ok and C_Timer and C_Timer.After then
  C_Timer.After(2,function()
   if not apiReady() then return end
   local infoOK,info=pcall(C_Calendar.GetMonthInfo,0)
   if infoOK and type(info)=="table" and info.year and info.month then
    ready=true;lastLoaded=date("%H:%M");status="Blizzard calendar available"
    if panel and panel:IsShown() then C:Refresh() end
   end
  end)
 end
end
local function monthDays(y,m) return tonumber(date("%d",time({year=y,month=m+1,day=0,hour=12}))) or 30 end
local function normalize(s)
 s=(s or ""):lower():gsub("%s*%-?gow[%-%s]*%d+",""):gsub("[^%w]","")
 return s
end
local function gowId(s) return tonumber((s or ""):lower():match("gow[%-%s]*(%d+)")) end
local function readMonth(y,m)
 local out={}
 if not ready or not apiReady() then return out end
 local ok,base=pcall(C_Calendar.GetMonthInfo,0)
 if not ok or type(base)~="table" or not base.year or not base.month then return out end
 local offset=(y*12+m)-(base.year*12+base.month)
 local success,info=pcall(C_Calendar.GetMonthInfo,offset)
 if not success or type(info)~="table" then return out end
 for d=1,math.min(monthDays(y,m),tonumber(info.numDays) or 0) do
  local countOK,count=pcall(C_Calendar.GetNumDayEvents,offset,d)
  for idx=1,math.min(100,countOK and (tonumber(count) or 0) or 0) do
   local eventOK,ev=pcall(C_Calendar.GetDayEvent,offset,d,idx)
   if eventOK and type(ev)=="table" and type(ev.title)=="string" then
    local t=type(ev.startTime)=="table" and ev.startTime or {}
    local hour=tonumber(t.hour)
    local clock=hour and string.format("%02d:%02d",hour,tonumber(t.minute) or 0) or ""
    out[#out+1]={year=y,month=m,day=d,title=ev.title,hourText=clock,source="Blizzard",calendarType=ev.calendarType,index=idx,description=""}
   end
  end
 end
 return out
end
local listener=CreateFrame("Frame")
listener:RegisterEvent("CALENDAR_UPDATE_EVENT_LIST")
listener:SetScript("OnEvent",function()
 ready=true;lastLoaded=date("%H:%M");status="Blizzard calendar loaded"
 if panel and panel:IsShown() then C:Refresh() end
end)
local function getEvents()
 local out={}
 if showGoW and IWL.GoWEventsSnapshot then
  for _,e in ipairs(IWL.GoWEventsSnapshot.events or {}) do
   if e.guild=="Iron Wolves" and tonumber(e.year)==year and tonumber(e.month)==month then
    out[#out+1]={day=tonumber(e.day),lastDay=tonumber(e.day),title=e.title or "Guild event",hourText=e.hourText or "",description=e.description or "",durationText=e.durationText,source="Guilds of WoW",id=tonumber(e.id),category="guild"}
   end
  end
 end
 if showBlizzard then
  for _,e in ipairs(readMonth(year,month)) do
   local match=nil
   for _,g in ipairs(out) do
    if g.day==e.day and g.source=="Guilds of WoW" and
      ((g.id and gowId(e.title)==g.id) or (normalize(g.title)==normalize(e.title) and g.hourText==e.hourText)) then match=g;break end
   end
   if match then match.source="Guilds of WoW + Blizzard";match.linked=true
   else
    local name=e.title:gsub("%-GoW[%-%s]*%d+","")
    local category=(name:lower():find("call to arms",1,true) or name:lower():find("battleground",1,true)) and "pvp" or "world"
    out[#out+1]={day=e.day,lastDay=e.day,title=name,hourText=e.hourText,source="Blizzard",category=category,calendarType=e.calendarType}
   end
  end
 end
 -- The Blizzard calendar returns a day-entry for every day of long-running events.
 -- Collapse consecutive entries with identical title, category and time into one span.
 table.sort(out,function(a,b)if a.day~=b.day then return a.day<b.day end;return (a.title or "")<(b.title or "") end)
 local merged={}
 for _,e in ipairs(out) do
  local prevMatch=nil
  if e.source=="Blizzard" then
   for _,old in ipairs(merged) do
    if old.source=="Blizzard" and old.lastDay==e.day-1 and normalize(old.title)==normalize(e.title) and old.hourText==e.hourText then prevMatch=old;break end
   end
  end
  if prevMatch then prevMatch.lastDay=e.day else merged[#merged+1]=e end
 end
 return merged
end
local function color(e)
 if e.category=="guild" then return .67,.46,.14 end
 if e.category=="pvp" then return .17,.40,.67 end
 return .46,.29,.60
end
local function clearBars()
 for _,b in ipairs(bars) do b:Hide();b:SetParent(panel) end
end
local function barFor(i)
 if bars[i] then return bars[i] end
 local b=CreateFrame("Button",nil,panel)
 local t=b:CreateTexture(nil,"BACKGROUND");t:SetAllPoints();t:SetTexture("Interface\\Buttons\\WHITE8X8");b.bg=t
 local label=font(b,"GameFontHighlightSmall");label:SetPoint("LEFT",4,0);label:SetPoint("RIGHT",-3,0);label:SetJustifyV("MIDDLE");label:SetWordWrap(false);b.label=label
 b:SetScript("OnClick",function(self)selectedDay=self.event.day;selectedEvent=self.event;C:Refresh()end)
 bars[i]=b;return b
end
function C:Create(parent)
 if panel then return end
 panel=CreateFrame("Frame",nil,parent);panel:SetPoint("TOPLEFT",5,-8);panel:SetPoint("BOTTOMRIGHT",-5,7)
 title=font(panel,"GameFontNormalLarge");title:SetPoint("TOP",0,-2);title:SetText("IRON WOLVES GUILD CALENDAR");title:SetTextColor(1,.77,.32)
 prev=button(panel,"<",34,function()month=month-1;if month<1 then month=12;year=year-1 end;selectedDay=nil;selectedEvent=nil;C:Refresh()end)
 prev:SetPoint("TOPLEFT",12,-40)
 monthText=font(panel,"GameFontNormalLarge");monthText:SetPoint("LEFT",prev,"RIGHT",12,0);monthText:SetWidth(200)
 nextB=button(panel,">",34,function()month=month+1;if month>12 then month=1;year=year+1 end;selectedDay=nil;selectedEvent=nil;C:Refresh()end)
 nextB:SetPoint("LEFT",monthText,"RIGHT",0,0)
 todayB=button(panel,"Today",68,function()local n=date("*t");month=n.month;year=n.year;selectedDay=n.day;selectedEvent=nil;C:Refresh()end)
 todayB:SetPoint("LEFT",nextB,"RIGHT",7,0)
 refreshB=button(panel,"Refresh Calendar",125,function()request(true);C:Refresh()end);refreshB:SetPoint("TOPRIGHT",-12,-40)
 blizzB=button(panel,"Blizzard: ON",114,function()showBlizzard=not showBlizzard;if showBlizzard then request() end;C:Refresh()end);blizzB:SetPoint("RIGHT",refreshB,"LEFT",-7,0)
 gowB=button(panel,"GoW: ON",96,function()showGoW=not showGoW;C:Refresh()end);gowB:SetPoint("RIGHT",blizzB,"LEFT",-7,0)
 statusText=font(panel,"GameFontHighlightSmall");statusText:SetPoint("TOPLEFT",12,-70);statusText:SetWidth(1020)
 cells={}
 for i=1,42 do
  local b=CreateFrame("Button",nil,panel)
  local bg=b:CreateTexture(nil,"BACKGROUND");bg:SetAllPoints();bg:SetTexture("Interface\\Buttons\\WHITE8X8");b.bg=bg
  local d=font(b,"GameFontNormalSmall");d:SetPoint("TOPLEFT",6,-4);b.dayLabel=d
  b:SetScript("OnClick",function(self)if self.day then selectedDay=self.day;selectedEvent=nil;C:Refresh()end end)
  cells[i]=b
 end
 for i=1,7 do local f=font(panel,"GameFontNormalSmall");f:SetWidth(140);f:SetJustifyH("CENTER");f:SetText(weekdays[i]);f:SetTextColor(1,.77,.35);cells[i].weekday=f end
 selectedText=font(panel,"GameFontNormal");selectedText:SetPoint("BOTTOMLEFT",12,103);selectedText:SetWidth(1020)
 detail=font(panel,"GameFontHighlightSmall");detail:SetPoint("TOPLEFT",selectedText,"BOTTOMLEFT",0,-7);detail:SetWidth(1015);detail:SetHeight(86);detail:SetJustifyV("TOP")
 local n=date("*t");month=n.month;year=n.year;selectedDay=n.day
 panel:Hide()
end
function C:Refresh()
 if not panel then return end
 monthText:SetText(months[month].." "..year)
 gowB:SetText(showGoW and "GoW: ON" or "GoW: OFF");blizzB:SetText(showBlizzard and "Blizzard: ON" or "Blizzard: OFF")
 local snap=IWL.GoWEventsSnapshot
 local stamp=snap and snap.exportTime and date("%b %d %H:%M",snap.exportTime) or "unknown"
 statusText:SetText("GoW export: "..stamp.."   |   "..status..(lastLoaded and " ("..lastLoaded..")" or ""))
 local first=tonumber(date("%w",time({year=year,month=month,day=1,hour=12}))) or 0
 local total=monthDays(year,month)
 local width=math.max(750,panel:GetWidth()-24)
 local cellW=width/7
 local gridTop=-112
 local gridHeight=math.max(345,panel:GetHeight()-270)
 local weekCount=math.ceil((first+total)/7)
 local cellH=gridHeight/weekCount
 -- Reserve the date header and a bottom gutter in each week.
 -- Never allow event lanes to extend into the next week's dates.
 local barTop=25
 local barPitch=18
 local maxLanes=math.max(1,math.min(4,math.floor((cellH-barTop-5)/barPitch)))
 local events=getEvents()
 for i,b in ipairs(cells) do
  local col=(i-1)%7;local row=math.floor((i-1)/7)
  b:ClearAllPoints();b:SetPoint("TOPLEFT",panel,"TOPLEFT",12+col*cellW,gridTop-row*cellH);b:SetSize(cellW-2,cellH-2)
  local d=i-first
  if row<weekCount and d>=1 and d<=total then
   b.day=d;b:Show();b.dayLabel:SetText(d)
   if d==selectedDay then b.bg:SetVertexColor(.31,.23,.11,.96) else b.bg:SetVertexColor(.12,.10,.07,.96) end
  else b.day=nil;b:Hide();b.dayLabel:SetText("");b.bg:SetVertexColor(.055,.05,.04,.75) end
  if i<=7 then local f=b.weekday;f:ClearAllPoints();f:SetPoint("BOTTOM",b,"TOP",0,5);f:SetWidth(cellW-2) end
 end
 clearBars()
 for _,f in ipairs(overflowLabels) do f:Hide() end
 local used,barCount={},0
 local hiddenByDay={}
 local firstSlot=first+1
 for _,e in ipairs(events) do
  local start=firstSlot+e.day-1;local finish=firstSlot+e.lastDay-1
  for row=0,weekCount-1 do
   local rowStart=row*7+1;local rowEnd=rowStart+6
   if start<=rowEnd and finish>=rowStart then
    local a=math.max(start,rowStart);local z=math.min(finish,rowEnd)
    used[row]=used[row] or {}
    local lane=1
    while lane<=maxLanes do
     local overlap=false
     for _,range in ipairs(used[row][lane] or {}) do if a<=range[2] and z>=range[1] then overlap=true;break end end
     if not overlap then break end
     lane=lane+1
    end
    if lane<=maxLanes then
     used[row][lane]=used[row][lane] or {};table.insert(used[row][lane],{a,z})
     barCount=barCount+1;local b=barFor(barCount)
     local left=(a-rowStart)*cellW;local count=z-a+1
     b:ClearAllPoints();b:SetPoint("TOPLEFT",panel,"TOPLEFT",13+left,gridTop-row*cellH-barTop-(lane-1)*barPitch)
     b:SetSize(count*cellW-4,16)
     local r,g,bl=color(e);b.bg:SetVertexColor(r,g,bl,.95)
     b.label:SetText((a==start and e.hourText~="" and (e.hourText.." ") or "")..e.title)
     b.label:SetTextColor(1,.94,.79);b.event=e;b:Show()
    else
     -- Keep all events in the day-detail panel even when the grid is full.
     for slot=a,z do hiddenByDay[slot]=(hiddenByDay[slot] or 0)+1 end
    end
   end
  end
 end
 -- A small count in the date header indicates events omitted from the grid.
 -- It is deliberately placed above the event lanes, never over another bar.
 for slot,count in pairs(hiddenByDay) do
  local f=overflowLabels[slot]
  if not f then f=font(panel,"GameFontNormalSmall");overflowLabels[slot]=f end
  f:ClearAllPoints();f:SetPoint("TOPRIGHT",cells[slot],"TOPRIGHT",-5,-4)
  f:SetText("+"..count);f:SetTextColor(1,.78,.36);f:Show()
 end
 if selectedDay and selectedDay<=total then
  selectedText:SetText(months[month].." "..selectedDay..", "..year)
  local lines={}
  for _,e in ipairs(events) do
   if selectedDay>=e.day and selectedDay<=e.lastDay then
    lines[#lines+1]=(e.hourText~="" and (e.hourText.."  ") or "")..e.title.."  ["..e.source.."]"
    if e.description and e.description~="" then lines[#lines+1]=e.description end
    if e.durationText then lines[#lines+1]="Duration: "..e.durationText end
   end
  end
  detail:SetText(#lines>0 and table.concat(lines,"\n") or "No events for this date.")
 else selectedText:SetText("Select a date");detail:SetText("") end
end
function C:Show() if panel then panel:Show();if showBlizzard then request() end;self:Refresh() end end
function C:Hide() if panel then panel:Hide() end end
