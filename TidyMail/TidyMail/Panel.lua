local _,M=...
local W,O,D
local width, height, embedded
local pool={}
local page,query,offset="Contacts","",0
local draw, edit, settings, behavior, backup, roster
local function widget(kind,template)
    local key=template or kind
    local t=pool[key] or {used=0}
    pool[key]=t
    t.used=t.used+1
    local f=t[t.used]
    if not f then
        f=kind=="Text" and W:CreateFontString(nil,"OVERLAY","GameFontHighlight") or CreateFrame(kind,nil,W,template)
        t[t.used]=f
    end
    f:ClearAllPoints()
    f:Show()
    return f
end
local function at(f,x,y,w,h)
    f:SetPoint("TOPLEFT",W,"TOPLEFT",x,-y)
    f:SetSize(w,h)
    return f
end
local function styleText(f, size, color)
    f:SetFont(STANDARD_TEXT_FONT,size,"")
    f:SetJustifyH("LEFT")
    f:SetWordWrap(false)
    f:SetTextColor(unpack(color))
end
local function label(s,x,y,w,h,size,color)
    local f=at(widget("Text"),x,y,w,h)
    styleText(f, size or 14, color or O.text)
    f:SetText(s)
    return f
end
local function btn(s,x,y,w,fn)
    local b=at(widget("Button","UIPanelButtonTemplate"),x,y,w,25)
    b:SetText(s)
    b:UnlockHighlight()
    b:GetFontString():SetTextColor(1,.82,.2)
    b:SetScript("OnClick",fn)
    return b
end
local function input(s,x,y,w,max)
    local e=at(widget("EditBox","InputBoxTemplate"),x,y,w,26)
    e:SetAutoFocus(false)
    e:SetScript("OnTextChanged",nil)
    e:SetScript("OnEnterPressed",nil)
    e:SetScript("OnTabPressed",nil)
    e:SetScript("OnEscapePressed",e.ClearFocus)
    if e.placeholder then e.placeholder:Hide() end
    e:SetMaxLetters(max or 77)
    e:SetText(s or "")
    e:SetCursorPosition(0)
    return e
end
local function begin(title)
    for _,t in pairs(pool) do
        for i=1,t.used do t[i]:Hide() end
        t.used=0
    end
    embedded = W:GetParent() == MailFrame
    width = embedded and MailFrame:GetWidth() - 14 or O.width
    height = embedded and MailFrame:GetHeight() - 58 or O.height
    W:SetSize(width,height)
    M.position()
    W:SetBackdropColor(.033,.052,.085,embedded and 1 or O.opacity)
    W:SetBackdropBorderColor(.69,.55,.31,embedded and 0 or 1)
    W:SetScript("OnMouseWheel",nil)
    W:SetScript("OnUpdate",nil)
    M.refresh=nil
    label(title or "TidyMail",16,9,width-126,28,17,O.accent)
    btn("Settings",width-(embedded and 82 or 110),10,72,settings)
    if not embedded then btn("X",width-36,10,26,function() W:Hide() end) end
end
local function go(p)
    page,query,offset=p,"",0
    if p=="Friends" or p=="Guild" then roster=M.roster(p=="Guild") end
    draw()
    if p=="Guild" and IsInGuild() and C_GuildInfo and C_GuildInfo.GuildRoster then C_GuildInfo.GuildRoster() end
end
function M.present()
    if not W then return end
    local docked = M.atMailbox()
    if docked then M.enterBook() end
    W:SetParent(docked and MailFrame or UIParent)
    W:SetFrameStrata(docked and MailFrame:GetFrameStrata() or "DIALOG")
    W:SetFrameLevel(docked and MailFrame:GetFrameLevel()+10 or 10)
    W:Show()
end
function M.show(p)
    M.present()
    go(p or "Contacts")
end
function M.say(s) print("|cffffcf67TidyMail|r  "..s) end
local function confirm(title,msg,yes,cancel)
    begin(title)
    local f=label(msg,22,62,width-44,210,16)
    f:SetWordWrap(true)
    btn("Cancel",18,height-44,98,cancel or draw)
    btn("Confirm",width-126,height-44,110,yes)
