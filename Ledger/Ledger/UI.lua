--[[
	Ledger - UI.lua
	1. The on-screen counter ("coin earned" since you pressed reset).
	2. The Ledger window: pick a character and a period, see totals per category
	   and every line with its details. Loot and Runs are views in the same window.
]]

local ADDON, ns = ...

local settings
local BACKDROP = {
	bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
	edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
	tile = true, tileSize = 16, edgeSize = 16,
	insets = { left = 4, right = 4, top = 4, bottom = 4 },
}

-- the chosen button glows with white text; the others stay normal and clickable
-- (v2.1: before, the chosen one was disabled, which looked greyed out / broken)
local function MarkSelected(button, selected)
	button:SetEnabled(true)
	if selected then
		button:LockHighlight()
		button:SetNormalFontObject("GameFontHighlight")
	else
		button:UnlockHighlight()
		button:SetNormalFontObject("GameFontNormal")
	end
end

local function SavePosition(frame, key)
	local point, _, relPoint, x, y = frame:GetPoint()
	settings[key] = { point, relPoint, x, y }
end

local function LoadPosition(frame, key, default)
	frame:ClearAllPoints()
	local p = settings[key]
	if p then
		frame:SetPoint(p[1], UIParent, p[2], p[3], p[4])
	else
		frame:SetPoint(unpack(default))
	end
end

local function Duration(seconds)
	seconds = max(0, floor(seconds))
	local h, m = floor(seconds / 3600), floor(seconds % 3600 / 60)
	if h > 0 then
		return format("%dh %02dm", h, m)
	end
	return format("%dm", m)
end


--[[ 1. Counter ]]--

local counter = CreateFrame("Button", "LedgerCounter", UIParent, "BackdropTemplate")
counter:SetSize(210, 58)
counter:SetFrameStrata("MEDIUM")
counter:SetClampedToScreen(true)
counter:SetMovable(true)
counter:EnableMouse(true)
counter:RegisterForDrag("LeftButton")
counter:RegisterForClicks("LeftButtonUp", "RightButtonUp")
counter:SetBackdrop(BACKDROP)
counter:SetBackdropColor(0, 0, 0, 0.75)
counter:SetBackdropBorderColor(0.8, 0.65, 0.2, 0.9)
counter:Hide()

local coin = counter:CreateTexture(nil, "ARTWORK")
coin:SetTexture("Interface\\MoneyFrame\\UI-GoldIcon")
coin:SetSize(18, 18)
coin:SetPoint("TOPLEFT", 10, -10)

counter.earned = counter:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
counter.earned:SetJustifyH("LEFT")
local EARNED_FONT, _, EARNED_FLAGS = counter.earned:GetFont()

counter.line2 = counter:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
counter.line2:SetJustifyH("LEFT")

counter.current = counter:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
counter.current:SetJustifyH("LEFT")

counter.line3 = counter:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
counter.line3:SetJustifyH("LEFT")

local reset = CreateFrame("Button", nil, counter)
reset:SetSize(16, 16)
reset:SetPoint("TOPRIGHT", -8, -9)
reset:SetNormalTexture("Interface\\Buttons\\UI-RefreshButton")
reset:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
reset:SetScript("OnClick", function()
	ns.ResetCounter()
	ns.Print("counter reset.")
end)
reset:SetScript("OnEnter", function(self)
	GameTooltip:SetOwner(self, "ANCHOR_TOP")
	GameTooltip:SetText("Reset counter")
	GameTooltip:AddLine("Start counting from zero (for a new farm or dungeon run). The Ledger keeps everything.", 1, 1, 1, true)
	GameTooltip:Show()
end)
reset:SetScript("OnLeave", GameTooltip_Hide)

function ns.UpdateCounter()
	local char = ns.Char and ns.me and ns.Char()
	if not char or not counter:IsShown() then
		return
	end
	local o = settings or {}
	local function On(key) return o[key] ~= false end
	local c = char.counter
	local elapsed = time() - (c.start or time())
	local net = c.earned - c.spent
	local perHour = elapsed >= 60 and (c.earned / elapsed * 3600) or 0

	-- which parts to show (each can be turned off in Options > AddOns > Ledger)
	local parts2, partsCur, parts3 = {}, {}, {}
	if On("showSpent") then tinsert(parts2, "|cffff7070Spent|r " .. ns.Money(c.spent)) end
	if On("showNet") then tinsert(parts2, "|cffffd100Net|r " .. ns.Money(net, true)) end
	if On("showCurrent") then
		-- the gold you have now (GetMoney can be 0 early at login: use the saved amount then)
		local money = GetMoney()
		if money == 0 and char.money then
			money = char.money
		end
		tinsert(partsCur, "|cffffd100Current|r " .. ns.Money(money))
	end
	if On("showTime") then tinsert(parts3, Duration(elapsed)) end
	if On("showPerHour") then tinsert(parts3, ns.Money(perHour) .. " / hour") end
	local showEarned, showIcon, showReset = On("showEarned"), On("showCoinIcon"), On("showResetButton")

	-- lay out top to bottom
	local size = o.earnedSize or 16
	counter.earned:SetFont(EARNED_FONT, size, EARNED_FLAGS)
	local pad, y, width = 9, -9, 0
	local left = pad
	coin:SetShown(showEarned and showIcon)
	reset:SetShown(showReset)
	counter.earned:SetShown(showEarned)
	if showEarned then
		if showIcon then
			coin:SetSize(size + 2, size + 2)
			coin:ClearAllPoints()
			coin:SetPoint("TOPLEFT", pad, y)
			left = pad + size + 8
		end
		counter.earned:ClearAllPoints()
		counter.earned:SetPoint("TOPLEFT", left, y - 1)
		counter.earned:SetText(ns.Money(c.earned))
		width = left + counter.earned:GetStringWidth() + (showReset and 26 or 0)
		y = y - max(size + 2, showReset and 16 or 0) - 4
	end
	for _, line in ipairs({ { counter.line2, parts2 }, { counter.current, partsCur }, { counter.line3, parts3 } }) do
		local fs, parts = line[1], line[2]
		fs:SetShown(#parts > 0)
		if #parts > 0 then
			fs:ClearAllPoints()
			fs:SetPoint("TOPLEFT", pad, y)
			fs:SetText(table.concat(parts, "   "))
			width = max(width, pad + fs:GetStringWidth() + ((not showEarned and showReset and fs == counter.line2) and 26 or 0))
			y = y - fs:GetStringHeight() - 3
		end
	end
	if not showEarned and #parts2 == 0 and #partsCur == 0 and #parts3 == 0 then
		counter.line2:Show()
		counter.line2:ClearAllPoints()
		counter.line2:SetPoint("TOPLEFT", pad, y)
		counter.line2:SetText("|cff999999(all parts hidden)|r")
		width = pad + counter.line2:GetStringWidth() + 26
		y = y - 16
	end
	counter:SetWidth(max(60, width + pad))
	counter:SetHeight(-y + 6)
end
ns.OnRecorded = function()
	ns.UpdateCounter()
	if ns.RefreshLedger then
		ns.RefreshLedger()
	end
end

counter:SetScript("OnDragStart", function(self)
	if settings and settings.lockCounter then
		return
	end
	self:StartMoving()
end)
counter:SetScript("OnDragStop", function(self)
	self.dragEnd = GetTime()
	self:StopMovingOrSizing()
	SavePosition(self, "counterPos")
end)
counter:SetScript("OnClick", function(self, button)
	if self.dragEnd and GetTime() - self.dragEnd < 0.3 then
		return -- that was a drag, not a click
	end
	if button == "LeftButton" then
		ns.ToggleLedger()
	end
end)
counter:SetScript("OnEnter", function(self)
	if settings and settings.counterTooltip == false then
		return
	end
	GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
	GameTooltip:SetText("Coin earned")
	GameTooltip:AddLine("Gold earned and spent since you last pressed reset (the circle arrow). Gold moved between your own characters or banks isn't counted.", 1, 1, 1, true)
	GameTooltip:AddLine(" ")
	GameTooltip:AddLine("Click: open the Ledger", 0.6, 0.8, 1)
	GameTooltip:AddLine("Ctrl + mouse wheel: bigger / smaller", 0.6, 0.8, 1)
	GameTooltip:AddLine(settings and settings.lockCounter and "Locked (unlock in Options > AddOns > Ledger)" or "Drag: move", 0.6, 0.8, 1)
	GameTooltip:Show()
end)
counter:SetScript("OnLeave", GameTooltip_Hide)

-- refresh the time and gold/hour every few seconds
local tick = 0
counter:SetScript("OnUpdate", function(_, elapsed)
	tick = tick + elapsed
	if tick > 5 then
		tick = 0
		ns.UpdateCounter()
	end
end)
counter:SetScript("OnShow", function() ns.UpdateCounter() end)

-- Ctrl + mouse wheel over the counter: make it bigger or smaller
-- the wheel is only taken while Ctrl is held, so camera zoom still works over the counter
counter:EnableMouseWheel(false)
counter:SetScript("OnEvent", function(self)
	self:EnableMouseWheel(IsControlKeyDown() and true or false)
end)
counter:HookScript("OnEnter", function(self)
	self:RegisterEvent("MODIFIER_STATE_CHANGED")
	self:EnableMouseWheel(IsControlKeyDown() and true or false)
end)
counter:HookScript("OnLeave", function(self)
	self:UnregisterEvent("MODIFIER_STATE_CHANGED")
	self:EnableMouseWheel(false)
end)
counter:SetScript("OnMouseWheel", function(_, delta)
	if not IsControlKeyDown() or not settings then
		return
	end
	settings.counterScale = max(0.5, min(2, floor(((settings.counterScale or 1) + delta * 0.05) * 20 + 0.5) / 20))
	ns.ApplyCounterSettings()
end)

-- used by the options page
ns.counter = counter
function ns.ResetCounterPosition()
	settings.counterPos = nil
	LoadPosition(counter, "counterPos", { "TOP", UIParent, "TOP", 0, -120 })
end
function ns.ApplyCounterSettings()
	counter:SetShown(settings.showCounter)
	counter:SetScale(settings.counterScale or 1)
	counter:SetBackdropColor(0, 0, 0, settings.counterAlpha or 0.75)
	counter:SetBackdropBorderColor(0.8, 0.65, 0.2, (settings.counterAlpha or 0.75) > 0.05 and 0.9 or 0)
	ns.UpdateCounter()
end


--[[ 2. Ledger window ]]--

local ROWS = 16
local ROW_HEIGHT = 18

local ledger = CreateFrame("Frame", "LedgerFrame", UIParent, "BackdropTemplate")
ledger:SetSize(860, 520)
ledger:SetFrameStrata("HIGH")
ledger:SetToplevel(true)
ledger:SetClampedToScreen(true)
ledger:SetMovable(true)
ledger:EnableMouse(true)
ledger:RegisterForDrag("LeftButton")
ledger:SetBackdrop(BACKDROP)
ledger:SetBackdropColor(0.05, 0.05, 0.05, 0.95)
ledger:SetBackdropBorderColor(0.8, 0.65, 0.2, 1)
ledger:Hide()
tinsert(UISpecialFrames, "LedgerFrame")
ledger:SetScript("OnDragStart", ledger.StartMoving)
ledger:SetScript("OnDragStop", function(self)
	self:StopMovingOrSizing()
	SavePosition(self, "ledgerPos")
end)

-- resize grip (bottom right): dragging it changes the window's scale, so the
-- lists, buttons and text all grow and shrink together. The top-left corner stays put.
do
	local grip = CreateFrame("Button", nil, ledger)
	grip:SetSize(16, 16)
	grip:SetPoint("BOTTOMRIGHT", -3, 3)
	grip:SetFrameLevel(ledger:GetFrameLevel() + 20)
	grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
	grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
	grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
	local startX, startWidth, startScale, left, top
	local function Resizing()
		local x = GetCursorPosition()
		local scale = startScale * (startWidth + (x - startX)) / startWidth
		scale = max(0.5, min(2, floor(scale * 100 + 0.5) / 100))
		ledger:SetScale(scale)
		local eff = ledger:GetEffectiveScale()
		ledger:ClearAllPoints()
		ledger:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left / eff, top / eff)
		settings.ledgerScale = scale
	end
	grip:SetScript("OnMouseDown", function()
		local eff = ledger:GetEffectiveScale()
		startX = GetCursorPosition()
		startWidth = ledger:GetWidth() * eff
		startScale = ledger:GetScale()
		left, top = ledger:GetLeft() * eff, ledger:GetTop() * eff
		grip:SetScript("OnUpdate", Resizing)
	end)
	grip:SetScript("OnMouseUp", function()
		grip:SetScript("OnUpdate", nil)
		SavePosition(ledger, "ledgerPos")
	end)
	grip:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText("Drag to resize")
		GameTooltip:Show()
	end)
	grip:SetScript("OnLeave", GameTooltip_Hide)
