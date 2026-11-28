local ADDON, IWL = ...
local Q = {}
IWL.GearQuality = Q
-- Explicit colors: client forks do not always expose ITEM_QUALITY_COLORS.
local COLORS = {
 [0]={.62,.62,.62}, [1]={1,1,1}, [2]={.12,1,0},
 [3]={0,.44,.87}, [4]={.64,.21,.93}, [5]={1,.5,0},
 [6]={.9,.8,.5}, [7]={.9,.8,.5}, [8]={.9,.8,.5},
}
function Q:Resolve(unit, slotID, link, cachedQuality)
 local quality
 if unit and GetInventoryItemQuality then
  local ok, value=pcall(GetInventoryItemQuality,unit,slotID)
  if ok and type(value)=="number" then quality=value end
 end
 if quality==nil and link and GetItemInfo then
  local ok,_,_,value=pcall(GetItemInfo,link)
  if ok and type(value)=="number" then quality=value end
 end
 if quality==nil and type(cachedQuality)=="number" then quality=cachedQuality end
 if quality~=nil and COLORS[quality] then
  local c=COLORS[quality];return c[1],c[2],c[3],quality
 end
 if link then
  local r,g,b=link:match("|c[fF][fF](%x%x)(%x%x)(%x%x)")
  if r then return tonumber(r,16)/255,tonumber(g,16)/255,tonumber(b,16)/255,nil end
 end
 return .35,.25,.12,nil
end
function Q:Paint(slot,unit,link,cachedQuality)
 local r,g,b,quality=self:Resolve(unit,slot.id,link,cachedQuality)
 slot.label:SetTextColor(r,g,b)
 for _,edge in ipairs(slot.edge) do edge:SetVertexColor(r,g,b,1) end
 return quality
end