end
M.confirm=confirm
edit=function(p)
    local source = p or {}
    p=source
    local key=M.key(p.name)
    local old=D.people[key]
    p=old or p
    begin(old and "Edit contact" or "New contact")
    local boxes={}
    for i,t in ipairs({{"Full character name","name",77},{"Nickname or family member","nick",32},
        {"Groups, separated by commas","group",64},{"Private note","note",120}}) do
        local y=42+(i-1)*51
        label(t[1],21,y,320,20,13,O.accent)
        boxes[i]=input(p[t[2]],26,y+21,width-52,t[3])
        boxes[i]:SetScript("OnTabPressed",function() boxes[i%4+1]:SetFocus() end)
    end
    local star=p.star
    btn(star and "Favorite: yes" or "Favorite: no",18,251,126,function(b)
        star=not star
        b:SetText(star and "Favorite: yes" or "Favorite: no")
    end)
    label((p.known or source.known) and "Known character" or "Check spelling before mailing",152,251,width-160,25,12)
    local msg=label("Try Family, Friends, Guild or a custom group.",18,287,width-34,25,13,O.accent)
    local function save()
        local copy={}
        for k,v in pairs(p) do copy[k]=v end
        copy.name,copy.nick,copy.group,copy.note,copy.star=boxes[1]:GetText(),boxes[2]:GetText(),boxes[3]:GetText(),boxes[4]:GetText(),star
        if M.key(copy.name)==M.key(source.name) and source.known then
            copy.known = true
            for _,field in ipairs({"class","level","faction"}) do
                if source[field] then copy[field] = source[field] end
            end
        end
        local ok,err=M.save(copy,old and key)
        if not ok then msg:SetText(err) else go("Contacts") end
    end
    boxes[4]:SetScript("OnEnterPressed",save)
    btn("Cancel",16,height-42,85,draw)
    if old then btn("Remove",108,height-42,88,function()
        confirm("Remove contact","Remove "..p.name.." from your address book?",function() D.people[key]=nil draw() end)
    end) end
    btn("Save",width-112,height-42,96,save)
    boxes[p.name and 2 or 1]:SetFocus()
end
function M.add(p)
    M.present()
    page,query,offset="Contacts","",0
    edit(p)
end
local function toggle(key,title,x,y,w)
    btn(title.."  "..(O[key] and "On" or "Off"),x,y,w,function()
        O[key]=not O[key]
        M.apply()
        behavior()
    end)
end
local function adjustment(key, title, minimum, maximum, step, y, redraw)
    local value = O[key]
    local display = key == "opacity" and math.floor(value * 100 + .5).."%" or tostring(value)
    label(title, 18, y, width-154, 25, 14)
    label(display, width-97, y, 42, 25, 13)
    for i, direction in ipairs({-1,1}) do
        local button = btn(direction == 1 and "+" or "-", width-140+(i-1)*92, y, 32, function()
            O[key] = math.min(maximum, math.max(minimum, value+direction*step))
            redraw()
        end)
        button:SetEnabled(direction == 1 and value < maximum or direction == -1 and value > minimum)
    end
end
settings=function()
    begin("Appearance")
    adjustment("size","Contact text size",10,28,1,52,settings)
    if not embedded then
        adjustment("width","Panel width",360,640,20,88,settings)
        adjustment("height","Panel height",460,820,30,124,settings)
        adjustment("opacity","Background opacity",.5,1,.05,160,settings)
    end
    local y = embedded and 99 or 204
    label("Colors",16,y,width-32,24,14,O.accent)
    for i,color in ipairs({{"text","Text"},{"accent","Accent"},{"online","Online"},{"offline","Offline"}}) do
        local k = color[1]
        local w=(width-28)/4
        local b=btn(color[2],14+(i-1)*w,y+28,w-2,function()
            local c=O[k]
            ColorPickerFrame:SetupColorPickerAndShow({r=c[1],g=c[2],b=c[3],
                swatchFunc=function() O[k]={ColorPickerFrame:GetColorRGB()} if W:IsShown() then settings() end end,
                cancelFunc=function() O[k]=c if W:IsShown() then settings() end end})
        end)
        b:GetFontString():SetTextColor(unpack(O[k]))
    end
    label("Sample character",16,y+59,width-32,35,O.size)
    btn("Large text",14,y+106,106,function()
        O.size,O.width,O.height=21,468,564
        settings()
    end)
    btn("High contrast",124,y+106,112,function()
        O.text,O.offline,O.online,O.accent,O.opacity={1,1,1},{.92,.94,1},{.45,1,.48},{1,.92,.24},1
        settings()
    end)
    btn("Mail options",14,height-42,93,behavior)
    btn("Contact backup",112,height-42,108,backup)
    btn("Done",width-84,height-42,70,draw)