end

-- mode: "gold" (where gold came from and went), "loot" (the loot table) or "runs" (dungeons)
ledger.view = { char = nil, period = "today", cat = nil, sign = nil, offset = 0,
	mode = "gold", mob = nil, dungeon = nil, lootOffset = 0, mobOffset = 0 }

local title = ledger:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
title:SetPoint("TOPLEFT", 14, -12)
title:SetText("Ledger")

local close = CreateFrame("Button", nil, ledger, "UIPanelCloseButton")
close:SetPoint("TOPRIGHT", 2, 2)

-- Gold / Loot / Runs buttons
local modeButtons = {}
do
	local last = title
	for _, m in ipairs({ { "gold", "Gold" }, { "loot", "Loot" }, { "runs", "Runs" } }) do
		local b = CreateFrame("Button", nil, ledger, "UIPanelButtonTemplate")
		b:SetSize(64, 22)
		b:SetText(m[2])
		b:SetPoint("LEFT", last, "RIGHT", last == title and 14 or 2, 0)
		b:SetScript("OnClick", function()
			ledger.view.mode = m[1]
			ledger.view.lootOffset, ledger.view.mobOffset = 0, 0 -- Loot and Runs share their lists
			ns.RefreshLedger()
		end)
		modeButtons[m[1]] = b
		last = b
	end
end

-- character picker
local charButton = CreateFrame("Button", nil, ledger, "UIPanelButtonTemplate")
charButton:SetSize(170, 22)
charButton:SetPoint("LEFT", modeButtons.runs, "RIGHT", 12, 0)

-- period buttons
local periodButtons = {}
local prev
for _, period in ipairs(ns.Periods) do
	local b = CreateFrame("Button", nil, ledger, "UIPanelButtonTemplate")
	b:SetSize(96, 22)
	b:SetText(period.label)
	if prev then
		b:SetPoint("LEFT", prev, "RIGHT", 4, 0)
	else
		b:SetPoint("TOPLEFT", 14, -40)
	end
	b:SetScript("OnClick", function()
		ledger.view.period = period.key
		ledger.view.offset = 0
		ns.RefreshLedger()
	end)
	periodButtons[period.key] = b
	prev = b
end

-- summary line
local summary = ledger:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
summary:SetPoint("TOPLEFT", 16, -72)
summary:SetPoint("RIGHT", -16, 0)
summary:SetJustifyH("LEFT")

-- search box (top right)
local search = CreateFrame("EditBox", "LedgerSearchBox", ledger, "SearchBoxTemplate")
search:SetSize(180, 20)
search:SetPoint("TOPRIGHT", -36, -13)
search:HookScript("OnTextChanged", function(self)
	local text = strtrim(self:GetText() or ""):lower()
	if text ~= (ledger.view.search or "") then
		ledger.view.search = text
		ledger.view.offset = 0
		ledger.view.lootOffset = 0
		if text ~= "" then
			ledger.view.mob, ledger.view.dungeon = nil, nil -- searching an item looks at every mob
			ledger.view.cat, ledger.view.sign = nil, nil -- and every category
		end
		ns.RefreshLedger()
	end
end)
search:HookScript("OnEnter", function(self)
	GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
	GameTooltip:SetText("Search")
	if ledger.view.mode == "loot" then
		GameTooltip:AddLine("Type an item name (for example silk) to see which mobs dropped the most of it, or a mob or zone name. Searches the period you picked; choose All time for everything.", 1, 1, 1, true)
	elseif ledger.view.mode == "runs" then
		GameTooltip:AddLine("Find runs by dungeon or character. Searches the period you picked; choose All time for everything.", 1, 1, 1, true)
	else
		GameTooltip:AddLine("Find lines by item, player, sender, zone, quest, category or character. Searches the period you picked; choose All time to search everything.", 1, 1, 1, true)
	end
	GameTooltip:Show()
end)
search:HookScript("OnLeave", GameTooltip_Hide)

