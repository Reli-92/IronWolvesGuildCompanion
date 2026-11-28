local _, IWL = ...
local T={high={},normal={},pending={},sent=0,failed=0,dropped=0,retried=0}
IWL.Transport=T
function T:Send(prefix,msg,channel,target,urgent)
 if not IWL:IsIronWolvesMember() or type(msg)~='string' or #msg>255 then self.dropped=self.dropped+1;return false end
 channel=channel or 'GUILD'
 local key=table.concat({prefix,msg,channel,target or ''},'\001')
 if self.pending[key] then return true end
 if #self.high+#self.normal>=2000 then self.dropped=self.dropped+1;return false end
 local q=urgent and self.high or self.normal
 q[#q+1]={prefix,msg,channel,target,key=key,attempt=0,at=time()};self.pending[key]=true
 return true
end
function T:Tick()
 local q=#self.high>0 and self.high or self.normal
 local m=table.remove(q,1);if not m then return end
 if not IWL:IsIronWolvesMember() or time()-m.at>600 then self.pending[m.key]=nil;self.dropped=self.dropped+1;return end
 local fn=(C_ChatInfo and C_ChatInfo.SendAddonMessage) or SendAddonMessage
 local ok,result=false,nil
 if fn then ok,result=pcall(fn,m[1],m[2],m[3],m[4]) end
 if ok and (result==nil or result==true or result==0) then self.sent=self.sent+1;self.pending[m.key]=nil
 elseif m.attempt<1 then m.attempt=m.attempt+1;self.retried=self.retried+1;q[#q+1]=m
 else self.failed=self.failed+1;self.pending[m.key]=nil end
end
local f=CreateFrame('Frame');local elapsed=0
f:SetScript('OnUpdate',function(_,dt) elapsed=elapsed+dt;if elapsed>=0.25 then elapsed=0;T:Tick() end end)
