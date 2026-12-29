local _,M=...
local O, mini, guard, approved, bookTab, coveredFrame
-- Keep tab labels on one baseline. Position only: fields written on Blizzard's own tabs
-- would be read by its tab code and carry addon taint into the Send button.
local function centerTabText()
    for _,tab in ipairs({MailFrameTab1, MailFrameTab2, bookTab}) do
        tab.Text:SetPoint("CENTER", tab, "CENTER", 0, 0)
    end
end
local function writing()
    return SendMailFrame and SendMailFrame:IsVisible()
end
function M.atMailbox()
    return MailFrame and MailFrame:IsShown()
end
function M.enterBook()
    if coveredFrame then return end
    coveredFrame = MailFrame.activeSubFrame or (writing() and SendMailFrame or InboxFrame)
    if OpenMailFrame and OpenMailFrame:IsShown() and OpenMailCancelButton then OpenMailCancelButton:Click() end
    coveredFrame:Hide()
    PanelTemplates_DeselectTab(MailFrameTab1)
    PanelTemplates_DeselectTab(MailFrameTab2)
    PanelTemplates_SelectTab(bookTab)
    centerTabText()
end
function M.leaveBook(restore)
    if not coveredFrame then return end
    local previous = coveredFrame
    coveredFrame = nil
    M.window:Hide()
    PanelTemplates_DeselectTab(bookTab)
    if restore and M.atMailbox() then
        PanelTemplates_SetTab(MailFrame, previous == SendMailFrame and 2 or 1)
        previous:Show()
    end
    centerTabText()
end
function M.recipient()
    if writing() then
        local name = M.name(SendMailNameEditBox:GetText())
        if not M.isSelf(name) then return name end
    end
end
function M.target()
    local n=M.unit("target")
    if not n then return M.say("Target a player with a full character name.") end
    M.add({name=n,known=true,faction=UnitFactionGroup("target"),level=UnitLevel("target"),class=select(2,UnitClass("target"))})
end
function M.saveContact(name, known, group)
    local fullName = M.name(name)
    if not fullName or M.isSelf(fullName) then return false end
    local current = M.db.people[M.key(fullName)]
    if current then
        if known then current.known = true end
        M.say(fullName.." is already in Contacts.")
    elseif M.save({name=fullName, known=known, group=group}) then
        M.say("Added "..fullName.." to Contacts.")
    end
    M.update()
    return true
end
function M.sender(index)
    if not index or index <= 0 then return end
    local _,_,name,_,_,_,_,_,_,_,_,canReply,isGM = GetInboxHeaderInfo(index)
    if canReply and not isGM then return M.name(name) end
end
function M.fill(name, focusSubject)
    if not M.atMailbox() then return false end
    local n = M.name(name)
    if not n then return false end
    if M.isSelf(n) then
        M.say("Choose a different character for the recipient.")
        return true
    end
    if MailFrameTab2 and not MailFrameTab2:IsShown() then
        M.say("Send Mail is currently unavailable.")
        return true
    end
    if coveredFrame == SendMailFrame then M.leaveBook(true)
    elseif not writing() then MailFrameTab_OnClick(nil,2) end
    if not writing() then return false end
    local box=SendMailNameEditBox
    if SendMailFrame.sendMode=="reply" and M.key(box:GetText())~=M.key(n) then
        M.say("Finish or cancel your current reply first.")
        return true
    end
    box:SetText(n)
    box:ClearFocus()
    AutoComplete_HideIfAttachedTo(box)
    if focusSubject then SendMailSubjectEditBox:SetFocus() end
    return true
end
function M.cash(c,cod)
    if not c or c==0 then return "" end
    return (cod and "COD " or "")..("%dg %ds %dc"):format(math.floor(c/10000),math.floor(c/100)%100,c%100)
