local _, M = ...
M.defaults = {size=15, width=392, height=504, opacity=.96, suggest=true,
    history=true, alts=true, mini=true, angle=220, review=true, threshold=100,
    text={.96,.97,1}, accent={1,.8,.35}, online={.32,.94,.64}, offline={.69,.73,.8}}
local lower = strlower or string.lower
function M.clean(s)
    if (issecretvalue and issecretvalue(s)) or type(s)~="string" then return "" end
    return (s:gsub("[%c|]"," "):gsub("%s+"," "):match("^%s*(.-)%s*$"))
end
function M.name(s, surname)
    s=M.clean(s)
    surname=M.clean(surname)
    if not s:find("[ %-]") and surname~="" then s=s.." "..surname end
    local first,last=s:match("^([^ %-]+)[ %-]([^ %-]+)$")
    if not first or #s>77 or s:find("[%d:;@#/\\,]") then return end
    return NameUtil.GetFullNameWithoutRealm(first,last)
end
function M.key(s)
    return (lower(M.clean(s)):gsub("%-"," "))
end
function M.isSelf(name)
    return M.me ~= nil and M.key(name) == M.key(M.me)
end
function M.unit(unit)
    if not unit or not UnitIsPlayer(unit) then return end
    if NameUtil.GetUnmodifiedUnitFullName then
        local name = M.name(NameUtil.GetUnmodifiedUnitFullName(unit))
        if name then return name end
    end
    return M.name(UnitName(unit))
end
function M.init()
    TidyMailDB=TidyMailDB or {}
    local region=GetCurrentRegion()
    TidyMailDB[region]=TidyMailDB[region] or {people={},sent={},settings={},fold={}}
    M.db=TidyMailDB[region]
    M.opt=M.db.settings
    for k,v in pairs(M.defaults) do if M.opt[k]==nil then M.opt[k]=v end end
    M.me=M.unit("player")
    M.friendStatus, M.guildStatus = {}, {}
    if M.me and M.opt.alts then
        local k=M.key(M.me)
        local p=M.db.people[k] or {name=M.me,group="My Characters",added=time()}
        p.alt,p.known,p.faction,p.class,p.level=true,true,UnitFactionGroup("player"),select(2,UnitClass("player")),UnitLevel("player")
        M.db.people[k]=p
    end
end
function M.save(p,old)
    local n=M.name(p.name)
    if not n then return false,"Use both first and last name." end
    local k=M.key(n)
    if M.db.people[k] and k~=old then return false,"Already saved. Edit the existing entry." end
    if old and old~=k then
        M.db.people[old]=nil
        p.known,p.alt,p.last,p.faction,p.class,p.level=nil,nil,nil,nil,nil,nil
    end
    p.name,p.added=n,p.added or time()
    for _,field in ipairs({"nick","group","note"}) do p[field]=M.clean(p[field]) end
    if p.group=="" then p.group="Other" end
    M.db.people[k]=p
    return true
end
function M.matches(q,...)
    q=M.key(q)
    for i=1,select("#",...) do
        if M.key((select(i,...))):find(q,1,true) then return true end
    end
    return false
end
function M.find(q, excludeSelf)
    local list={}
    q=M.key(q)
    for _,p in pairs(M.db.people) do
        if (not excludeSelf or not M.isSelf(p.name)) and M.matches(q,p.name,p.nick,p.group,p.note) then
            list[#list+1]=p
        end
    end
    local function rank(p)
        local n=M.key(p.name)
        if q~="" and n==q then return 0 end
        if n:sub(1,#q)==q then return 1 end
        return 2
    end
    table.sort(list,function(a,b)
        if rank(a)~=rank(b) then return rank(a)<rank(b) end
        if (not a.star)~=(not b.star) then return a.star end
        if M.opt.recent and a.last~=b.last then return (a.last or 0)>(b.last or 0) end
        return M.key(a.name)<M.key(b.name)
    end)
    return list
end
function M.complete(native,q,limit,...)
    if not M.opt.suggest or M.clean(q)=="" then return native(q,limit,...) or {} end
    local matches = M.find(q, true)
    -- Keep the typed text intact when a saved recipient needs to be picked from the dropdown.
    if limit == 1 and #matches > 0 then return {} end
    local base = native(q,limit,...) or {}
    if #matches == 0 then return base end
    local out,seen={},{}
    local function push(v)
        local k=M.key(v.name)
        if k~="" and not seen[k] and #out<limit and not M.isSelf(v.name) then
            seen[k]=true
            out[#out+1]=v
        end
    end
    for _,p in ipairs(matches) do
        push({name=p.name,priority=Enum.AutoCompletePriority.Other})
    end
    for _,v in ipairs(base) do push(v) end
    return out
end
function M.online(name)
    local key = M.key(name)
    local online = M.friendStatus[key]
    if online ~= nil then return online end
    return M.guildStatus[key]
end
function M.roster(guild)
    local list, status = {}, {}
    if guild then M.guildStatus = status else M.friendStatus = status end
    local function add(name,online,level,class)
        local n=M.name(name)
        if not n then return end
        local k=M.key(n)
        if online~=nil then status[k]=online end
        if not M.isSelf(n) then
            list[#list+1]={name=n,level=level,class=class,known=true,group=guild and "Guild" or "Friends"}
        end
    end
    if guild then
        if not GetGuildRosterInfo or not GetNumGuildMembers then return list end
        for i=1,(GetNumGuildMembers() or 0) do
            local n,_,_,lvl,_,_,_,_,on,_,cls=GetGuildRosterInfo(i)
            add(n,on,lvl,cls)
        end
    else
        for i=1,C_FriendList.GetNumFriends() do
            local f=C_FriendList.GetFriendInfoByIndex(i)
            if f then add(M.name(f.name,f.surname),f.connected,f.level,f.className) end
        end
    end
    return list
end
function M.success()
    local h=M.pending
    M.pending=nil
    if not h then return end
    local p=M.db.people[M.key(h.name)]
    if p then p.last,p.known=h.when,true end
    if M.opt.history then
        table.insert(M.db.sent,1,h)
        if #M.db.sent>100 then table.remove(M.db.sent) end
    end
end
-- Plain text only. No execution or deserialization of Lua.
function M.encode(s) return ((s or ""):gsub("%%","%%25"):gsub(";","%%3B")) end
local function decode(s) return (s:gsub("%%3B",";"):gsub("%%25","%%")) end
function M.export()
    local lines={"TidyMail1"}
    for _,p in ipairs(M.find("")) do
        lines[#lines+1]=table.concat({p.name,M.encode(p.nick),M.encode(p.group),M.encode(p.note),p.star and "1" or "0"},";")
    end
    return table.concat(lines,"\n")
end
function M.preview(s)
    local list,seen={},{}
    if not s:match("^TidyMail1\r?\n") then return list end
    for line in s:gmatch("[^\r\n]+") do
        local n,a,g,t,f=line:match("^([^;]+);([^;]*);([^;]*);([^;]*);([01])$")
        n=M.name(n)
        local k=M.key(n)
        if n then a,g,t=decode(a),decode(g),decode(t) end
        if n and not seen[k] and not M.db.people[k] and #a<=128 and #g<=256 and #t<=480 then
            list[#list+1]={name=n,nick=a,group=g,note=t,star=f=="1"}
            seen[k]=true
        end
    end
    return list
end