-- plain text of a line, for searching (links and colours removed)
local function PlainText(entry, charKey)
	local text = (entry.d or "")
		:gsub("|T.-|t", "") -- coin pictures: their file names matched "silver", "copper", "icon"
		:gsub("|c[nN][^:]*:", "")
		:gsub("|c%x%x%x%x%x%x%x%x", "")
		:gsub("|H.-|h", "")
		:gsub("|[hr]", "")
	local char = LedgerDB.chars[charKey]
	return (text .. " " .. ns.CategoryLabel(entry.c, entry.a) .. " " .. (char and char.name or "")):lower()
end

-- every word typed must be in the text, in any order ("bar copper" finds Copper Bar)
local function Match(text, query)
	for word in query:gmatch("%S+") do
		if not text:find(word, 1, true) then
			return false
		end
	end
	return true
end

-- nothing found: up to two buttons that jump to where the matches are
local function HintButtons(panel)
	local buttons = {}
	for i = 1, 2 do
		local b = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
		b:SetSize(400, 24)
		b:SetPoint("CENTER", 0, -30 - (i - 1) * 28)
		b:SetScript("OnClick", function(self)
			local view, to = ledger.view, self.target
			view.mode, view.period, view.char = to.mode, "all", to.char
			view.mob, view.cat, view.sign = nil, nil, nil
			view.offset, view.lootOffset = 0, 0
			ns.RefreshLedger()
		end)
		b:Hide()
		buttons[i] = b
	end
	return buttons
end

local rangeText = ledger:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
rangeText:SetPoint("LEFT", charButton, "RIGHT", 12, 0)

-- left: categories
local catPanel = CreateFrame("Frame", nil, ledger, "BackdropTemplate")
catPanel:SetPoint("TOPLEFT", 12, -94)
catPanel:SetSize(230, 382)
catPanel:SetBackdrop(BACKDROP)
catPanel:SetBackdropColor(0, 0, 0, 0.4)
catPanel:SetBackdropBorderColor(0.4, 0.4, 0.4, 1)

local catRows = {}
local function CatRow(i)
	local row = catRows[i]
	if not row then
		row = CreateFrame("Button", nil, catPanel)
		row:SetSize(214, 18)
		row:SetPoint("TOPLEFT", 8, -8 - (i - 1) * 19)
		row.label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		row.label:SetPoint("LEFT")
		row.amount = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		row.amount:SetPoint("RIGHT")
		row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
		row.selected = row:CreateTexture(nil, "BACKGROUND")
		row.selected:SetAllPoints()
		row.selected:SetColorTexture(1, 0.82, 0, 0.15)
		row:SetScript("OnClick", function(self)
			local view = ledger.view
			if not self.cat or (view.cat == self.cat and view.sign == self.sign) then
				view.cat, view.sign = nil, nil -- click again (or a heading) to show everything
			else
				view.cat, view.sign = self.cat, self.sign
			end
			view.offset = 0
			ns.RefreshLedger()
		end)
		catRows[i] = row
	end
	return row
end

-- right: detail list
local listPanel = CreateFrame("Frame", nil, ledger, "BackdropTemplate")
listPanel:SetPoint("TOPLEFT", catPanel, "TOPRIGHT", 6, 0)
listPanel:SetPoint("BOTTOMRIGHT", -12, 16)
listPanel:SetBackdrop(BACKDROP)
listPanel:SetBackdropColor(0, 0, 0, 0.4)
listPanel:SetBackdropBorderColor(0.4, 0.4, 0.4, 1)
listPanel:EnableMouseWheel(true)

local listHeader = listPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
listHeader:SetPoint("TOPLEFT", 10, -8)

local pageText = listPanel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
pageText:SetPoint("BOTTOMRIGHT", -10, 8)

local scroll = CreateFrame("Slider", nil, listPanel)
scroll:SetOrientation("VERTICAL")
scroll:SetPoint("TOPRIGHT", -6, -26)
scroll:SetPoint("BOTTOMRIGHT", -6, 24)
scroll:SetWidth(12)
scroll:SetThumbTexture("Interface\\Buttons\\UI-ScrollBar-Knob")
local track = scroll:CreateTexture(nil, "BACKGROUND")
track:SetAllPoints()
track:SetColorTexture(1, 1, 1, 0.06)
scroll:SetValueStep(1)
scroll:SetObeyStepOnDrag(true)
scroll:SetScript("OnValueChanged", function(_, value)
	value = floor(value + 0.5)
	if value ~= ledger.view.offset then
		ledger.view.offset = value
		ns.RefreshLedger(true)
	end
end)

listPanel:SetScript("OnMouseWheel", function(_, delta)
	local lo, hi = scroll:GetMinMaxValues()
	scroll:SetValue(max(lo, min(hi, ledger.view.offset - delta * 3)))
end)

local listRows = {}
for i = 1, ROWS do
	local row = CreateFrame("Frame", nil, listPanel)
	row:SetHeight(ROW_HEIGHT)
	row:SetPoint("TOPLEFT", 8, -24 - (i - 1) * (ROW_HEIGHT + 3))
	row:SetPoint("RIGHT", scroll, "LEFT", -6, 0)
	row:EnableMouse(true)

	row.bg = row:CreateTexture(nil, "BACKGROUND")
	row.bg:SetAllPoints()
	row.bg:SetColorTexture(1, 1, 1, i % 2 == 0 and 0.04 or 0)

	row.when = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	row.when:SetPoint("LEFT", 2, 0)
	row.when:SetWidth(78)
	row.when:SetJustifyH("LEFT")

	row.amount = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	row.amount:SetPoint("RIGHT", -2, 0)
	row.amount:SetJustifyH("RIGHT")

	row.detail = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	row.detail:SetPoint("LEFT", row.when, "RIGHT", 4, 0)
	row.detail:SetPoint("RIGHT", row.amount, "LEFT", -8, 0)
	row.detail:SetJustifyH("LEFT")
	row.detail:SetWordWrap(false)

	row:SetScript("OnEnter", function(self)
		if not self.entry then
			return
		end
		local e = self.entry
		GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
		GameTooltip:SetText(ns.CategoryLabel(e.c, e.a))
		GameTooltip:AddLine(e.d, 1, 1, 1, true)
		GameTooltip:AddLine(" ")
		GameTooltip:AddDoubleLine("Amount", ns.Money(e.a, true), 0.8, 0.8, 0.8, 1, 1, 1)
		if e.n and e.n > 1 then
			GameTooltip:AddDoubleLine("Times", tostring(e.n), 0.8, 0.8, 0.8, 1, 1, 1)
		end
		GameTooltip:AddDoubleLine("When", date("%Y-%m-%d %H:%M", e.t), 0.8, 0.8, 0.8, 1, 1, 1)
		GameTooltip:AddDoubleLine("Character", ns.ClassColored(LedgerDB.chars[self.charKey]), 0.8, 0.8, 0.8, 1, 1, 1)
		GameTooltip:Show()
	end)
	row:SetScript("OnLeave", GameTooltip_Hide)
	listRows[i] = row
end

local empty = listPanel:CreateFontString(nil, "OVERLAY", "GameFontDisable")
empty:SetPoint("CENTER")
empty:SetText("Nothing recorded for this period yet.")
local goldHints = HintButtons(listPanel)

-- under the categories: clear old data
local clearButton = CreateFrame("Button", nil, ledger, "UIPanelButtonTemplate")
clearButton:SetSize(140, 22)
clearButton:SetPoint("TOPLEFT", catPanel, "BOTTOMLEFT", 0, -4)
clearButton:SetText("Clear old data...")
clearButton:SetScript("OnClick", function() ns.ShowClear() end)