end
function M.inbox(q,add)
    M.summary="Open a mailbox to search incoming mail."
    if not M.atMailbox() then return end
    local count,total=GetInboxNumItems()
    local lines,urgent,unread={},0,0
    for i=1,count do
        local _,_,sender,subject,money,cod,days,items,read,_,_,reply=GetInboxHeaderInfo(i)
        local soon=days and days<3
        if soon then urgent=urgent+1 end
        if not read then unread=unread+1 end
        local cost=(cod or 0)>0 and M.cash(cod,true) or M.cash(money)
        local ttl=days and (days<1 and math.ceil(days*24).."h" or math.floor(days).."d") or "?"
        local detail=(not read and "Unread  " or "")..(items and items>0 and items.." items  " or "")..M.clean(subject)
        local title=(soon and "! " or "")..ttl.."  "..cost.."  "..M.clean(sender)
        if M.matches(q,title,detail) then
            local function open(button)
                local _,_,n,s,currentMoney,currentCOD,_,currentItems=GetInboxHeaderInfo(i)
                if n~=sender or s~=subject or currentCOD~=cod or currentMoney~=money or currentItems~=items then
                    return M.update()
                end
                if button=="RightButton" then
                    if reply and M.sender(i) then M.saveContact(sender,true)
                    else M.say("No replyable player name on this message.") end
                    return
                end
                if coveredFrame == InboxFrame then M.leaveBook(true)
                elseif not InboxFrame:IsVisible() then MailFrameTab_OnClick(nil,1) end
                InboxFrame.pageNum=math.ceil(i/INBOXITEMS_TO_DISPLAY)
                InboxFrame:Update()
                local b=_G["MailItem"..((i-1)%INBOXITEMS_TO_DISPLAY+1).."Button"]
                if b and b.index==i then
                    b:SetChecked(true)
                    InboxFrame_OnClick(b,i)
                end
            end
            lines[#lines+1]={days=days or 100,id=i,show=function()
                add(title,detail,open,soon and {1,.49,.33} or (cod or 0)>0 and O.accent or nil)
            end}
        end
    end
    table.sort(lines,function(a,b) if a.days==b.days then return a.id<b.id end return a.days<b.days end)
    for _,v in ipairs(lines) do v.show() end
    M.summary=("%d/%d loaded   %d unread   %d under 3 days"):format(count,total or count,unread,urgent)
