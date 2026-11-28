local ADDON, IWL = ...
local A = {}
IWL.Armory = A
local root, model, modelStatus, slots = nil, nil, nil, {}
local SLOT_DEFS = {
 {"Head",1,0,0},{"Neck",2,0,1},{"Shoulder",3,0,2},{"Back",15,0,3},
 {"Chest",5,0,4},{"Wrist",9,0,5},{"Hands",10,0,6},{"Waist",6,0,7},
 {"Legs",7,1,0},{"Feet",8,1,1},{"Finger 1",11,1,2},{"Finger 2",12,1,3},
 {"Trinket 1",13,1,4},{"Trinket 2",14,1,5},{"Main Hand",16,1,6},
 {"Off Hand",17,1,7},{"Ranged",18,2,0}
}
local function solid(parent,r,g,b,a)
 local t=parent:CreateTexture(nil,"BACKGROUND");t:SetTexture("Interface\\Buttons\\WHITE8X8");t:SetAllPoints();t:SetVertexColor(r,g,b,a);return t
end
function A:Create(parent)
 if root then return root end
 root=CreateFrame("Frame",nil,parent)
 root:SetSize(460,555);root:SetPoint("TOPLEFT",5,-7)
 solid(root,.075,.058,.032,.96)
 local border=root:CreateTexture(nil,"BORDER");border:SetTexture("Interface\\Buttons\\WHITE8X8");border:SetHeight(2);border:SetPoint("TOPLEFT");border:SetPoint("TOPRIGHT");border:SetVertexColor(.77,.52,.16)
 local armoryContent=CreateFrame("Frame",nil,root);armoryContent:SetAllPoints()
 local modelArea=CreateFrame("Frame",nil,armoryContent);modelArea:SetPoint("TOPLEFT",115,-44);modelArea:SetSize(228,410)
 solid(modelArea,.035,.03,.025,.85)
 local ok,m=pcall(CreateFrame,"PlayerModel",nil,modelArea)
 if ok and m then
   model=m;model:SetAllPoints(modelArea)
   model:EnableMouse(true)
   model:SetScript("OnMouseDown",function(self,btn) if btn=="LeftButton" then self.dragging=true;self.lastX=GetCursorPosition() end end)
   model:SetScript("OnMouseUp",function(self)self.dragging=false end)
   model:SetScript("OnUpdate",function(self)
     if self.dragging and self.SetFacing and GetCursorPosition then
       local x=GetCursorPosition();local scale=UIParent:GetEffectiveScale() or 1
       self.facing=(self.facing or 0)+(x-(self.lastX or x))/scale*.012
       self.lastX=x;self:SetFacing(self.facing)
     end
   end)
 end
 modelStatus=root:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
 modelStatus:SetPoint("BOTTOM",modelArea,"BOTTOM",0,12);modelStatus:SetWidth(210)
 modelStatus:SetTextColor(.9,.7,.36)
 local function makeSlot(label,id,col,row)
   local b=CreateFrame("Button",nil,armoryContent)
   b:SetSize(col==2 and 72 or 105,43)
   if col==0 then b:SetPoint("TOPLEFT",8,-46-row*48)
   elseif col==1 then b:SetPoint("TOPRIGHT",-8,-46-row*48)
   else b:SetPoint("BOTTOM",root,"BOTTOM",0,12) end
   solid(b,.13,.10,.055,.96)
   local edge={}
   for _,side in ipairs({"TOP","BOTTOM","LEFT","RIGHT"}) do
      local t=b:CreateTexture(nil,"OVERLAY");t:SetTexture("Interface\\Buttons\\WHITE8X8")
      if side=="TOP" then t:SetPoint("TOPLEFT");t:SetPoint("TOPRIGHT");t:SetHeight(2)
      elseif side=="BOTTOM" then t:SetPoint("BOTTOMLEFT");t:SetPoint("BOTTOMRIGHT");t:SetHeight(2)
      elseif side=="LEFT" then t:SetPoint("TOPLEFT");t:SetPoint("BOTTOMLEFT");t:SetWidth(2)
      else t:SetPoint("TOPRIGHT");t:SetPoint("BOTTOMRIGHT");t:SetWidth(2) end
      edge[#edge+1]=t
   end
   local icon=b:CreateTexture(nil,"ARTWORK");icon:SetSize(31,31);icon:SetPoint("LEFT",4,0);icon:SetTexture("Interface\\Icons\\INV_Misc_QuestionMark")
   local text=b:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall");text:SetPoint("LEFT",icon,"RIGHT",4,0);text:SetWidth(col==2 and 30 or 61);text:SetJustifyH("LEFT");text:SetText(label);text:SetTextColor(.9,.75,.49)
   b:SetScript("OnEnter",function(self)
      if self.link and GameTooltip then GameTooltip:SetOwner(self,"ANCHOR_RIGHT");GameTooltip:SetHyperlink(self.link);GameTooltip:Show() end
   end)
   b:SetScript("OnLeave",function() if GameTooltip then GameTooltip:Hide() end end)
   slots[#slots+1]={button=b,icon=icon,label=text,edge=edge,id=id,name=label}
 end
 for _,v in ipairs(SLOT_DEFS) do makeSlot(v[1],v[2],v[3],v[4]) end
 local footer=armoryContent:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
 footer:SetPoint("BOTTOMLEFT",12,12);footer:SetWidth(430);footer:SetJustifyH("LEFT")
 footer:SetText("Hover for item details  |  Drag model to rotate")
 footer:SetTextColor(.77,.63,.38)
 root:Hide()
 return root
end
function A:Refresh()
 if not root then return end
 if model then
   local ok=false
   if model.SetUnit then ok=pcall(model.SetUnit,model,"player") end
   if ok then modelStatus:SetText("") else model:Hide();modelStatus:SetText("3D model unavailable in this client") end
 end
 for _,slot in ipairs(slots) do
   local link=GetInventoryItemLink and GetInventoryItemLink("player",slot.id) or nil
   slot.button.link=link
   local texture=GetInventoryItemTexture and GetInventoryItemTexture("player",slot.id) or nil
   slot.icon:SetTexture(texture or "Interface\\Icons\\INV_Misc_QuestionMark")
   slot.icon:SetDesaturated(not not (not texture))
   IWL.GearQuality:Paint(slot,"player",link,nil)
 end
end