--[[ 3. Loot view (shares the window's period buttons and search box) ]]--

local MIN_CORPSES = 5   -- fewer than this: the drop rate is a guess, so rank it lower
local MOB_ROWS = 19

local function Panel()
	local p = CreateFrame("Frame", nil, ledger, "BackdropTemplate")
	p:SetBackdrop(BACKDROP)
	p:SetBackdropColor(0, 0, 0, 0.4)
	p:SetBackdropBorderColor(0.4, 0.4, 0.4, 1)
	p:Hide()
	p:EnableMouseWheel(true)
	return p
end

-- left: mobs in this period
local mobPanel = Panel()
mobPanel:SetAllPoints(catPanel)
local mobRows = {}
for i = 1, MOB_ROWS do
	local row = CreateFrame("Button", nil, mobPanel)
	row:SetSize(214, 18)
	row:SetPoint("TOPLEFT", 8, -8 - (i - 1) * 19)
	row.label = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	row.label:SetPoint("LEFT")
	row.label:SetPoint("RIGHT", -36, 0)
	row.label:SetJustifyH("LEFT")
	row.label:SetWordWrap(false)
	row.count = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	row.count:SetPoint("RIGHT")
	row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
	row.selected = row:CreateTexture(nil, "BACKGROUND")
	row.selected:SetAllPoints()
	row.selected:SetColorTexture(1, 0.82, 0, 0.15)
	row:SetScript("OnClick", function(self)
		local view = ledger.view
		if view.mode == "runs" then
			view.dungeon = (self.dungeon ~= view.dungeon) and self.dungeon or nil
			view.lootOffset = 0
			ns.RefreshLedger()
			return
		end
		view.mob = (self.mob ~= view.mob) and self.mob or nil
		view.lootOffset = 0
		if view.mob and view.search and view.search ~= "" then
			search:SetText("") -- picking a mob shows all of its drops
		end
		ns.RefreshLedger()
	end)
	row:SetScript("OnEnter", function(self)
		if self.dungeon then
			ns.DungeonTooltip(self)
			return
		end
		if not self.mob then
			return
		end
		local t = self.data
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:SetText(ns.MobName(self.mob))
		if ns.MobZone(self.mob) ~= "" then
			GameTooltip:AddLine(ns.MobZone(self.mob), 0.7, 0.7, 0.7)
		end
		GameTooltip:AddDoubleLine("Looted", tostring(t.k), 0.8, 0.8, 0.8, 1, 1, 1)
		GameTooltip:AddDoubleLine("Items taken", tostring(t.n), 0.8, 0.8, 0.8, 1, 1, 1)
		GameTooltip:AddDoubleLine("Coin", ns.Money(t.c), 0.8, 0.8, 0.8, 1, 1, 1)
		GameTooltip:AddDoubleLine("Items sold for", ns.Money(t.v), 0.8, 0.8, 0.8, 1, 1, 1)
		GameTooltip:AddLine("Click to see everything it dropped.", 0.6, 0.8, 1)
		GameTooltip:Show()
	end)
	row:SetScript("OnLeave", GameTooltip_Hide)
	mobRows[i] = row
end

-- right: the table
local lootPanel = Panel()
lootPanel:SetAllPoints(listPanel)

local lootHeader = lootPanel:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
lootHeader:SetPoint("TOPLEFT", 10, -8)
lootHeader:SetPoint("RIGHT", -10, 0)
lootHeader:SetJustifyH("LEFT")
lootHeader:SetWordWrap(false)

local lootPage = lootPanel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
lootPage:SetPoint("BOTTOMRIGHT", -10, 8)

local lootEmpty = lootPanel:CreateFontString(nil, "OVERLAY", "GameFontDisable")
lootEmpty:SetPoint("CENTER")
lootEmpty:SetWidth(420)
local lootHints = HintButtons(lootPanel)

local lootScroll = CreateFrame("Slider", nil, lootPanel)
lootScroll:SetOrientation("VERTICAL")
lootScroll:SetPoint("TOPRIGHT", -6, -44)
lootScroll:SetPoint("BOTTOMRIGHT", -6, 24)
lootScroll:SetWidth(12)
lootScroll:SetThumbTexture("Interface\\Buttons\\UI-ScrollBar-Knob")
do
	local t = lootScroll:CreateTexture(nil, "BACKGROUND")
	t:SetAllPoints()
	t:SetColorTexture(1, 1, 1, 0.06)
end
lootScroll:SetValueStep(1)
lootScroll:SetObeyStepOnDrag(true)
lootScroll:SetScript("OnValueChanged", function(_, value)
	value = floor(value + 0.5)
	if value ~= ledger.view.lootOffset then
		ledger.view.lootOffset = value
		ns.RefreshLedger(true)
	end
end)
lootPanel:SetScript("OnMouseWheel", function(_, delta)
	local lo, hi = lootScroll:GetMinMaxValues()
	lootScroll:SetValue(max(lo, min(hi, ledger.view.lootOffset - delta * 3)))
end)
mobPanel:SetScript("OnMouseWheel", function(_, delta)
	ledger.view.mobOffset = max(0, ledger.view.mobOffset - delta * 3)
	ns.RefreshLedger()
end)

-- columns: a wide name column, then four on the right
local COL_WIDTHS = { 62, 70, 96, 116 }
local function Columns(parent, font)
	local cols, right = {}, nil
	for c = #COL_WIDTHS, 1, -1 do
		local fs = parent:CreateFontString(nil, "OVERLAY", font)
		fs:SetWidth(COL_WIDTHS[c])
		fs:SetJustifyH("RIGHT")
		fs:SetWordWrap(false)
		if right then
			fs:SetPoint("RIGHT", right, "LEFT", -4, 0)
		else
			fs:SetPoint("RIGHT", -2, 0)
		end
		cols[c] = fs
		right = fs
	end
	local name = parent:CreateFontString(nil, "OVERLAY", font)
	name:SetPoint("LEFT", 2, 0)
	name:SetPoint("RIGHT", cols[1], "LEFT", -6, 0)
	name:SetJustifyH("LEFT")
	name:SetWordWrap(false)
	return name, cols
end

local colHeader = CreateFrame("Frame", nil, lootPanel)
colHeader:SetHeight(16)
colHeader:SetPoint("TOPLEFT", 8, -24)
colHeader:SetPoint("RIGHT", lootScroll, "LEFT", -6, 0)
colHeader.name, colHeader.cols = Columns(colHeader, "GameFontNormalSmall")

local lootRows = {}
for i = 1, ROWS do
	local row = CreateFrame("Button", nil, lootPanel)
	row:SetHeight(ROW_HEIGHT)
	row:SetPoint("TOPLEFT", 8, -44 - (i - 1) * (ROW_HEIGHT + 2))
	row:SetPoint("RIGHT", lootScroll, "LEFT", -6, 0)
	row.bg = row:CreateTexture(nil, "BACKGROUND")
	row.bg:SetAllPoints()
	row.bg:SetColorTexture(1, 1, 1, i % 2 == 0 and 0.04 or 0)
	row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
	row.name, row.cols = Columns(row, "GameFontHighlightSmall")
	row:SetScript("OnClick", function(self)
		local d = self.data
		if not d then
			return
		end
		if d.kind == "item" then
			local item = ns.LootItem(d.id)
			search:SetText(item and item.n or "") -- shows who drops it
		elseif d.kind == "mob" then
			ledger.view.mob = d.key
			ledger.view.lootOffset = 0
			search:SetText("")
			ns.RefreshLedger()
		elseif d.kind == "run" then
			ledger.view.dungeon = (d.run.z ~= ledger.view.dungeon) and d.run.z or nil
			ledger.view.lootOffset = 0
			ns.RefreshLedger()
		end
	end)
	row:SetScript("OnEnter", function(self)
		local d = self.data
		if not d then
			return
		end
		GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
		if d.kind == "item" then
			local item = ns.LootItem(d.id)
			if item and item.l then
				GameTooltip:SetHyperlink(item.l)
			else
				GameTooltip:SetText(item and item.n or "?")
			end
			GameTooltip:AddLine(" ")
			GameTooltip:AddDoubleLine("Looted", tostring(d.n), 0.8, 0.8, 0.8, 1, 1, 1)
			GameTooltip:AddDoubleLine("Sold", d.s .. " for " .. ns.Money(d.v), 0.8, 0.8, 0.8, 1, 1, 1)
			if d.n > d.s and item and item.p and item.p > 0 then
				GameTooltip:AddDoubleLine("Not sold yet", (d.n - d.s) .. " (vendor " .. ns.Money((d.n - d.s) * item.p) .. ")", 0.8, 0.8, 0.8, 1, 1, 1)
			end
			for i, top in ipairs(d.top or {}) do
				if i > 3 then break end
				GameTooltip:AddDoubleLine(i == 1 and "Dropped most by" or " ", ns.MobName(top[1]) .. " (" .. top[2] .. ")", 0.8, 0.8, 0.8, 1, 1, 1)
			end
			GameTooltip:AddLine("Click: who drops it", 0.6, 0.8, 1)
		elseif d.kind == "run" then
			local run = d.run
			GameTooltip:SetText(run.z)
			GameTooltip:AddLine(ns.ClassColored(ns.Char(d.char)) .. "  " .. date("%Y-%m-%d %H:%M", run.t), 0.7, 0.7, 0.7)
			GameTooltip:AddDoubleLine("Time inside", Duration(d.seconds) .. (d.now and " so far (still inside)" or ""), 0.8, 0.8, 0.8, 1, 1, 1)
			GameTooltip:AddDoubleLine("Coin (yours + group share)", ns.Money(run.c), 0.8, 0.8, 0.8, 1, 1, 1)
			GameTooltip:AddDoubleLine("Items taken", run.n .. " (vendor " .. ns.Money(run.v) .. ")", 0.8, 0.8, 0.8, 1, 1, 1)
			GameTooltip:AddDoubleLine("Corpses you looted", tostring(run.k), 0.8, 0.8, 0.8, 1, 1, 1)
			GameTooltip:AddLine("Click: only this dungeon / all of them", 0.6, 0.8, 1)
		else
			GameTooltip:SetText(ns.MobName(d.key))
			if ns.MobZone(d.key) ~= "" then
				GameTooltip:AddLine(ns.MobZone(d.key), 0.7, 0.7, 0.7)
			end
			GameTooltip:AddDoubleLine("Looted", tostring(d.k), 0.8, 0.8, 0.8, 1, 1, 1)
			GameTooltip:AddDoubleLine("Dropped", tostring(d.n), 0.8, 0.8, 0.8, 1, 1, 1)
			if d.k < MIN_CORPSES then
				GameTooltip:AddLine("Only " .. d.k .. " looted: the rate is a rough guess until " .. MIN_CORPSES .. ".", 1, 0.6, 0.3, true)
			end
			GameTooltip:AddLine("Click: everything it dropped", 0.6, 0.8, 1)
		end
		GameTooltip:Show()
	end)
	row:SetScript("OnLeave", GameTooltip_Hide)
	lootRows[i] = row
end

local function Rate(n, k)
	if not k or k <= 0 then
		return "-"
	end
	local r = n / k
	return r >= 10 and format("%.0f", r) or format("%.2f", r)
end

local function ItemText(id)
	local item = ns.LootItem(id)
	return item and (item.l or item.n) or ("item " .. id)
end

local function Unsold(id, n, s)
	local item = ns.LootItem(id)
	if n > s and item and item.p and item.p > 0 then
		return "|cff999999~" .. ns.Money((n - s) * item.p) .. "|r"
	end
	return ""
end

local lootList = {}

-- the mobs that match a search: { kind, key, k, n, s, v, whole }
-- whole = the mob or its zone matched, not an item, so all its drops are counted
local function FindLoot(mobs, query)
	local list = {}
	for key, t in pairs(mobs) do
		local place = (ns.MobName(key) .. " " .. ns.MobZone(key)):lower()
		local whole = Match(place, query)
		local n, s, v = 0, 0, 0
		for id, r in pairs(t.i) do
			local item = ns.LootItem(id)
			local name = item and item.n and item.n:lower()
			if name and (Match(name, query) or (not whole and Match(name .. " " .. place, query))) then
				n, s, v = n + r.n, s + r.s, v + r.v
			end
		end
		if n > 0 then
			tinsert(list, { kind = "mob", key = key, k = t.k, n = n, s = s, v = v })
		elseif whole then
			tinsert(list, { kind = "mob", key = key, k = t.k, n = t.n, s = t.s, v = t.v, whole = true })
		end
	end
	return list
end

-- build the table and the mob list for this period
local function BuildLoot(from, to, chars)
	local view = ledger.view
	local mobs = ns.LootTotals(from, to, chars)
	local whose = chars and ns.ClassColored(ns.Char(chars[1])) or "all characters"
	if not chars then
		whose = "all characters"
	end
	local list = {}
	local text = view.search or ""

	-- summary across everything
	local corpses, taken, soldFor, unsoldWorth, coin = 0, 0, 0, 0, 0
	for _, t in pairs(mobs) do
		corpses, coin = corpses + t.k, coin + t.c
		for id, r in pairs(t.i) do
			taken, soldFor = taken + r.n, soldFor + r.v
			local item = ns.LootItem(id)
			if item and item.p and r.n > r.s then
				unsoldWorth = unsoldWorth + (r.n - r.s) * item.p
			end
		end
	end
	summary:SetText(format("|cffffd100Looted|r %d     |cffffd100Items taken|r %d     |cff40ff40Items sold for|r %s     |cff999999Not sold yet ~%s (vendor price)|r     |cffffd100Coin|r %s",
		corpses, taken, ns.Money(soldFor), ns.Money(unsoldWorth), ns.Money(coin)))

	local heads
	if text ~= "" then
		-- who drops it
		list = FindLoot(mobs, text)
		for _, d in ipairs(list) do
			d.name = ns.MobName(d.key) .. "  |cff999999" .. ns.MobZone(d.key) .. (d.whole and " (all its drops)" or "") .. "|r"
			d.cols = { tostring(d.k), tostring(d.n), Rate(d.n, d.k), ns.Money(d.v) }
		end
		sort(list, function(a, b)
			if a.whole ~= b.whole then return not a.whole end -- mobs that drop the item first
			if a.whole and a.k ~= b.k then return a.k > b.k end
			local ra, rb = a.k >= MIN_CORPSES, b.k >= MIN_CORPSES
			if ra ~= rb then return ra end
			local pa, pb = a.n / max(a.k, 1), b.n / max(b.k, 1)
			if pa ~= pb then return pa > pb end
			return a.n > b.n
		end)
		heads = { "Mob  (best first; click for all its drops)", "Looted", "Dropped", "Per corpse", "Sold for" }
		lootHeader:SetText(format("Who drops \"%s\" for %s  |cff999999(looted fewer than %d times: listed last%s)|r", text, whose, MIN_CORPSES,
			chars and "; pick All characters for more kills" or ""))
	elseif view.mob and mobs[view.mob] then
		-- one mob's drops
		local t = mobs[view.mob]
		for id, r in pairs(t.i) do
			tinsert(list, { kind = "item", id = id, n = r.n, s = r.s, v = r.v, name = ItemText(id),
				cols = { tostring(r.n), Rate(r.n, t.k), r.s > 0 and ns.Money(r.v) or "", Unsold(id, r.n, r.s) } })
		end
		sort(list, function(a, b) return a.n > b.n end)
		heads = { "Item  (click: who else drops it)", "Dropped", "Per corpse", "Sold for", "Not sold (vendor)" }
		lootHeader:SetText(format("%s  |cff999999%s|r   looted %d, coin %s  |cff999999(click the mob again to show all)|r",
			ns.MobName(view.mob), ns.MobZone(view.mob), t.k, ns.Money(t.c)))
	else
		-- every item looted
		view.mob = nil
		local items = {}
		for key, t in pairs(mobs) do
			for id, r in pairs(t.i) do
				local a = items[id] or { n = 0, s = 0, v = 0, top = {} }
				items[id] = a
				a.n, a.s, a.v = a.n + r.n, a.s + r.s, a.v + r.v
				tinsert(a.top, { key, r.n })
			end
		end
		for id, a in pairs(items) do
			sort(a.top, function(x, y) return x[2] > y[2] end)
			tinsert(list, { kind = "item", id = id, n = a.n, s = a.s, v = a.v, top = a.top, name = ItemText(id),
				cols = { tostring(a.n), tostring(a.s), a.s > 0 and ns.Money(a.v) or "", Unsold(id, a.n, a.s) } })
		end
		sort(list, function(a, b)
			if a.v ~= b.v then return a.v > b.v end
			return a.n > b.n
		end)
		heads = { "Item  (click: who drops it)", "Looted", "Sold", "Sold for", "Not sold (vendor)" }
		lootHeader:SetText("Everything looted from mobs by " .. whose .. "  |cff999999(type an item in Search to see who drops it)|r")
	end
	colHeader.name:SetText(heads[1])
	for c = 1, 4 do
		colHeader.cols[c]:SetText(heads[c + 1])
	end
	lootEmpty:SetText(text ~= "" and ("No item, mob or zone matches \"" .. text .. "\" in this period.")
		or "No loot recorded for this period yet. Loot a mob and it shows up here.")

	-- left list: mobs, most looted first
	local mobList = {}
	for key, t in pairs(mobs) do
		tinsert(mobList, { key, t })
	end
	sort(mobList, function(a, b)
		if a[2].k ~= b[2].k then return a[2].k > b[2].k end
		return ns.MobName(a[1]) < ns.MobName(b[1])
	end)
	view.mobOffset = min(view.mobOffset, max(0, #mobList + 1 - MOB_ROWS))
	for i, row in ipairs(mobRows) do
		local index = view.mobOffset + i - 1 -- 0 = "All mobs"
		row.dungeon = nil
		if index == 0 then
			row.mob, row.data = nil, nil
			row.label:SetText("|cffffd100All mobs|r")
			row.count:SetText("")
			row.selected:SetShown(not view.mob)
			row:Show()
		elseif mobList[index] then
			local key, t = mobList[index][1], mobList[index][2]
			row.mob, row.data = key, t
			row.label:SetText(ns.MobName(key))
			row.count:SetText(tostring(t.k))
			row.selected:SetShown(view.mob == key)
			row:Show()
		else
			row.mob, row.data = nil, nil
			row:Hide()
		end
	end
	return list
end

-- 3b. Runs view: the same two lists, filled with dungeons (left) and runs (right).
-- Worth = coin + the vendor price of the items taken.
local function PerHour(worth, seconds)
	return seconds >= 60 and ns.Money(worth / seconds * 3600) or "-"
end

local function BuildRuns(from, to, chars)
	local view = ledger.view
	local text = view.search or ""
	local dungeons, names, list = {}, {}, {}
	local count, seconds, coin, value = 0, 0, 0, 0
	local runs = ns.Runs(chars, from, to)
	if view.dungeon then
		-- another period or character without that dungeon: show all of them again
		local here = false
		for _, item in ipairs(runs) do
			here = here or item[1].z == view.dungeon
		end
		if not here then
			view.dungeon = nil
		end
	end
	for _, item in ipairs(runs) do
		local run, charKey, inside, now = item[1], item[2], item[3], item[4]
		local char = ns.Char(charKey)
		if Match((run.z .. " " .. (char and char.name or "")):lower(), text) then
			local d = dungeons[run.z]
			if not d then
				d = { count = 0, seconds = 0, coin = 0, value = 0 }
				dungeons[run.z] = d
				tinsert(names, run.z)
			end
			d.count, d.seconds = d.count + 1, d.seconds + inside
			d.coin, d.value = d.coin + run.c, d.value + run.v
			if not view.dungeon or view.dungeon == run.z then
				count, seconds, coin, value = count + 1, seconds + inside, coin + run.c, value + run.v
				tinsert(list, { kind = "run", run = run, char = charKey, seconds = inside, now = now,
					name = "|cff999999" .. date("%b %d %H:%M", run.t) .. "|r  " .. run.z
						.. (#chars > 1 and char and ("  " .. ns.ClassColored({ name = char.short or char.name, class = char.class })) or ""),
					-- green time = still going on
					cols = { (now and "|cff40ff40" or "|cffffffff") .. Duration(inside) .. "|r", tostring(run.k), ns.Money(run.c + run.v), PerHour(run.c + run.v, inside) } })
			end
		end
	end
	summary:SetText(format("|cffffd100Runs|r %d     |cffffd100Time inside|r %s     |cffffd100Coin|r %s     |cffffd100Items|r ~%s |cff999999(vendor price)|r     |cff40ff40Per hour|r %s",
		count, Duration(seconds), ns.Money(coin), ns.Money(value), PerHour(coin + value, seconds)))
	if view.dungeon and count > 0 then
		lootHeader:SetText(format("%s: %d %s, on average %s and worth %s  |cff999999(click it again to show all)|r", view.dungeon,
			count, count == 1 and "run" or "runs", Duration(seconds / count), ns.Money((coin + value) / count)))
	else
		lootHeader:SetText("Dungeon runs  |cff999999(worth = coin + vendor price of the items you took; the auction house can pay more)|r")
	end
	for c, head in ipairs({ "Time", "Looted", "Worth", "Worth / hour" }) do
		colHeader.cols[c]:SetText(head)
	end
	colHeader.name:SetText("Run  (click: only this dungeon)")
	lootEmpty:SetText(text ~= "" and ("No run matches \"" .. text .. "\" in this period.")
		or "No dungeon runs in this period. Runs are recorded from Ledger 2.5 on: walk into a dungeon and it shows up here.")

	-- left list: dungeons, best per hour first
	local function Rate(d)
		return (d.coin + d.value) / max(d.seconds, 60)
	end
	sort(names, function(a, b)
		local ra, rb = Rate(dungeons[a]), Rate(dungeons[b])
		if ra ~= rb then return ra > rb end
		return a < b
	end)
	view.mobOffset = min(view.mobOffset, max(0, #names + 1 - MOB_ROWS))
	for i, row in ipairs(mobRows) do
		local index = view.mobOffset + i - 1 -- 0 = "All dungeons"
		local name = names[index]
		row.mob, row.dungeon, row.data = nil, name, name and dungeons[name]
		row.label:SetText(index == 0 and "|cffffd100All dungeons|r" or name or "")
		row.count:SetText(name and tostring(dungeons[name].count) or "")
		row.selected:SetShown(view.dungeon == name)
		row:SetShown(index == 0 or name ~= nil)
	end
	return list
end

function ns.DungeonTooltip(row)
	local d = row.data
	GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
	GameTooltip:SetText(row.dungeon)
	GameTooltip:AddDoubleLine("Runs", tostring(d.count), 0.8, 0.8, 0.8, 1, 1, 1)
	GameTooltip:AddDoubleLine("Average time", Duration(d.seconds / d.count), 0.8, 0.8, 0.8, 1, 1, 1)
	GameTooltip:AddDoubleLine("Average coin", ns.Money(d.coin / d.count), 0.8, 0.8, 0.8, 1, 1, 1)
	GameTooltip:AddDoubleLine("Average items (vendor)", ns.Money(d.value / d.count), 0.8, 0.8, 0.8, 1, 1, 1)
	GameTooltip:AddDoubleLine("Worth / hour", PerHour(d.coin + d.value, d.seconds), 0.8, 0.8, 0.8, 1, 1, 1)
	GameTooltip:AddLine("Click to see only this dungeon.", 0.6, 0.8, 1)
	GameTooltip:Show()
end

local function ShowLootRows()
	local view = ledger.view
	for i, row in ipairs(lootRows) do
		local d = lootList[view.lootOffset + i]
		row.data = d
		if d then
			row.name:SetText(d.name)
			for c = 1, 4 do
				row.cols[c]:SetText(d.cols[c])
			end
			row:Show()
		else
			row:Hide()
		end
	end
	lootEmpty:SetShown(#lootList == 0)
	lootPage:SetText(#lootList > 0 and format("%d-%d of %d", view.lootOffset + 1, min(view.lootOffset + ROWS, #lootList), #lootList) or "")
end

local function RefreshLoot(from, to, scrollOnly, chars)
	if not scrollOnly then
		lootList = (ledger.view.mode == "runs" and BuildRuns or BuildLoot)(from, to, chars)
		local maxOffset = max(0, #lootList - ROWS)
		lootScroll:SetMinMaxValues(0, maxOffset)
		lootScroll:SetShown(maxOffset > 0)
		ledger.view.lootOffset = min(ledger.view.lootOffset, maxOffset)
		lootScroll:SetValue(ledger.view.lootOffset)
	end
	ShowLootRows()
end


--[[ 4. Clear old data window ]]--

local clearFrame = CreateFrame("Frame", "LedgerClearFrame", UIParent, "BackdropTemplate")
clearFrame:SetSize(420, 330)
clearFrame:SetPoint("CENTER", 0, 60)
clearFrame:SetFrameStrata("FULLSCREEN_DIALOG")
clearFrame:SetToplevel(true)
clearFrame:EnableMouse(true)
clearFrame:SetBackdrop(BACKDROP)
clearFrame:SetBackdropColor(0.05, 0.05, 0.05, 0.97)
clearFrame:SetBackdropBorderColor(0.9, 0.3, 0.2, 1)
clearFrame:Hide()
tinsert(UISpecialFrames, "LedgerClearFrame")
do
	local t = clearFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	t:SetPoint("TOP", 0, -14)
	t:SetText("Clear old Ledger data")
	local sub = clearFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	sub:SetPoint("TOP", t, "BOTTOM", 0, -6)
	sub:SetWidth(380)
	sub:SetText("Pick how much to keep. This is for every character, and covers gold lines, gold totals, the loot table and dungeon runs.")
end

local clearInfo = clearFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
clearInfo:SetPoint("TOPLEFT", 20, -210)
clearInfo:SetPoint("RIGHT", -20, 0)
clearInfo:SetJustifyH("LEFT")

local clearYes = CreateFrame("Button", nil, clearFrame, "UIPanelButtonTemplate")
clearYes:SetSize(120, 24)
clearYes:SetPoint("BOTTOMRIGHT", clearFrame, "BOTTOM", -6, 14)
clearYes:SetText("Clear it")

local clearNo = CreateFrame("Button", nil, clearFrame, "UIPanelButtonTemplate")
clearNo:SetSize(120, 24)
clearNo:SetPoint("BOTTOMLEFT", clearFrame, "BOTTOM", 6, 14)
clearNo:SetText("Cancel")
clearNo:SetScript("OnClick", function() clearFrame:Hide() end)

local clearChoice
local clearButtons = {}
for i, choice in ipairs(ns.ClearChoices) do
	local b = CreateFrame("Button", nil, clearFrame, "UIPanelButtonTemplate")
	b:SetSize(240, 22)
	b:SetPoint("TOP", 0, -72 - (i - 1) * 26)
	b:SetText(choice.label)
	b:SetScript("OnClick", function()
		clearChoice = choice
		for _, other in ipairs(clearButtons) do
			MarkSelected(other, other == b)
		end
		local cutoff = ns.ClearCutoff(choice.months)
		local lines, days, lootDays, runs = ns.CountBefore(cutoff)
		local what = choice.months == 0 and "|cffff5050Everything|r will be removed"
			or ("Everything before |cffffd100" .. date("%B %d, %Y", cutoff) .. "|r will be removed")
		if lines + days + lootDays + runs == 0 then
			clearInfo:SetText(what .. ":\n\nnothing is that old yet.")
			clearYes:Disable()
		else
			clearInfo:SetText(format("%s:\n%d gold lines, %d days of gold totals, %d days of loot table, %d dungeon runs.\n|cffff7070All time totals go down by that much. This can't be undone.|r\nThe coin earned counter isn't changed.",
				what, lines, days, lootDays, runs))
			clearYes:Enable()
		end
	end)
	clearButtons[i] = b
end

clearYes:SetScript("OnClick", function()
	if not clearChoice then
		return
	end
	local cutoff = ns.ClearCutoff(clearChoice.months)
	local lines, days, lootDays, runs = ns.CountBefore(cutoff)
	ns.ClearBefore(cutoff)
	ns.Print(format("cleared %d gold lines, %d days of gold totals, %d days of loot table and %d dungeon runs.", lines, days, lootDays, runs))
	clearFrame:Hide()
end)

function ns.ShowClear()
	clearChoice = nil
	for _, b in ipairs(clearButtons) do
		MarkSelected(b, false)
	end
	clearInfo:SetText("Nothing is removed until you press Clear it.")
	clearYes:Disable()
	clearFrame:Show()
end


--[[ Filling the window ]]--

local function ViewChars()
	if ledger.view.char == "all" then
		return ns.SortedChars()
	end
	return { ledger.view.char or ns.me }
end

-- "Current" gold, on the Gold view's summary line after Earned / Spent / Net:
-- the picked character's gold, or every character's added up. Your own is live
-- (GetMoney); the others are what they had when last played (char.money, kept by
-- Tracker.lua). Mouse-over on the summary line lists every character.
local function CharMoney(key)
	local char = ns.Char(key)
	if key == ns.me then
		local money = GetMoney()
		if money > 0 or not (char and char.money) then
			return money
		end
	end
	return char and char.money or 0
end

local function OnHandText()
	local total = 0
	for _, key in ipairs(ViewChars()) do
		total = total + CharMoney(key)
	end
	return "     |cffffd100Current|r " .. ns.Money(total)
end

local goldSummary, goldMoved -- the Gold view's summary text before and after Current (RefreshLedger)

local summaryHover = CreateFrame("Frame", nil, ledger) -- our own frame, over the summary line
summaryHover:SetPoint("TOPLEFT", summary, "TOPLEFT")
summaryHover:SetPoint("BOTTOMRIGHT", summary, "BOTTOMRIGHT")
summaryHover:EnableMouse(true)
summaryHover:SetScript("OnEnter", function(self)
	GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
	GameTooltip:SetText("Current gold")
	local total = 0
	for _, key in ipairs(ns.SortedChars()) do
		local money = CharMoney(key)
		total = total + money
		GameTooltip:AddDoubleLine(ns.ClassColored(ns.Char(key)), ns.Money(money), 1, 1, 1, 1, 1, 1)
	end
	GameTooltip:AddDoubleLine("Total", ns.Money(total), 1, 0.82, 0, 1, 1, 1)
	GameTooltip:AddLine("Other characters show what they had when last played.", 0.6, 0.6, 0.6, true)
	GameTooltip:Show()
end)
summaryHover:SetScript("OnLeave", GameTooltip_Hide)

ns.On("PLAYER_MONEY", function()
	if ledger:IsShown() and ledger.view.mode == "gold" and goldSummary then
		summary:SetText(goldSummary .. OnHandText() .. (goldMoved or ""))
	end
end)

local function CurrentPeriod()
	for _, period in ipairs(ns.Periods) do
		if period.key == ledger.view.period then
			return period
		end
	end
	return ns.Periods[1]
end

local cachedEntries

local function FindGold(entries, query)
	local found, plus, minus = {}, 0, 0
	for _, item in ipairs(entries) do
		if Match(PlainText(item[1], item[2]), query) then
			tinsert(found, item)
			if item[1].a > 0 then
				plus = plus + item[1].a
			else
				minus = minus - item[1].a
			end
		end
	end
	return found, plus, minus
end

-- a search found nothing here: look in All time, then in All characters, in this view
-- and in the other one, and offer what there is as buttons
local function UpdateHints(buttons, nothingFound)
	for _, b in ipairs(buttons) do
		b:Hide()
	end
	local view = ledger.view
	local query = view.search or ""
	if query == "" or not nothingFound then
		return
	end
	local used = 0
	for _, mode in ipairs(view.mode == "loot" and { "loot", "gold" } or { "gold", "loot" }) do
		for _, char in ipairs(view.char == "all" and { "all" } or { view.char or ns.me, "all" }) do
			local count
			if mode == "loot" then
				count = #FindLoot(ns.LootTotals(0, 2 ^ 31, char ~= "all" and { char } or nil), query)
			else
				count = #FindGold(ns.Entries(char == "all" and ns.SortedChars() or { char }, 0, 2 ^ 31), query)
			end
			if count > 0 then
				used = used + 1
				local b = buttons[used]
				b.target = { mode = mode, char = char }
				b:SetText(format("Show %d %s: All time, %s", count,
					mode == "loot" and (count == 1 and "mob in Loot" or "mobs in Loot") or (count == 1 and "line in Gold" or "lines in Gold"),
					char == "all" and "all characters" or (ns.Char(char) and ns.Char(char).name or "this character")))
				b:Show()
				break
			end
		end
	end
end

function ns.RefreshLedger(scrollOnly)
	if not ledger:IsShown() then
		return
	end
	local view = ledger.view
	local chars = ViewChars()
	local period = CurrentPeriod()
	local from, to = period.range(time())

	if not scrollOnly then
		-- header buttons
		local who = view.char == "all" and "All characters" or ns.ClassColored(ns.Char(view.char))
		charButton:SetText(who)
		for key, b in pairs(periodButtons) do
			MarkSelected(b, key == view.period)
		end
		if from > 0 then
			local last = to - 1
			local same = date("%Y-%m-%d", from) == date("%Y-%m-%d", last)
			rangeText:SetText(same and date("%A %b %d, %Y", from) or (date("%b %d", from) .. " - " .. date("%b %d, %Y", last)))
		else
			rangeText:SetText("since install")
		end

		-- Gold, or one of the two table views (Loot, Runs)
		local loot = view.mode ~= "gold"
		for key, b in pairs(modeButtons) do
			MarkSelected(b, key == view.mode)
		end
		catPanel:SetShown(not loot)
		listPanel:SetShown(not loot)
		mobPanel:SetShown(loot)
		lootPanel:SetShown(loot)
		summaryHover:SetShown(not loot)
		if loot then
			-- same picker as Gold: your character, another one, or All characters
			local pick = chars
			if view.char == "all" and view.mode == "loot" then pick = nil end
			RefreshLoot(from, to, false, pick)
			UpdateHints(lootHints, #lootList == 0 and view.mode == "loot")
			return
		end

		-- totals
		local byCat, income, expense, tIn, tOut = ns.Totals(chars, from, to)
		local net = income - expense
		local text = "|cff40ff40Earned|r " .. ns.Money(income)
			.. "     |cffff5050Spent|r " .. ns.Money(expense)
			.. "     |cffffd100Net|r " .. ns.Money(net, true)
		goldSummary, goldMoved = text, ""
		if tIn + tOut > 0 then
			goldMoved = "     |cff999999Moved between own characters/banks: in " .. ns.Money(tIn) .. ", out " .. ns.Money(tOut) .. "|r"
		end
		summary:SetText(goldSummary .. OnHandText() .. goldMoved)

		-- category list: income, then expenses, then transfers
		local rows = {}
		local function Section(heading, sign, includeTransfer)
			local items = {}
			for cat, sum in pairs(byCat) do
				local value = sign > 0 and sum.i or sum.e
				if value > 0 and ((cat == "transfer") == includeTransfer) then
					tinsert(items, { cat, value })
				end
			end
			sort(items, function(a, b) return a[2] > b[2] end)
			if #items > 0 then
				tinsert(rows, { heading = heading })
				for _, item in ipairs(items) do
					tinsert(rows, { cat = item[1], sign = sign, value = item[2] })
				end
			end
		end
		Section("|cff40ff40Earned from|r", 1, false)
		Section("|cffff5050Spent on|r", -1, false)
		Section("|cff999999Moved in|r", 1, true)
		Section("|cff999999Moved out|r", -1, true)

		for i, data in ipairs(rows) do
			local row = CatRow(i)
			row.cat, row.sign = data.cat, data.sign
			if data.heading then
				row.label:SetText(data.heading)
				row.amount:SetText("")
				row.selected:Hide()
			else
				row.label:SetText("   " .. ns.CategoryLabel(data.cat, data.sign))
				row.amount:SetText(ns.Money(data.value))
				row.selected:SetShown(view.cat == data.cat and view.sign == data.sign)
			end
			row:Show()
		end
		for i = #rows + 1, #catRows do
			catRows[i]:Hide()
		end

		cachedEntries = ns.Entries(chars, from, to, view.cat, view.sign)
		local filter = view.cat and (" - " .. ns.CategoryLabel(view.cat, view.sign) .. "  |cff999999(click it again to show all)|r") or ""
		if view.search and view.search ~= "" then
			local found, plus, minus = FindGold(cachedEntries, view.search)
			cachedEntries = found
			filter = filter .. format("  |cffffffff\"%s\": %d found|r", view.search, #found)
			if #found > 0 then
				filter = filter .. "  |cff40ff40+" .. ns.Money(plus) .. "|r  |cffff5050-" .. ns.Money(minus) .. "|r"
			end
		end
		listHeader:SetText("Details" .. filter)

		local maxOffset = max(0, #cachedEntries - ROWS)
		scroll:SetMinMaxValues(0, maxOffset)
		scroll:SetShown(maxOffset > 0)
		view.offset = min(view.offset, maxOffset)
		scroll:SetValue(view.offset)
		UpdateHints(goldHints, #cachedEntries == 0)
	end

	if view.mode ~= "gold" then
		RefreshLoot(from, to, true)
		return
	end

	-- rows
	local list = cachedEntries or {}
	local showAll = view.char == "all"
	for i, row in ipairs(listRows) do
		local item = list[view.offset + i]
		if item then
			local e, charKey = item[1], item[2]
			row.entry, row.charKey = e, charKey
			local sameDay = date("%Y-%m-%d", e.t) == date("%Y-%m-%d")
			row.when:SetText(sameDay and date("%H:%M", e.t) or date("%b %d %H:%M", e.t))
			local prefix = showAll and (ns.ClassColored(LedgerDB.chars[charKey]) .. ": ") or ""
			local times = (e.n and e.n > 1) and (" |cff999999(" .. e.n .. "x)|r") or ""
			row.detail:SetText(prefix .. e.d .. times)
			row.amount:SetText(ns.Money(e.a, true))
			row:Show()
		else
			row.entry = nil
			row:Hide()
		end
	end
	empty:SetText((view.search and view.search ~= "") and "No lines match your search in this period."
		or "Nothing recorded for this period yet.")
	empty:SetShown(#list == 0)
	pageText:SetText(#list > 0 and format("%d-%d of %d", view.offset + 1, min(view.offset + ROWS, #list), #list) or "")
end

charButton:SetScript("OnClick", function(self)
	MenuUtil.CreateContextMenu(self, function(_, root)
		root:CreateTitle("Show")
		root:CreateRadio("All characters",
			function() return ledger.view.char == "all" end,
			function() ledger.view.char = "all"; ledger.view.offset = 0; ns.RefreshLedger() end)
		for _, key in ipairs(ns.SortedChars()) do
			root:CreateRadio(ns.ClassColored(LedgerDB.chars[key]),
				function(k) return (ledger.view.char or ns.me) == k end,
				function(k) ledger.view.char = k; ledger.view.offset = 0; ns.RefreshLedger() end, key)
		end
	end)
end)

ledger:SetScript("OnShow", function()
	ns.RefreshLedger()
end)

function ns.ToggleLedger()
	ledger:SetShown(not ledger:IsShown())
end

-- from the options page: in front of the options window, which stays open
function ns.OpenLedger(mode)
	ledger.view.mode = mode
	if SettingsPanel and SettingsPanel:IsShown() then
		ledger:SetFrameStrata("DIALOG")
	end
	ledger:Show()
	ns.RefreshLedger()
end
ledger:SetScript("OnHide", function(self)
	self:SetFrameStrata("HIGH")
end)

-- the addon list button at the minimap (## AddonCompartmentFunc in the toc)
function Ledger_OnAddonCompartmentClick()
	ns.ToggleLedger()
end


--[[ Startup and commands ]]--

ns.On("PLAYER_LOGIN", function()
	settings = LedgerDB.settings
	if settings.showCounter == nil then
		settings.showCounter = true
	end
	LoadPosition(counter, "counterPos", { "TOP", UIParent, "TOP", 0, -120 })
	settings.ledgerScale = settings.ledgerScale or 1
	ledger:SetScale(settings.ledgerScale)
	LoadPosition(ledger, "ledgerPos", { "CENTER", UIParent, "CENTER", 0, 40 })
	if settings.counterTooltip == nil then
		settings.counterTooltip = true
	end
	settings.lockCounter = settings.lockCounter or false
	settings.counterScale = settings.counterScale or 1
	settings.counterAlpha = settings.counterAlpha or 0.75
	ns.ApplyCounterSettings()
	ns.UpdateCounter()

	local loaded = C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
	if loaded and loaded("AllemanoLedger") then
		ns.Print("Allemano Ledger is also on, and it may take the /ledger command (use /gl). You can turn it off at character select.")
	end
end)

SLASH_LEDGER1 = "/ledger"
SLASH_LEDGER2 = "/gl"
SlashCmdList.LEDGER = function(msg)
	local cmd = strtrim(msg or ""):lower()
	if cmd == "" or cmd == "ledger" or cmd == "gold" then
		if cmd == "gold" then
			ledger.view.mode = "gold"
			ledger:Show()
			ns.RefreshLedger()
		else
			ns.ToggleLedger()
		end
	elseif cmd == "loot" or cmd == "runs" then
		ledger.view.mode = cmd
		ledger:Show()
		ns.RefreshLedger()
	elseif cmd == "clear" then
		ns.ShowClear()
	elseif cmd == "lootinfo" then
		ns.lootDebug = not ns.lootDebug
		ns.Print("loot details in chat " .. (ns.lootDebug and "ON: loot a few mobs, skin one, then type /ledger lootinfo again to stop." or "off."))
	elseif cmd == "counter" then
		settings.showCounter = not settings.showCounter
		counter:SetShown(settings.showCounter)
		ns.Print("counter " .. (settings.showCounter and "shown" or "hidden"))
	elseif cmd == "reset" then
		ns.ResetCounter()
		ns.Print("counter reset.")
	elseif cmd == "options" or cmd == "config" then
		if ns.OpenOptions then
			ns.OpenOptions()
		end
	elseif cmd == "errors" then
		local list = LedgerDB.errors or {}
		if #list == 0 then
			ns.Print("no errors recorded.")
		end
		for _, e in ipairs(list) do
			print(date("%H:%M", e.t) .. " " .. e.where .. ": " .. e.msg)
		end
	else
		ns.Print("commands (/gl works too):")
		print("  /ledger           - open or close the Ledger")
		print("  /ledger gold      - open the gold view")
		print("  /ledger loot      - open the loot table")
		print("  /ledger runs      - open your dungeon runs")
		print("  /ledger clear     - clear old data")
		print("  /ledger counter   - show or hide the on-screen counter")
		print("  /ledger reset     - reset the counter")
		print("  /ledger options   - open the options (also in Options > AddOns)")
		print("  /ledger errors    - show recent errors")
		print("  /ledger lootinfo  - print loot details in chat (for testing)")
	end
end