end
local function draft()
    local items={}
    for i=1,ATTACHMENTS_MAX_SEND or 12 do
        local n,_,_,qty=GetSendMailItem(i)
        if n then items[#items+1]=(qty or 1).."x "..M.clean(n) end
    end
    return {name=M.clean(SendMailNameEditBox:GetText()),subject=M.clean(SendMailSubjectEditBox:GetText()),
        from=M.me or "",when=time(),items=table.concat(items,", "),amount=MoneyInputFrame_GetCopper(SendMailMoney) or 0,
        cod=SendMailCODButton:GetChecked() and true or false}
end
local function fingerprint(h)
    return table.concat({h.name,h.subject,h.items,h.amount,h.cod and "C" or "S"},"\n")
end
local function reason(h)
    local k=M.key(h.name)
    local p=M.db.people[k]
    if not p or not p.known then return "Check this unverified name." end
    if p.faction and p.faction~=UnitFactionGroup("player") then return "Different faction. Delivery may be restricted." end
    if h.cod then return "Check the COD charge." end
    if h.amount>0 and h.amount>=O.threshold*10000 then return "Check the gold amount." end
    for other in pairs(M.db.people) do
        if other~=k and other:match("^%S+")==k:match("^%S+") then return "Similar first names. Check the surname." end
    end
end
local function updateGuard()
    if not guard then return end
    if not O.review or not writing() or not SendMailMailButton:IsEnabled() then guard:Hide() return end
    local h=draft()
    if approved~=fingerprint(h) then approved=nil end
    guard:SetShown(not approved and reason(h)~=nil)
end
function M.review()
    if not writing() then return M.say("Open Send Mail to review a draft.") end
    local h=draft()
    if h.name=="" then return M.say("Enter a recipient first.") end
    M.present()
    local p=M.db.people[M.key(h.name)]
    M.confirm("Review draft",(reason(h) or "Check your recipient.").."\n\n"..h.name.."   "..(p and p.nick or "")..
        "\n"..M.cash(h.amount,h.cod).."\n"..h.items.."\n\nConfirm to return to Blizzard's Send button.",function()
        approved=fingerprint(h)
        M.leaveBook(true)
    end,function() M.leaveBook(true) end)
end
local function saveButton(parent, text)
    local button = CreateFrame("Button",nil,parent,"UIPanelButtonTemplate")
    button:SetSize(25,20)
    button:SetText("+")
    button:SetScript("OnEnter",function(self)
        GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
        GameTooltip:SetText(text)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave",function() GameTooltip:Hide() end)
    return button
end
local function alignMailboxTabs()
    local tabs = {MailFrameTab1, MailFrameTab2, bookTab}
    local margin, gap = 16, 15
    local tabWidth = math.min(92, math.floor((MailFrame:GetWidth() - margin*2 - gap*2)/#tabs))
    for index, tab in ipairs(tabs) do
        PanelTemplates_TabResize(tab, 0, tabWidth)
        tab:ClearAllPoints()
        tab:SetPoint("BOTTOMLEFT", MailFrame, "BOTTOMLEFT", margin + (index-1)*(tabWidth+gap), -30)
    end
    centerTabText()
end
local function attach()
    if not SendMailNameEditBox or guard then return end
    local e=SendMailNameEditBox
    local original=e.autoCompleteSource
    if original then
        e.autoCompleteSource=function(...) return M.complete(original,...) end
    end
    bookTab=CreateFrame("Button","TidyMailContactsTab",MailFrame,"FriendsFrameTabTemplate")
    bookTab:SetText("Contacts")
    bookTab:SetScript("OnClick",function() M.show() end)
    alignMailboxTabs()
    for _,tab in ipairs({MailFrameTab1, MailFrameTab2, bookTab}) do
        tab:HookScript("OnShow",alignMailboxTabs)
        tab:HookScript("OnEvent",function(_,event)
            if event == "DISPLAY_SIZE_CHANGED" then alignMailboxTabs() end
        end)
    end
    hooksecurefunc("MailFrameTab_OnClick",function() M.leaveBook(false) centerTabText() end)
    local saveTo = saveButton(SendMailFrame,"Add recipient to Contacts")
    saveTo:SetPoint("LEFT",e,"RIGHT",6,0)
    saveTo:SetScript("OnClick",function()
        if not M.saveContact(e:GetText(),false) then M.say("Enter a character's first and last name.") end
    end)
    local function syncRecipient() saveTo:SetEnabled(M.recipient() ~= nil) end
    e:HookScript("OnTextChanged",syncRecipient)
    SendMailFrame:HookScript("OnShow",syncRecipient)
    if OpenMailFrame and OpenMailSenderLabel then
        local saveFrom = saveButton(OpenMailFrame,"Add sender to Contacts")
        saveFrom:SetSize(21,20)
        saveFrom:SetPoint("RIGHT",OpenMailSenderLabel,"LEFT",-6,0)
        saveFrom:SetScript("OnClick",function() M.saveContact(M.sender(InboxFrame.openMailID),true) end)
        hooksecurefunc(OpenMailFrame,"Update",function()
            saveFrom:SetShown(M.sender(InboxFrame.openMailID) ~= nil)
        end)
        saveFrom:Hide()
    end
    guard=CreateFrame("Button",nil,SendMailFrame,"UIPanelButtonTemplate")
    guard:SetAllPoints(SendMailMailButton)
    guard:SetFrameLevel(SendMailMailButton:GetFrameLevel()+2)
    guard:SetText("Review")
    guard:SetScript("OnClick",M.review)
    guard:Hide()
    MailFrame:HookScript("OnHide",function() M.leaveBook(false) M.bookClosed() end)
    SendMailFrame:HookScript("OnShow",updateGuard)
    SendMailFrame:HookScript("OnHide",function() approved=nil guard:Hide() end)
    e:HookScript("OnTextChanged",updateGuard)
    SendMailSubjectEditBox:HookScript("OnTextChanged",updateGuard)
    hooksecurefunc("SendMailFrame_CanSend",updateGuard)
    hooksecurefunc("SendMailFrame_SendMail",function()
        M.pending=draft()
        approved=nil
        updateGuard()
    end)
    M.attachInbox()
end

local function place()
    local a=math.rad(O.angle)
    mini:ClearAllPoints()
    mini:SetPoint("CENTER",Minimap,"CENTER",math.cos(a)*(Minimap:GetWidth()/2+4),math.sin(a)*(Minimap:GetHeight()/2+4))
end
function M.apply()
    mini:SetShown(O.mini)
    place()
    updateGuard()
end
local function minimap()
    mini=CreateFrame("Button","TidyMailMinimap",Minimap)
    mini:SetSize(32,32)
    mini:SetFrameStrata("MEDIUM")
    mini:SetFrameLevel(Minimap:GetFrameLevel()+12)
    local icon=mini:CreateTexture(nil,"BACKGROUND")
    icon:SetTexture("Interface/Icons/INV_Letter_15")
    icon:SetSize(21,21)
    icon:SetPoint("CENTER")
    local rim=mini:CreateTexture(nil,"OVERLAY")
    rim:SetTexture("Interface/Minimap/MiniMap-TrackingBorder")
    rim:SetSize(54,54)
    rim:SetPoint("TOPLEFT")
    mini:SetHighlightTexture("Interface/Minimap/UI-Minimap-ZoomButton-Highlight")
    mini:RegisterForClicks("LeftButtonUp","RightButtonUp")
    mini:RegisterForDrag("LeftButton")
    mini:SetScript("OnDragStart",function(self)
        self:SetScript("OnUpdate",function()
            local x,y=GetCursorPosition()
            local a,b=Minimap:GetCenter()
            local scale=Minimap:GetEffectiveScale()
            O.angle=math.deg(math.atan2(y/scale-b,x/scale-a))
            place()
        end)
    end)
    mini:SetScript("OnDragStop",function(self) self:SetScript("OnUpdate",nil) end)
    mini:SetScript("OnClick",function(_,button)
        if button=="RightButton" then
            MenuUtil.CreateContextMenu(mini,function(_,root)
                root:CreateTitle("TidyMail")
                root:CreateButton("Address book",function() M.show() end)
                root:CreateButton("Add contact",function() M.add() end)
                root:CreateButton("Add target",M.target)
                root:CreateButton("Settings",M.settings)
                root:CreateButton("Hide icon",function() O.mini=false M.apply() M.say("/tidymail minimap restores the icon.") end)
            end)
        elseif IsShiftKeyDown() then M.target()
        elseif M.window:IsShown() then
            if coveredFrame then M.leaveBook(true) else M.window:Hide() end
        else M.show() end
    end)
    mini:SetScript("OnEnter",function(self)
        GameTooltip:SetOwner(self,"ANCHOR_LEFT")
        GameTooltip:AddLine("TidyMail")
        GameTooltip:AddLine("Click for contacts. Right-click for menu.")
        GameTooltip:AddLine("Shift-click adds target. Drag to move.")
        GameTooltip:Show()
    end)
    mini:SetScript("OnLeave",function() GameTooltip:Hide() end)
    Minimap:HookScript("OnSizeChanged",place)
    M.apply()
end
local function menus()
    if not Menu or not Menu.ModifyMenu then return end
    for _,tag in ipairs({"PLAYER","PARTY","RAID_PLAYER","RAID","FRIEND","FRIEND_OFFLINE","GUILD","GUILD_OFFLINE",
        "CHAT_ROSTER","COMMUNITIES_WOW_MEMBER","COMMUNITIES_GUILD_MEMBER"}) do
        Menu.ModifyMenu("MENU_UNIT_"..tag,function(_,root,c)
            if not c or InCombatLockdown() then return end
            local ok,n=pcall(function() return M.unit(c.unit) or M.name(c.name,c.surname) end)
            if ok and n then
                root:CreateButton(M.db.people[M.key(n)] and "Edit in TidyMail" or "Add to TidyMail",function()
                    M.add({name=n,known=true})
                end)
            end
        end)
    end
end
local function options()
    if not Settings or not Settings.RegisterCanvasLayoutCategory then return end
    local panel=CreateFrame("Frame")
    panel:Hide()
    local b=CreateFrame("Button",nil,panel,"UIPanelButtonTemplate")
    b:SetPoint("TOPLEFT",20,-30)
    b:SetSize(220,28)
    b:SetText("Open TidyMail settings")
    -- The options window stays open behind: closing it from addon code can block later clicks.
    b:SetScript("OnClick",function() M.settings() end)
    Settings.RegisterAddOnCategory(Settings.RegisterCanvasLayoutCategory(panel,"TidyMail"))
end
local events=CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent",function(self,event)
    M.inboxEvent(event)
    if event=="PLAYER_LOGIN" then
        M.init()
        O=M.opt
        M.panel()
        minimap()
        attach()
        menus()
        options()
        for _,e in ipairs({"MAIL_SHOW","MAIL_CLOSED","MAIL_INBOX_UPDATE","MAIL_SEND_SUCCESS","MAIL_FAILED",
            "MAIL_SEND_INFO_UPDATE","FRIENDLIST_UPDATE","GUILD_ROSTER_UPDATE"}) do self:RegisterEvent(e) end
        M.roster(false)
        M.roster(true)
        SLASH_TIDYMAIL1="/tidymail"
        SlashCmdList.TIDYMAIL=function(s)
            local cmd=M.key(s)
            if cmd=="add" then M.add()
            elseif cmd=="target" then M.target()
            elseif cmd=="settings" then M.settings()
            elseif cmd=="import" then M.show("Friends")
            elseif cmd=="minimap" then O.mini=not O.mini M.apply()
            elseif cmd=="resetpos" then O.x,O.y=nil,nil M.position()
            elseif cmd=="help" then M.say("/tidymail  add | target | settings | import | minimap | resetpos")
            else M.show() end
        end
        return
    elseif event=="MAIL_SHOW" then
        attach()
    elseif event=="MAIL_CLOSED" then
        M.leaveBook(false)
        M.bookClosed()
        M.pending,approved=nil,nil
    elseif event=="MAIL_SEND_SUCCESS" then M.success()
    elseif event=="MAIL_FAILED" then M.pending,approved=nil,nil updateGuard()
    elseif event=="FRIENDLIST_UPDATE" then return M.update(event,M.roster(false))
    elseif event=="GUILD_ROSTER_UPDATE" then return M.update(event,M.roster(true))
    elseif event=="MAIL_SEND_INFO_UPDATE" then updateGuard() return end
    M.update(event)
end)
