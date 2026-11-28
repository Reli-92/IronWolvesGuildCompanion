local ADDON,IWL=...
local R=IWL.GuildRequests
local U={};IWL.RequestsUI=U
local frame,items={},{}
local function btn(parent,text,x,y,w,fn)
 local b=CreateFrame("Button",nil,parent,"UIPanelButtonTemplate")
 b:SetSize(w,24);b:SetPoint("TOPLEFT",x,y);b:SetText(text);b:SetScript("OnClick",fn);return b
end
local function label(parent,text,x,y,w)
 local f=parent:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
 f:SetPoint("TOPLEFT",x,y);f:SetWidth(w);f:SetJustifyH("LEFT");f:SetText(text);return f
end
local function edit(parent,x,y,w,h,multi)
 local e=CreateFrame("EditBox",nil,parent,"InputBoxTemplate")
 e:SetSize(w,h);e:SetPoint("TOPLEFT",x,y);e:SetAutoFocus(false);e:EnableKeyboard(true)
 if e.SetPropagateKeyboardInput then e:SetPropagateKeyboardInput(false) end
 e:SetScript("OnEnterPressed",function(self)self:ClearFocus()end)
 e:SetScript("OnEscapePressed",function(self)self:ClearFocus()end)
 return e
end
function U:Create(parent)
 if self.frame then return end
 local f=CreateFrame("Frame",nil,parent);f:SetAllPoints(parent);f:Hide();self.frame=f
 label(f,"GUILD REQUESTS",400,-6,240)
 label(f,"Ask guildmates for help. Requests sync with online Iron Wolves members running Companion.",12,-35,970)
 self.status=label(f,"",12,-62,940)
 self.category=1
 self.cat=btn(f,"Category: Dungeons  [v]",12,-90,250,function()
  if U.categoryMenu then
   if U.categoryMenu:IsShown() then U.categoryMenu:Hide() else U.categoryMenu:Show() end
  end
 end)
 -- An anchored dropdown avoids relying on differing UIDropDownMenu APIs.
 local menu=CreateFrame("Frame",nil,f)
 menu:SetSize(300,#R.categories*26+10)
 menu:SetPoint("TOPLEFT",self.cat,"BOTTOMLEFT",0,-2)
 menu:SetFrameStrata("DIALOG")
 menu:SetFrameLevel(f:GetFrameLevel()+20)
 local bg=menu:CreateTexture(nil,"BACKGROUND")
 bg:SetAllPoints();bg:SetTexture("Interface\\Buttons\\WHITE8X8");bg:SetVertexColor(.09,.07,.035,.98)
 for i,name in ipairs(R.categories) do
  local choice=btn(menu,name,5,-5-(i-1)*26,290,function()
   U.category=i
   U.cat:SetText("Category: "..name.."  [v]")
   menu:Hide()
  end)
  choice:SetHeight(24)
 end
 menu:Hide()
 self.categoryMenu=menu
 label(f,"Title",12,-125,80);self.title=edit(f,70,-121,430,22)
 label(f,"Details",12,-160,80);self.description=edit(f,70,-156,630,22)
 btn(f,"Create Request",715,-155,165,function()
  local ok,err=R:Create(U.category,U.title:GetText(),U.description:GetText())
  U.status:SetText(ok and "Request created and broadcast to online guildmates." or (err or "Unable to create"))
  if ok then U.title:SetText("");U.description:SetText("") end
  U:Refresh()
 end)
 btn(f,"Sync Requests",890,-155,130,function()R:RequestSync();U.status:SetText("Requested guild sync from online Companion users.")end)
 label(f,"REQUEST BOARD",12,-205,300)
 self.filter="All"
 self.filterBtn=btn(f,"Status: All",765,-202,160,function()
  local choices={"All","OPEN","CLAIMED","COMPLETED"};local i=1
  for j,v in ipairs(choices) do if v==U.filter then i=j;break end end
  U.filter=choices[i%#choices+1];U.filterBtn:SetText("Status: "..U.filter);U.page=1;U:Refresh()
 end)
 self.page=1
 for i=1,7 do
  local row=CreateFrame("Frame",nil,f);row:SetPoint("TOPLEFT",12,-235-(i-1)*48);row:SetSize(1005,45)
  local bg=row:CreateTexture(nil,"BACKGROUND");bg:SetAllPoints();bg:SetTexture("Interface\\Buttons\\WHITE8X8");bg:SetVertexColor(.13,.095,.04,i%2==0 and .75 or .95)
  row.text=label(row,"",8,-5,800)
  row.action=btn(row,"Volunteer",820,-9,125,function()if row.request then R:Act(row.request.id,row.actionName);U:Refresh()end end)
  items[i]=row
 end
 self.pager=label(f,"",450,-586,250)
 btn(f,"Previous",12,-582,110,function()U.page=math.max(1,U.page-1);U:Refresh()end)
 btn(f,"Next",875,-582,110,function()U.page=U.page+1;U:Refresh()end)
 R.onChange=function()if U.frame and U.frame:IsShown() then U:Refresh() end end
end
function U:Refresh()
 if not self.frame or not self.frame:IsShown() then return end
 local list={};for _,r in ipairs(R:List()) do if self.filter=="All" or self.filter==r.status then list[#list+1]=r end end
 local pages=math.max(1,math.ceil(#list/7));self.page=math.min(self.page,pages)
 self.pager:SetText(("Page %d / %d  |  %d requests"):format(self.page,pages,#list))
 local me=IWL:Norm(UnitName("player"))
 for i,row in ipairs(items) do
  local r=list[(self.page-1)*7+i];row.request=r
  if not r then row:Hide() else
   row:Show()
   local category=R.categories[r.category] or "Other"
   row.text:SetText(("|cffffcf73%s|r  [%s]  %s  |  %s\n%s%s"):format(r.title,r.status,category,r.owner,r.description,(r.volunteer~="" and ("  |  Helping: "..r.volunteer) or "")))
   local owner=IWL:Norm(r.owner)==me
   if r.status=="OPEN" then row.actionName="CLAIM";row.action:SetText("Volunteer");row.action:Show()
   elseif r.status=="CLAIMED" and owner then row.actionName="COMPLETE";row.action:SetText("Complete");row.action:Show()
   elseif r.status=="CLAIMED" and IWL:Norm(r.volunteer)==me then row.actionName="UNCLAIM";row.action:SetText("Withdraw");row.action:Show()
   elseif r.status=="COMPLETED" and owner then row.actionName="REOPEN";row.action:SetText("Reopen");row.action:Show()
   else row.action:Hide() end
  end
 end
end
function U:Show()if not self.frame then return end;self.frame:Show();self:Refresh()end
function U:Hide()if self.categoryMenu then self.categoryMenu:Hide() end;if self.frame then self.frame:Hide()end end
