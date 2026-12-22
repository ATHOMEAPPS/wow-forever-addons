--[[
	Ledger - Runs.lua
	Dungeon and raid runs: how long each one took and what it was worth.

	LedgerDB.chars[guid].runs = {   -- oldest first
	  { z = dungeon name, t = first walked in, e = last seen inside,
	    s = seconds inside, c = coin (your own loot + your share of the group's),
	    v = vendor price of the items you took, n = items taken, k = corpses you looted,
	    id = which copy of the dungeon (from a corpse's GUID, may be missing) },
	}

	One run goes on through /reload, a corpse run or a trip to a vendor, as long as
	you are back inside within RESUME seconds. Resetting the dungeon gives a new copy:
	the first corpse you loot there shows it, and the run is split at the door.
	Runs are recorded from version 2.5 on; nothing older is guessed.
	Nothing here touches Blizzard frames.
]]

local ADDON, ns = ...

local RESUME = 30 * 60
local INSIDE = { party = true, raid = true, scenario = true }
local AMOUNTS = { "c", "v", "n", "k" }

local current      -- the run going on now (a table inside char.runs)
local since        -- time() when you last walked in
local arrived      -- walked in and not looted anything yet: only then can it be a new copy
local atDoor       -- the run's numbers at that moment, in case it turns out to be a new copy

local function Remember(run)
	atDoor = { e = run.e }
	for _, key in ipairs(AMOUNTS) do
		atDoor[key] = run[key]
	end
end

local function Start(zone, now)
	local char = ns.Char()
	char.runs = char.runs or {}
	local last = char.runs[#char.runs]
	if last and last.z == zone and now - last.e < RESUME then
		current = last
	else
		current = { z = zone, t = now, e = now, s = 0, c = 0, v = 0, n = 0, k = 0 }
		tinsert(char.runs, current)
	end
	since, arrived = now, true
	Remember(current)
end

local function Stop(now)
	local run = current
	if not run then
		return
	end
	run.s = run.s + max(0, now - since)
	run.e = now
	current, since, atDoor = nil, nil, nil
	-- looked in and left again: not a run
	if run.s < 120 and run.c == 0 and run.n == 0 and run.k == 0 then
		local runs = ns.Char().runs
		if runs[#runs] == run then
			tremove(runs)
		end
	end
end

local function Check()
	if not ns.me or not ns.Char() then
		return
	end
	local name, kind = GetInstanceInfo()
	local zone = INSIDE[kind or ""] and name and name ~= "" and name or nil
	if current and current.z ~= zone then
		Stop(time())
	end
	if zone and not current then
		Start(zone, time())
	end
end

ns.On("PLAYER_ENTERING_WORLD", Check)
ns.On("PLAYER_LOGOUT", function() Stop(time()) end) -- also runs on /reload


--[[ What the run was worth (called from Core and Loot) ]]--

-- coin from loot, your own or your share of the group's
function ns.RunCoin(amount)
	if current then
		current.c = current.c + amount
	end
end

-- which copy of the dungeon a looted corpse belongs to
function ns.RunCopy(id)
	if not current or not id or not arrived then
		return
	end
	arrived = false
	if current.id and current.id ~= id then
		-- the dungeon was reset: what came in since the door belongs to a new run
		local new = { z = current.z, t = since, e = since, s = 0 }
		for _, key in ipairs(AMOUNTS) do
			new[key] = current[key] - atDoor[key]
			current[key] = atDoor[key]
		end
		current.e = atDoor.e
		tinsert(ns.Char().runs, new)
		current = new
		atDoor = { e = since, c = 0, v = 0, n = 0, k = 0 }
	end
	current.id = id
end

function ns.RunLoot(corpses, items, value)
	if current then
		current.k = current.k + corpses
		current.n = current.n + items
		current.v = current.v + value
	end
end


--[[ Reading (used by the Runs view) ]]--

-- runs that began between two times: { run, charKey, seconds inside, going on now }
function ns.Runs(charKeys, from, to)
	local list = {}
	for _, key in ipairs(charKeys) do
		local char = LedgerDB.chars[key]
		for _, run in ipairs(char and char.runs or {}) do
			if run.t >= from and run.t < to then
				local now = run == current
				tinsert(list, { run, key, run.s + (now and max(0, time() - since) or 0), now })
			end
		end
	end
	sort(list, function(a, b) return a[1].t > b[1].t end)
	return list
end


--[[ Clearing old data (called from Core) ]]--

function ns.RunCountBefore(cutoff)
	local n = 0
	for _, char in pairs(LedgerDB.chars) do
		for _, run in ipairs(char.runs or {}) do
			if run.t < cutoff then n = n + 1 end
		end
	end
	return n
end

function ns.RunClearBefore(cutoff)
	for _, char in pairs(LedgerDB.chars) do
		if char.runs then
			local kept = {}
			for _, run in ipairs(char.runs) do
				if run.t >= cutoff then tinsert(kept, run) end
			end
			char.runs = kept
		end
	end
	-- cleared while inside a dungeon: count on from here as a new run
	if current and current.t < cutoff then
		current = nil
		Check()
	end
end
