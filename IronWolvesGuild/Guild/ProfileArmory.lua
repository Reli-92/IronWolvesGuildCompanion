local ADDON, IWL = ...
local P = {}
IWL.ProfileArmory = P
local root, model, status, slots
local EQUIP = {{1,"Head"},{3,"Shoulder"},{5,"Chest"},{10,"Hands"},{7,"Legs"},{8,"Feet"},{16,"Main Hand"},{17,"Off Hand"}}
local function shade(parent)
 local t=parent:CreateTexture(nil,"BACKGROUND");t:SetAllPoints();t:SetTexture("Interface\\Buttons\\WHITE8X8");t:SetVertexColor(.055,.045,.03,.95)
end
function P:Create(parent)
 if root then return root end
 root=CreateFrame("Frame",nil,parent);root:SetPoint("TOPRIGHT",-12,-44);root:SetSize(555,410);shade(root)
 local heading=root:CreateFontString(nil,"OVERLAY","GameFontNormal");heading:SetPoint("TOPLEFT",12,-10);heading:SetText("CHARACTER ARMORY")
 local holder=CreateFrame("Frame",nil,root);holder:SetPoint("TOPLEFT",14,-40);holder:SetSize(270,315);shade(holder)
 local ok,m=pcall(CreateFrame,"PlayerModel",nil,holder)
 if ok and m then model=m;model:SetAllPoints(holder);model:EnableMouse(true)
  model:SetScript("OnMouseDown",function(self,button) if button=="LeftButton" then self.rotating=true;self.lastX=GetCursorPosition() end end)
  model:SetScript("OnMouseUp",function(self)self.rotating=false end)
  model:SetScript("OnUpdate",function(self)if self.rotating and self.SetFacing then local x=GetCursorPosition();self.angle=(self.angle or 0)+(x-(self.lastX or x))*.01;self.lastX=x;self:SetFacing(self.angle) end end)
 end
 status=root:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall");status:SetPoint("BOTTOMLEFT",14,12);status:SetWidth(530);status:SetJustifyH("LEFT")
 slots={}
 for i,entry in ipairs(EQUIP) do
  local b=CreateFrame("Button",nil,root);b:SetSize(240,36);b:SetPoint("TOPLEFT",298,-38-(i-1)*39);shade(b)
  local edge={}
  for _,side in ipairs({"TOP","BOTTOM","LEFT","RIGHT"}) do
   local t=b:CreateTexture(nil,"OVERLAY");t:SetTexture("Interface\\Buttons\\WHITE8X8")
   if side=="TOP" then t:SetPoint("TOPLEFT");t:SetPoint("TOPRIGHT");t:SetHeight(2)
   elseif side=="BOTTOM" then t:SetPoint("BOTTOMLEFT");t:SetPoint("BOTTOMRIGHT");t:SetHeight(2)
   elseif side=="LEFT" then t:SetPoint("TOPLEFT");t:SetPoint("BOTTOMLEFT");t:SetWidth(2)
   else t:SetPoint("TOPRIGHT");t:SetPoint("BOTTOMRIGHT");t:SetWidth(2) end
   edge[#edge+1]=t
  end
  local icon=b:CreateTexture(nil,"ARTWORK");icon:SetSize(31,31);icon:SetPoint("LEFT",4,0)
  local label=b:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall");label:SetPoint("LEFT",icon,"RIGHT",8,0);label:SetWidth(180);label:SetJustifyH("LEFT");label:SetText(entry[2])
  b:SetScript("OnEnter",function(self)if self.link and GameTooltip then GameTooltip:SetOwner(self,"ANCHOR_RIGHT");GameTooltip:SetHyperlink(self.link);GameTooltip:Show() end end)
  b:SetScript("OnLeave",function()if GameTooltip then GameTooltip:Hide() end end)
  slots[#slots+1]={id=entry[1],button=b,icon=icon,label=label,edge=edge,name=entry[2]}
 end
 root:Hide();return root
end
function P:Show(name)
 if not root then return end
 root:Show()
 local unit=nil
 for _,u in ipairs({"player","target","mouseover","focus"}) do
  if UnitExists and UnitExists(u) and UnitName and IWL.Norm and ((u=="player" and IWL:IsOwnRosterCharacter(name)) or IWL:Norm(UnitName(u))==IWL:Norm(name)) then unit=u;break end
 end
 if model then
  model:Show()
  local ok=unit and model.SetUnit and pcall(model.SetUnit,model,unit)
  if not ok then model:Hide() end
 end
 status:SetText(unit and "Live equipment (available items only)  |  Drag model to rotate" or "3D model requires a nearby character. Equipment may use a dated guild-shared snapshot.")
 for _,slot in ipairs(slots) do
  local own=IWL:IsOwnRosterCharacter(name)
  local snapshot=(own and IWL.Profiles and IWL.Profiles:Own()) or (IWL.ProfileSync and IWL.ProfileSync:Get(name))
  local saved= snapshot and snapshot.equipment and snapshot.equipment[slot.id]
  local link=(unit and GetInventoryItemLink and GetInventoryItemLink(unit,slot.id)) or (saved and saved.link)
  local texture=(unit and GetInventoryItemTexture and GetInventoryItemTexture(unit,slot.id)) or (saved and saved.icon)
  slot.button.link=link;slot.icon:SetTexture(texture or "Interface\\Icons\\INV_Misc_QuestionMark")
  IWL.GearQuality:Paint(slot,unit,link,saved and saved.quality)
  slot.label:SetText(slot.name)
 end
end
