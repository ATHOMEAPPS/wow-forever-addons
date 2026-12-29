local _, M = ...
local buttons, selected = {}, {}
local baseline, batch, openSelected, nativeOpenAll, runner

local function header(index)
    local _, stationery, sender, subject, money, cod, _, items, read, returned, _, reply, gm, quantity, link =
        GetInboxHeaderInfo(index)
    return {
        sender = sender, subject = subject, stationery = stationery, returned = returned,
        reply = reply, gm = gm, cod = cod or 0, money = money or 0, items = items or 0,
        read = read, quantity = quantity, link = link,
    }
end

local function snapshot()
    local rows = {}
    for index=1,GetInboxNumItems() do rows[index] = header(index) end
    return rows
end

local function sameMessage(a, b)
    return a and b and a.sender == b.sender and a.subject == b.subject and
        a.stationery == b.stationery and a.returned == b.returned and a.reply == b.reply and
        a.gm == b.gm and a.cod == b.cod
end

local function sameContents(a, b)
    return sameMessage(a,b) and a.money == b.money and a.items == b.items and
        a.quantity == b.quantity and a.link == b.link
end

local function sameInbox(previous, current)
    if #previous ~= #current then return false end
    for index, row in ipairs(previous) do
        if not sameContents(row,current[index]) then return false end
    end
    return true
end

local function canOpen(row)
    return row and row.cod == 0 and not row.gm and
        (row.money > 0 or row.items > 0 or not row.read)
end

local function clearSelection()
    selected, baseline = {}, nil
end

local function refresh(rows)
    if not openSelected then return end
    rows = rows or snapshot()
    if baseline and not batch and not sameInbox(baseline,rows) then clearSelection() end
    local nativeBusy = not batch and not nativeOpenAll:IsEnabled()
    local checked = 0
    for index in pairs(selected) do
        if canOpen(rows[index]) then checked = checked + 1 end
    end
    local first = ((InboxFrame.pageNum or 1)-1)*INBOXITEMS_TO_DISPLAY
    for slot, button in ipairs(buttons) do
        local index = first+slot
        button.index = index
        button:SetShown(rows[index] ~= nil)
        button:SetChecked(selected[index] == true)
        button:SetEnabled(not batch and not nativeBusy and canOpen(rows[index]) == true)
        local row = rows[index]
        button.senderAction:SetShown(row and row.reply and not row.gm and M.name(row.sender) ~= nil and not batch)
    end
    openSelected:SetEnabled(not nativeBusy and (batch ~= nil or checked > 0))
    openSelected:SetText(batch and "Stop" or checked > 0 and ("Open Selected (%d)"):format(checked) or "Open Selected")
end

local function stop(message)
    if not batch then return end
    batch = nil
    runner:SetScript("OnUpdate",nil)
    if openSelected:IsVisible() then nativeOpenAll:Enable() end
    clearSelection()
    refresh()
    if message then M.say(message) end
end

-- A collection can shrink the active row or remove it. Any other inbox change makes
-- the remaining indices unsafe to use. Opening from the bottom keeps earlier indices stable.
local function collectResult(previous, current, index)
    local removed = #previous == #current + 1
    if not removed and #previous ~= #current then return "changed" end
    for i, row in ipairs(previous) do
        if i ~= index then
            local shift = removed and i > index and 1 or 0
            if not sameContents(row,current[i-shift]) then return "changed" end
        end
    end
    if removed then return "done" end
    local before, after = previous[index], current[index]
    if not sameMessage(before,after) or after.money > before.money or after.items > before.items then
        return "changed"
    end
    if after.money == 0 and after.items == 0 then return "done" end
    if after.money < before.money or after.items < before.items then return "partial" end
    return "waiting"
end

local function tick()
    if not InboxFrame:IsVisible() then return stop() end
    local now = GetTime()
    if now < batch.readyAt then return end
    if C_Mail.IsCommandPending() then
        if now >= batch.deadline then stop("Mail is still busy. Check the inbox before retrying.") end
        return
    end

    local rows, index = snapshot(), batch.indices[batch.cursor]
    if not index then return stop(("Opened %d selected messages."):format(batch.opened)) end
    if batch.collecting then
        local result = collectResult(batch.expected,rows,index)
        if result == "changed" then return stop("The inbox changed. Recheck the remaining mail.") end
        if result == "waiting" then
            if now >= batch.deadline then stop("This mail could not finish opening. Check the inbox before retrying.") end
            return
        end
        batch.collecting = false
        batch.expected = rows
        if result == "done" then
            batch.cursor = batch.cursor+1
            batch.opened = batch.opened+1
            batch.readyAt = now + .25
            return
        end
    elseif not sameInbox(batch.expected,rows) then
        return stop("The inbox changed. Recheck the remaining mail.")
    end

    if not canOpen(rows[index]) then
        batch.cursor = batch.cursor+1
    elseif rows[index].money > 0 or rows[index].items > 0 then
        batch.collecting = true
        batch.deadline = now+6
        AutoLootMailItem(index)
        if not batch then return end
    else
        GetInboxText(index)
        if not batch then return end
        batch.cursor = batch.cursor+1
        batch.opened = batch.opened+1
        batch.deadline = now+6
    end
    batch.readyAt = now+.25
end