end
behavior=function()
    begin("Mail options")
    local half=math.floor((width-34)/2)
    for i,t in ipairs({{"suggest","Type-ahead"},{"mini","Minimap icon"},{"alts","Track alts"},
        {"history","Sent log"},{"review","Review sends"},{"recent","Recent first"},{"lock","Lock position"}}) do
        toggle(t[1],t[2],14+((i-1)%2)*(half+6),53+math.floor((i-1)/2)*32,half)
    end
    adjustment("threshold","Review gold amount",0,100000,10,197,behavior)
    btn("Clear sent log",14,250,114,function()
        confirm("Clear sent log","Remove all locally saved outgoing mail records?",function() D.sent={} behavior() end)
    end)
    btn("Reset settings",134,250,114,function()
        for k,v in pairs(M.defaults) do O[k]=v end
        O.recent,O.lock,O.x,O.y,O.people=nil,nil,nil,nil,nil
        M.position()
        M.apply()
        behavior()
    end)
    btn("Appearance",14,height-42,106,settings)
    btn("Done",width-88,height-42,74,draw)
end
function M.settings() M.present() settings() end
backup=function()
    begin("Contact backup")
    label("Copy all text, or replace with a backup to merge.",16,44,width-32,24,13)
    local scroll=at(widget("ScrollFrame","UIPanelScrollFrameTemplate"),20,79,width-60,height-156)
    if not scroll.box then
        local e=CreateFrame("EditBox",nil,scroll)
        e:SetFontObject(ChatFontNormal)
        e:SetMultiLine(true)
        e:SetAutoFocus(false)
        e:SetScript("OnEscapePressed",e.ClearFocus)
        e:SetScript("OnCursorChanged",ScrollingEdit_OnCursorChanged)
        e:SetScript("OnUpdate",function(self,elapsed) ScrollingEdit_OnUpdate(self,elapsed,scroll) end)
        scroll:SetScrollChild(e)
        scroll.box=e
    end
    local e=scroll.box
    e:SetWidth(width-64)
    e:SetText(M.export())
    e:SetFocus()
    e:HighlightText()
    btn("Back",14,height-48,94,settings)
    btn("Preview import",width-164,height-48,146,function()
        local list=M.preview(e:GetText())
        local s=#list.." new contacts. Existing records will be kept."
        for i=1,math.min(5,#list) do s=s.."\n"..list[i].name end
        confirm("Merge contacts",s,function() for _,p in ipairs(list) do M.save(p) end go("Contacts") end)
    end)
end

local function contactRows(add)
    local groups,names={},{}
    local function insert(g,p)
        if not groups[g] then groups[g]={} names[#names+1]=g end
        groups[g][#groups[g]+1]=p
    end
    for _,p in ipairs(M.find(query, M.atMailbox())) do
        if query~="" then insert("Matches",p)
        elseif O.people then insert(p.nick and p.nick~="" and p.nick or "No nickname",p)
        else
            if p.star then insert("Favorites",p) end
            local seen={}
            for name in (p.group or "Other"):gmatch("[^,]+") do
                local g=M.clean(name)
                if g~="" and not seen[g] then insert(g,p) seen[g]=true end
            end
            if not next(seen) then insert("Other",p) end
        end
    end
    local order={Favorites=1,Family=2,Friends=3,["My Characters"]=4,Guild=5}
    table.sort(names,function(a,b)
        local x,y=order[a] or 6,order[b] or 6
        if x==y then return a<b end
        return x<y
    end)
    for _,g in ipairs(names) do
        local folded=query=="" and D.fold[g]
        if query=="" then add((folded and "+  " or "-  ")..g.."   ("..#groups[g]..")","",function()
            D.fold[g]=not D.fold[g] M.refresh()
        end,O.accent) end
        if not folded then
            for _,p in ipairs(groups[g]) do
                local on=M.online(p.name)
                local state=M.isSelf(p.name) and "You" or on==true and "Online" or on==false and "Offline" or "Unknown"
                local info=(p.nick and p.nick~="" and p.nick.."  /  " or "")..state
                if not p.known then info=info.."  /  Unverified" end
                if p.note and p.note~="" then info=info.."  /  "..p.note end
                add((p.star and "* " or "")..p.name,info,function(button,double)
                    if button=="RightButton" or not M.fill(p.name,double) then edit(p) end
                end,nil,on==true and O.online or on==false and O.offline or nil)
            end
        end
    end
end
local function items(add)
    if page=="Contacts" then contactRows(add)
    elseif page=="Sent" then
        for _,h in ipairs(D.sent) do
            if M.matches(query,h.name,h.subject,h.from,h.items) then
                local detail=date("%m/%d %H:%M",h.when).."  "..h.subject.."  "..h.from.."  "..h.items
                add(h.name.."   "..M.cash(h.amount,h.cod),detail,function(b,d)
                    if b=="RightButton" or not M.fill(h.name,d) then edit({name=h.name,known=true}) end
                end)
            end
        end
    elseif page=="Inbox" then M.inbox(query,add)
    else
        for _,p in ipairs(roster or {}) do
            if M.matches(query,p.name) then
                add(p.name,D.people[M.key(p.name)] and "Saved  /  Edit" or "Click to add",function() edit(p) end)
            end
        end
    end
end
draw=function()
    local importing = page == "Friends" or page == "Guild"
    begin(importing and "Import contacts" or nil)
    local w,h=width,height
    local tabs = importing and {"Contacts","Friends","Guild"} or {"Contacts","Inbox","Sent"}
    for i,p in ipairs(tabs) do
        local width=(w-32)/3
        local text = importing and p=="Contacts" and "Back" or p=="Inbox" and "Find Mail" or p
        local button=btn(text,12+(i-1)*(width+4),43,width,function()
            go(p)
        end)
        if page == p then button:LockHighlight() end
    end
    local search=input(query,23,74,w-106,120)
    btn("Clear",w-76,74,62,function() search:SetText("") end)
    if not search.placeholder then
        search.placeholder = search:CreateFontString(nil, "ARTWORK", "GameFontDisable")
        search.placeholder:SetPoint("LEFT", search, "LEFT", 1, 0)
    end
    local prompts = {Contacts="Search names or nicknames", Inbox="Search sender or subject", Sent="Search sent mail"}
    search.placeholder:SetText(prompts[page] or "Search character names")
    local rowH=math.floor(O.size*1.75)+12
    local count=math.max(1,math.floor((h-190)/rowH))
    local rows={}
    for i=1,count do
        local y=108+(i-1)*rowH
        local b=at(widget("Button"),12,y,w-24,rowH-2)
        b:RegisterForClicks("LeftButtonUp","RightButtonUp")
        if not b.bg then
            b.bg=b:CreateTexture(nil,"BACKGROUND")
            b.bg:SetAllPoints()
            b.title = b:CreateFontString(nil,"OVERLAY")
            b.detail = b:CreateFontString(nil,"OVERLAY")
            b:SetHighlightTexture("Interface/QuestFrame/UI-QuestTitleHighlight")
        end
        b.bg:SetColorTexture(.16,.27,.38,i%2==1 and .38 or .2)
        local top, sub = b.title, b.detail
        top:SetPoint("TOPLEFT", b, "TOPLEFT", 10, -2)
        sub:SetPoint("TOPLEFT", b, "TOPLEFT", 10, -O.size-6)
        top:SetSize(w-44,O.size+5)
        sub:SetSize(w-44,rowH-O.size-7)
        styleText(top, O.size, O.text)
        styleText(sub, math.max(11,math.floor(O.size*.75)), O.offline)
        rows[i]={b,top,sub}
        b:SetScript("OnClick",function(self,button) self.action(button) end)
        b:SetScript("OnDoubleClick",function(self,button) self.action(button,true) end)
        b:SetScript("OnEnter",function(self)
            GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
            GameTooltip:AddLine(top:GetText() or "",1,.84,.45,true)
            GameTooltip:AddLine(sub:GetText() or "",1,1,1,true)
            GameTooltip:Show()
        end)
        b:SetScript("OnLeave",function() GameTooltip:Hide() end)
    end
    local footer=label("",60,h-92,w-120,24,13,O.accent)
    local hint=label("",14,h-68,w-28,20,12)
    local total
    local function refresh()
        local all={}
        items(function(...) all[#all+1]={...} end)
        total=#all
        offset=math.max(0,math.min(offset,total-count))
        for i,r in ipairs(rows) do
            local v=all[offset+i]
            for _,f in ipairs(r) do f:SetShown(v~=nil) end
            if v then
                r[1].action=v[3]
                r[2]:SetText(v[1])
                r[2]:SetTextColor(unpack(v[4] or O.text))
                r[3]:SetText(v[2])
                r[3]:SetTextColor(unpack(v[5] or O.offline))
            end
        end
        search.placeholder:SetShown(query == "")
        footer:SetText(total==0 and (query=="" and "No entries" or "No matches") or
            (offset+1).."–"..math.min(offset+count,total).." of "..total)
        local message
        if page == "Contacts" then
            if total == 0 and query == "" then message = "Add a contact or import from Friends or Guild."
            elseif M.atMailbox() then message = "Click to address mail. Right-click to edit."
            else message = "Click a contact to edit." end
        elseif page == "Inbox" then message = M.summary
        elseif page == "Sent" then message = "Click to use recipient. Right-click to save."
        else message = "Click a character or import all matches." end
        hint:SetText(message)
    end
    M.refresh=refresh
    search:SetScript("OnTextChanged",function(self) query=self:GetText() offset=0 refresh() end)
    search:SetScript("OnEnterPressed",search.ClearFocus)
    local function shift(d) offset=offset+d refresh() end
    W:SetScript("OnMouseWheel",function(_,d) shift(-d*2) end)
    btn("<",14,h-92,38,function() shift(-count) end)
    btn(">",w-52,h-92,38,function() shift(count) end)
    if importing then
        btn("Import matches",w-164,h-40,152,function()
            local list={}
            for _,p in ipairs(roster or {}) do
                if not D.people[M.key(p.name)] and M.matches(query,p.name) then list[#list+1]=p end
            end
            if #list == 0 then return M.say("There are no new matches to import.") end
            confirm("Import", "Add "..#list.." new characters from "..page.."?",function()
                for _,p in ipairs(list) do M.save(p) end
                go("Contacts")
            end)
        end)
    elseif page == "Contacts" then
        btn("Add contact",12,h-40,104,function() M.add({name=M.recipient()}) end)
        btn(O.people and "By group" or "By nickname",w-188,h-40,98,function()
            O.people = not O.people
            offset = 0
            draw()
        end)
        btn("Import",w-84,h-40,72,function() go("Friends") end)
    end
    refresh()
end
function M.update(event, updatedRoster)
    if W:IsShown() and M.refresh then
        if page=="Guild" and event=="GUILD_ROSTER_UPDATE" then roster=updatedRoster end
        if page=="Friends" and event=="FRIENDLIST_UPDATE" then roster=updatedRoster end
        M.refresh()
    end
end
function M.position()
    W:ClearAllPoints()
    if W:GetParent() == MailFrame then
        W:SetPoint("TOPLEFT",MailFrame,"TOPLEFT",7,-50)
    elseif O.x and O.y then
        W:SetPoint("CENTER",UIParent,"BOTTOMLEFT",O.x,O.y)
    else
        W:SetPoint("CENTER")
    end
end
function M.panel()
    O,D=M.opt,M.db
    W=CreateFrame("Frame","TidyMailWindow",UIParent,"BackdropTemplate")
    M.window=W
    W:Hide()
    W:SetFrameStrata("DIALOG")
    W:SetClampedToScreen(true)
    W:EnableMouse(true)
    W:EnableMouseWheel(true)
    W:SetMovable(true)
    W:RegisterForDrag("LeftButton")
    W:SetBackdrop({bgFile="Interface/Buttons/WHITE8X8",edgeFile="Interface/Tooltips/UI-Tooltip-Border",edgeSize=14})
    W:SetBackdropBorderColor(.69,.55,.31)
    W:SetScript("OnDragStart",function() if not embedded and not O.lock then W:StartMoving() end end)
    W:SetScript("OnDragStop",function()
        W:StopMovingOrSizing()
        if not embedded and not O.lock then O.x,O.y=W:GetCenter() end
    end)
    W:SetScript("OnShow",M.position)
    W:SetScript("OnHide",function() if M.atMailbox() then M.leaveBook(true) end end)
    table.insert(UISpecialFrames,"TidyMailWindow")
end