local function start()
    if batch then return stop("Stopped opening selected mail.") end
    if not InboxFrame:IsVisible() or not nativeOpenAll:IsEnabled() or C_Mail.IsCommandPending() then return end
    local rows = snapshot()
    if not baseline or not sameInbox(baseline,rows) then return refresh(rows) end
    local indices = {}
    for index in pairs(selected) do
        if canOpen(rows[index]) then indices[#indices+1] = index end
    end
    if #indices == 0 then return end
    table.sort(indices,function(a,b) return a>b end)
    local now=GetTime()
    batch = {indices=indices, cursor=1, opened=0, readyAt=now, deadline=now+6, expected=rows}
    nativeOpenAll:Disable()
    refresh(rows)
    runner:SetScript("OnUpdate",tick)
    tick()
end

function M.bookClosed()
    stop()
    clearSelection()
    refresh({})
end

function M.inboxEvent(event)
    if event == "MAIL_FAILED" then stop("Opening stopped after a mail error. Check the inbox before retrying.")
    elseif event == "MAIL_INBOX_UPDATE" or event == "MAIL_SHOW" then refresh() end
end
local function alignPageArrow(arrow, side, description, height)
    if not arrow then return end
    arrow:ClearAllPoints()
    arrow:SetPoint(side, InboxFrame, "BOTTOM"..side, side == "LEFT" and 14 or -14, height)
    for _, region in ipairs({arrow:GetRegions()}) do
        if region:IsObjectType("FontString") then region:Hide() end
    end
    arrow:HookScript("OnEnter",function(self)
        GameTooltip:SetOwner(self,"ANCHOR_TOP")
        GameTooltip:SetText(description)
        GameTooltip:Show()
    end)
    arrow:HookScript("OnLeave",function() GameTooltip:Hide() end)
end

function M.attachInbox()
    nativeOpenAll = InboxFrame.OpenAllMail or OpenAllMail
    if not nativeOpenAll then return end
    runner = CreateFrame("Frame",nil,InboxFrame)

    local footerY, buttonHeight = 27, 22
    local selectedWidth, allWidth, buttonGap = 128, 88, 8
    nativeOpenAll:ClearAllPoints()
    nativeOpenAll:SetSize(allWidth,buttonHeight)
    nativeOpenAll:SetPoint("CENTER",InboxFrame,"BOTTOM",(selectedWidth+buttonGap)/2,footerY)
    openSelected = CreateFrame("Button","TidyMailOpenSelected",InboxFrame,"UIPanelButtonTemplate")
    openSelected:SetSize(selectedWidth,buttonHeight)
    openSelected:SetPoint("CENTER",InboxFrame,"BOTTOM",-(allWidth+buttonGap)/2,footerY)
    alignPageArrow(InboxFrame.PrevPageButton,"LEFT","Previous page",footerY)
    alignPageArrow(InboxFrame.NextPageButton,"RIGHT","Next page",footerY)
    if InboxCurrentPage then
        InboxCurrentPage:ClearAllPoints()
        InboxCurrentPage:SetPoint("BOTTOM",InboxFrame,"BOTTOM",0,3)
        InboxCurrentPage:SetFontObject(GameFontHighlightSmall)
    end
    openSelected:SetScript("OnClick",start)
    nativeOpenAll:HookScript("OnClick",function() clearSelection() refresh() end)
    hooksecurefunc(nativeOpenAll,"StopOpening",function() if not batch then refresh() end end)

    for slot=1,INBOXITEMS_TO_DISPLAY do
        local row = _G["MailItem"..slot]
        local subject = _G["MailItem"..slot.."Subject"]
        local sender = _G["MailItem"..slot.."Sender"]
        subject:SetWidth(row:GetWidth()-72)

        local box = CreateFrame("CheckButton","TidyMailSelect"..slot,row,"UICheckButtonTemplate")
        box:SetPoint("BOTTOMRIGHT",row,"BOTTOMRIGHT",-1,1)
        box:SetSize(23,23)
        box:SetScript("OnClick",function(self)
            if batch or not nativeOpenAll:IsEnabled() then return refresh() end
            local rows = snapshot()
            if baseline and not sameInbox(baseline,rows) then clearSelection() return refresh(rows) end
            if canOpen(rows[self.index]) then
                selected[self.index] = self:GetChecked() and true or nil
                baseline = next(selected) and rows or nil
            end
            refresh(rows)
        end)
        box:SetScript("OnEnter",function(self)
            GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
            GameTooltip:SetText(self:IsEnabled() and "Select mail to open" or "Open this message individually")
            GameTooltip:Show()
        end)
        box:SetScript("OnLeave",function() GameTooltip:Hide() end)

        local addSender = CreateFrame("Button","TidyMailMailSender"..slot,row)
        addSender:SetAllPoints(sender)
        addSender:RegisterForClicks("RightButtonUp")
        addSender:SetScript("OnClick",function()
            local name = M.sender(box.index)
            if not batch and name then M.saveContact(name,true) end
        end)
        addSender:SetScript("OnEnter",function(self)
            GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
            GameTooltip:SetText("Right-click to add sender to Contacts")
            GameTooltip:Show()
        end)
        addSender:SetScript("OnLeave",function() GameTooltip:Hide() end)
        box.senderAction = addSender
        buttons[slot] = box
    end

    hooksecurefunc(InboxFrame,"Update",function() refresh() end)
    InboxFrame:HookScript("OnShow",function() refresh() end)
    InboxFrame:HookScript("OnHide",function()
        stop()
        nativeOpenAll:Enable()
    end)
    refresh({})
end
