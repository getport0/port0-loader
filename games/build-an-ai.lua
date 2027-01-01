-- Port0 advisor for Build an AI: what to buy next and how fast it pays back, plus power, heat and parts at a glance.
-- The advisor only reads. The buttons and the Farm tab (off until you switch it on) press the game's own buttons for training,
-- ordering parts with in-game cash, breakers, and free crate and season rewards. It has no way to spend Robux.
-- The builder walks your own character around your own lot to open boxes and put parts in. It stops when you take over.
local UI = (function()
	for _, url in ipairs({ "https://port0-loader.onrender.com/ui.lua", "https://loader.port0.org/ui.lua" }) do
		local ok, ui = pcall(function() return loadstring(game:HttpGet(url))() end)
		if ok and ui then return ui end
	end
	error("Port0 couldn't load its menu. Try again in a minute.", 0)
end)()

local Players, RunService, RS, Tags, Http = game:GetService("Players"), game:GetService("RunService"), game:GetService("ReplicatedStorage"), game:GetService("CollectionService"), game:GetService("HttpService")
local me = Players.LocalPlayer
local Eco, Machine, Gens, FixtureTag, Handling
local ok, err = pcall(function()
	local core, rules = RS.Shared.Core, RS.Balancing.Core
	Eco, Machine, Handling = require(core.Economy), require(core.Machine), require(core.Handling)
	Gens, FixtureTag = require(rules.Training).Generations, require(rules.Hud).Fixtures.Tag
end)
if not ok then
	UI:Notify({ Title = "Couldn't read the game", Text = "It may still be loading, or it was updated. Try again in a minute.", Duration = 8 })
	warn("[Port0] Build an AI: " .. tostring(err))
	task.delay(9, function() UI:Destroy() end)
	return
end

local cfg = { parts = true, afford = true, trouble = true, done = true, train = false, buy = false, crate = false, season = false, breaker = false, build = false, tidy = false, keep = 20 }
local conns, open = {}, true
local run = {} -- the game's own record of your training run: Share (0 to 1), Left (seconds), RunGen, Paused, Glitch
pcall(function() run = require(me.PlayerScripts.Client.Init.Screen.Situation).Sit end)

---------------------------------------------------------------- numbers
local POWER = { K = 1e3, M = 1e6, B = 1e9, T = 1e12, QA = 1e15, QD = 1e15 }
local function short(n)
	local sign = n < 0 and "-" or ""
	n = math.abs(n)
	for _, s in ipairs({ { 1e15, "Qa" }, { 1e12, "T" }, { 1e9, "B" }, { 1e6, "M" }, { 1e4, "K" } }) do
		if n >= s[1] then return sign .. (("%.1f"):format(n / math.min(s[1], s[2] == "K" and 1e3 or s[1])):gsub("%.0$", "")) .. s[2] end
	end
	return sign .. (n < 100 and n % 1 ~= 0 and ("%.1f"):format(n) or tostring(math.floor(n + 0.5)))
end
local function money(n) return (n < 0 and "-$" or "$") .. short(math.abs(n)) end
local function minutes(m)
	if m < 1 then return math.max(1, math.ceil(m * 60)) .. "s" end
	return m >= 60 and ("%.1fh"):format(m / 60) or ("%.0fm"):format(m)
end
local function cash() -- only written on the game's own money display
	local hud = me:FindFirstChildOfClass("PlayerGui") and me:FindFirstChildOfClass("PlayerGui"):FindFirstChild("HudRig")
	local label = hud and hud:FindFirstChild("Cash", true)
	local sign, num, tail = (label and label.Text or ""):gsub("<[^>]->", ""):gsub("[,%s]", ""):match("^(%-?)%$(%-?[%d%.]+)(%a*)")
	return (tonumber(num) or 0) * (tail and tail ~= "" and POWER[tail:upper()] or 1) * (sign == "-" and -1 or 1)
end
local function attr(name, other) local v = me:GetAttribute(name) if v == nil then return other end return v end

---------------------------------------------------------------- your lot
local pcs, loose, breakers, room = {}, {}, {}, nil
local myLot
local spare = {} -- part id -> how many of it are lying around or still in a box
local known = {} -- MachineJson -> what's in it, so each computer is only worked out when it changes
local function inside(json)
	if known[json] == nil then
		local good, info = pcall(function()
			local m = Machine.Deserialise(Http:JSONDecode(json))
			local sum = Machine.Summary(m)
			local pc = { draw = sum.Draw or 0, psu = sum.PsuCapacity or 0, compute = sum.Compute or 0, ram = 0, need = 0, free = 0, freeRam = 0, cards = {}, sticks = {}, parts = 0, slots = 0 }
			pc.sockets = Machine.Sockets(m)
			for _, s in ipairs(pc.sockets) do
				local part = s.Part and Machine.Part(s.Part.Id)
				if part then pc.parts = pc.parts + 1 end
				if s.Kind == "Motherboard" then pc.board, pc.boardSpot = part, s end
				if s.Kind == "Gpu" then
					pc.slots = pc.slots + 1
					if part then table.insert(pc.cards, part) pc.need = pc.need + (part.RamNeedGB or 0) else pc.free = pc.free + 1 end
				elseif s.Kind == "Ram" then
					if part then table.insert(pc.sticks, part) pc.ram = pc.ram + (part.RamGB or 0) else pc.freeRam = pc.freeRam + 1 end
				end
			end
			table.sort(pc.cards, function(a, b) return (a.Compute or 0) < (b.Compute or 0) end)
			table.sort(pc.sticks, function(a, b) return (a.RamGB or 0) < (b.RamGB or 0) end)
			return pc
		end)
		known[json] = good and info or false
	end
	return known[json] or nil
end
local function readLot()
	local found, lying, used = {}, {}, {}
	for _, place in ipairs({ "Street", "Desert", "Orbit" }) do
		local lots = workspace:FindFirstChild(place) and workspace[place]:FindFirstChild("Lots")
		for _, lot in ipairs(lots and lots:GetChildren() or {}) do
			local objects = lot:GetAttribute("OwnerUserId") == me.UserId and lot:FindFirstChild("Objects")
			if objects and #objects:GetChildren() > 0 then myLot = lot end
			for _, obj in ipairs(objects and objects:GetChildren() or {}) do
				local json = obj:GetAttribute("MachineJson")
				local info = type(json) == "string" and inside(json)
				if info then
					used[json] = true
					found[#found + 1] = { obj = obj, info = info, title = obj:GetAttribute("Title") or "Computer", temp = obj:GetAttribute("TempC"), heat = obj:GetAttribute("Heat"), running = obj:GetAttribute("Running") == true, need = obj:GetAttribute("Need") or "" }
				elseif obj:GetAttribute("Kind") and obj:GetAttribute("State") == "Loose" then
					local held = obj:GetAttribute("Contains")
					local part = Machine.Part(obj:GetAttribute("PartId"))
					local kind = obj:GetAttribute("Kind")
					if kind ~= "Cart" then
						local what = part and part.Name or obj:GetAttribute("Title") or kind
						if kind == "Box" then
							local item = held and Eco.Item(held)
							what = obj:GetAttribute("Open") == true and "Empty box" or "Box: " .. (item and item.Name or "?")
						end
						lying[#lying + 1] = { obj = obj, name = what, junk = what == "Empty box" }
					end
				end
			end
		end
	end
	for json in pairs(known) do if not used[json] then known[json] = nil end end
	table.sort(found, function(a, b) if a.info.compute ~= b.info.compute then return a.info.compute > b.info.compute end return a.obj.Name < b.obj.Name end)
	pcs, loose = found, lying
	local extra = {}
	for _, o in ipairs(myLot and myLot.Parent and myLot.Objects:GetChildren() or {}) do
		local id = o:GetAttribute("Kind") == "Box" and o:GetAttribute("Open") ~= true and o:GetAttribute("Contains") or o:GetAttribute("Kind") ~= "Box" and o:GetAttribute("Kind") ~= "Case" and o:GetAttribute("State") == "Loose" and o:GetAttribute("PartId") or nil
		if id then extra[id] = (extra[id] or 0) + 1 end
	end
	spare = extra
	local list = {}
	room = nil
	for _, f in ipairs(Tags:GetTagged(FixtureTag)) do
		if f:GetAttribute("Owner") == me.UserId and f:IsDescendantOf(workspace) then
			if f:GetAttribute("Kind") == "Panel" then
				for i = 1, f:GetAttribute("Circuits") or 0 do
					local label = f:GetAttribute("Breaker" .. i .. "Label")
					list[#list + 1] = { n = i, name = label ~= "" and label or "Breaker " .. i, watts = f:GetAttribute("Breaker" .. i .. "Watts") or 0, most = f:GetAttribute("Breaker" .. i .. "Capacity") or 0, on = f:GetAttribute("Breaker" .. i .. "On") ~= false, live = f:GetAttribute("Breaker" .. i .. "Live") ~= false }
				end
			elseif f:GetAttribute("Kind") == "Thermometer" then
				room = { temp = f:GetAttribute("TempC") or 0, heat = f:GetAttribute("HeatWatts") or 0, cool = f:GetAttribute("CoolWatts") or 0, state = f:GetAttribute("Heat") or "Ok" }
			end
		end
	end
	breakers = list
end

---------------------------------------------------------------- what to buy next
local shop = {}
for _, group in ipairs(Eco.Catalogue()) do for _, item in ipairs(group.Items) do shop[item.Kind] = shop[item.Kind] or {} table.insert(shop[item.Kind], item) end end
local function pay() -- dollars a minute for each unit of compute
	local gen = math.max(0, attr("Gen", -1))
	for _, g in ipairs(Gens) do if g.Gen == gen then return g.PayPerTF, g end end
	return Gens[1].PayPerTF, Gens[1]
end
local function owned() -- counts stopped computers too: they earn again once they're fixed
	local all = 0
	for _, pc in ipairs(pcs) do all = all + pc.info.compute end
	return math.max(all, attr("SiteCompute", 0) + attr("AwayCompute", 0))
end
local function gain(compute, watts) -- extra money a minute, counting power and the limit on how much people want
	local rate = pay()
	local now, cap = owned(), attr("DemandCap", 0)
	local more = compute
	if cap > 0 then more = math.max(0, math.min(cap, now + compute) - math.min(cap, now)) end
	return more * rate - Eco.BillPerMinute(math.abs(watts)) * (watts < 0 and -1 or 1), more < compute * 0.5
end
local function price(item) return (spare[item.Id] or 0) > 0 and 0 or item.Price end -- you already have one
local function unlocked(item) return Eco.Unlocked(item, { Cash = 1e18, Gen = attr("Gen", -1), Premises = attr("WorkshopBuilding", "Garage") }) end
local function cheapest(kind, fits)
	local best
	for _, item in ipairs(shop[kind] or {}) do if fits(item.Row) and unlocked(item) and (not best or item.Price < best.Price) then best = item end end
	return best
end
local function upgrade(item, pc) -- putting this card in this computer: what else it needs, and what it earns
	local card, info = item.Row, pc.info
	local out = info.free == 0 and info.cards[1] or nil
	if info.free == 0 and not out or card.Form ~= (out or info.cards[1] or {}).Form then return nil end
	local compute, watts = (card.Compute or 0) - (out and out.Compute or 0), (card.Watts or 0) - (out and out.Watts or 0)
	if compute <= 0 then return nil end
	local plan = { item = item, pc = pc, out = out, cost = price(item), extra = {}, order = { { item, 1 } }, watts = watts, compute = compute }
	if card.Form == nil then
		if info.draw + watts > info.psu then
			local psu = cheapest("Psu", function(r) return (r.CapacityWatts or 0) >= info.draw + watts end)
			if not psu then return nil end
			plan.cost = plan.cost + price(psu)
			table.insert(plan.extra, psu.Name)
			table.insert(plan.order, { psu, 1 })
		end
		local need = info.need - (out and out.RamNeedGB or 0) + (card.RamNeedGB or 0)
		if need > info.ram then
			local base = info.freeRam > 0 and info.ram or info.ram - (info.sticks[1] and info.sticks[1].RamGB or 0)
			local ram = cheapest("Ram", function(r) return base + (r.RamGB or 0) >= need end)
			if not ram then return nil end
			plan.cost = plan.cost + price(ram)
			table.insert(plan.extra, ram.Name)
			table.insert(plan.order, { ram, 1 })
		end
	end
	return plan
end
local function count(part, kind) local n = 0 for _, s in pairs(part.Sockets or {}) do if type(s) == "table" and s.Kind == kind then n = n + 1 end end return n end
local function boards(pc) -- a motherboard with more card slots, plus one card to fill the new slot
	local info, list = pc.info, {}
	if info.free > 0 or not info.board or info.board.Form ~= nil then return list end
	for _, board in ipairs(shop.Motherboard or {}) do
		local good, fits = pcall(Machine.Fits, board.Row, info.boardSpot)
		if good and fits and unlocked(board) and count(board.Row, "Gpu") > info.slots then
			for _, card in ipairs(shop.Gpu or {}) do
				if card.Row.Form == nil and unlocked(card) then
					local watts = (card.Row.Watts or 0) + (board.Row.Watts or 0) - (info.board.Watts or 0)
					local plan = { item = card, pc = pc, board = board, cost = price(card) + price(board), extra = {}, order = { { board, 1 }, { card, 1 } }, watts = watts, compute = card.Row.Compute or 0 }
					local psu = info.draw + watts > info.psu and cheapest("Psu", function(x) return (x.CapacityWatts or 0) >= info.draw + watts end)
					local need = info.need + (card.Row.RamNeedGB or 0)
					local ram = need > info.ram and cheapest("Ram", function(x) return info.ram + (x.RamGB or 0) >= need end)
					if psu then plan.cost = plan.cost + psu.Price table.insert(plan.extra, psu.Name) table.insert(plan.order, { psu, 1 }) end
					if ram then plan.cost = plan.cost + ram.Price table.insert(plan.extra, ram.Name) table.insert(plan.order, { ram, 1 }) end
					if psu ~= nil and ram ~= nil then list[#list + 1] = plan end -- nil means nothing in the shop is big enough
				end
			end
		end
	end
	return list
end
local function any() return true end
local function newComputers() -- a whole computer from parts, for every card and motherboard you can buy
	local list = {}
	local cpu, cooler, drive, fan = cheapest("Cpu", any), cheapest("Cooler", any), cheapest("Storage", any), cheapest("Fan", any)
	local lead, net = Eco.Item("PowerLead"), Eco.Item("NetLead")
	if not (cpu and cooler and drive and fan) then return list end
	for _, board in ipairs(shop.Motherboard or {}) do
		local n = count(board.Row, "Gpu")
		if n > 0 and board.Row.Form == nil and unlocked(board) then
			local case = cheapest("Case", function(x)
				if x.Form ~= nil then return false end
				for _, spot in pairs(x.Sockets or {}) do
					if type(spot) == "table" and spot.Kind == "Motherboard" then local good, fits = pcall(Machine.Fits, board.Row, spot) return good and fits == true end
				end
				return false
			end)
			for _, card in ipairs(case and shop.Gpu or {}) do
				if card.Row.Form == nil and unlocked(card) then
					local watts = n * (card.Row.Watts or 0) + (board.Row.Watts or 0) + (cpu.Row.Watts or 0) + (fan.Row.Watts or 0) + (cooler.Row.Watts or 0) + (drive.Row.Watts or 0) + 45 -- memory and a second fan draw some too
					local psu = cheapest("Psu", function(x) return (x.CapacityWatts or 0) >= watts end)
					local ram = cheapest("Ram", function(x) return (x.RamGB or 0) >= n * (card.Row.RamNeedGB or 0) end)
					if psu and ram then
						local cost = case.Price + board.Price + cpu.Price + cooler.Price + drive.Price + fan.Price + psu.Price + ram.Price + n * card.Price + (lead and lead.Price or 0) + (net and net.Price or 0)
						local order = { { case, 1 }, { board, 1 }, { cpu, 1 }, { cooler, 1 }, { ram, 1 }, { drive, 1 }, { fan, 1 }, { psu, 1 }, { card, n } }
						if lead then table.insert(order, { lead, 1 }) end
						if net then table.insert(order, { net, 1 }) end
						list[#list + 1] = { item = card, cost = cost, extra = {}, order = order, watts = watts, compute = n * (card.Row.Compute or 0), new = n, parts = table.concat({ case.Name, board.Name, cpu.Name, cooler.Name, ram.Name, drive.Name, fan.Name, psu.Name, "power and network lead" }, ", ") }
					end
				end
			end
		end
	end
	return list
end
-- what a stopped computer is missing, and the cheapest part that fixes it. nil when it's already lying on your lot
local NEEDS = { NoStorage = "Storage", NoCpu = "Cpu", NoCooler = "Cooler", NoRam = "Ram", NoPsu = "Psu", NoGpu = "Gpu", NoMotherboard = "Motherboard", NoBoard = "Motherboard", NoFan = "Fan", PsuTooSmall = "Psu" }
local function missing(pc)
	local lead = pc.need == "NoPower" and "Power" or pc.need == "NoNetwork" and "Net" or nil
	local kind = NEEDS[pc.need]
	if not myLot or not (lead or kind) then return nil end
	if lead then
		local port = pc.obj:FindFirstChild("Port_" .. lead, true)
		if not port or port:GetAttribute("Plugged") then return nil end
		local cables = myLot:FindFirstChild("Cables")
		for _, c in ipairs(cables and cables:GetChildren() or {}) do
			if c:GetAttribute("PortType") == lead then for _, e in ipairs(c:GetChildren()) do if e:GetAttribute("Kind") == "Plug" and e:GetAttribute("State") ~= "Plugged" then return nil end end end
		end
		return Eco.Item(lead .. "Lead")
	end
	if pc.need == "PsuTooSmall" then -- it has one, but a bigger one is needed
		local function strong(row) return row and row.Kind == "Psu" and row.Form == nil and (row.CapacityWatts or 0) >= pc.info.draw end
		for _, o in ipairs(myLot.Objects:GetChildren()) do
			local box = o:GetAttribute("Kind") == "Box"
			if strong(Machine.Part(box and o:GetAttribute("Contains") or o:GetAttribute("PartId") or "")) and not (box and o:GetAttribute("Open") == true) then return nil end
		end
		return cheapest("Psu", strong)
	end
	for _, o in ipairs(myLot.Objects:GetChildren()) do
		local held = o:GetAttribute("Kind") == "Box" and Machine.Part(o:GetAttribute("Contains") or "")
		if o:GetAttribute("Kind") == kind or held and held.Kind == kind and o:GetAttribute("Open") ~= true then return nil end
	end
	for _, k in ipairs(pc.info.sockets) do
		if k.Kind == kind and not k.Part then return cheapest(kind, function(row) local good, fits = pcall(Machine.Fits, row, k) return good and fits == true end) end
	end
end
local function plans()
	local list, locked = {}, nil
	local spare = 0 -- the most power any one breaker still has to give
	for _, b in ipairs(breakers) do spare = math.max(spare, b.most * 0.9 - b.watts) end
	for _, item in ipairs(shop.Gpu or {}) do
		local yes, _, why = unlocked(item)
		if yes then
			local best
			for _, pc in ipairs(pcs) do
				local p = upgrade(item, pc)
				if p then
					p.gain, p.full = gain(p.compute, p.watts)
					p.back = p.gain > 0 and p.cost / p.gain or math.huge
					if not best or p.back < best.back then best = p end
				end
			end
			if best then list[#list + 1] = best end
		elseif not locked or item.Price < locked.item.Price then
			locked = { item = item, why = why }
		end
	end
	local wider = {}
	for _, pc in ipairs(pcs) do for _, p in ipairs(boards(pc)) do wider[#wider + 1] = p end end
	for _, p in ipairs(newComputers()) do wider[#wider + 1] = p end
	for _, p in ipairs(wider) do
		p.gain, p.full = gain(p.compute, p.watts)
		p.back = p.gain > 0 and p.cost / p.gain or math.huge
		if p.gain > 0 then list[#list + 1] = p end
	end
	for _, item in ipairs(shop.Built or {}) do
		if unlocked(item) then
			local compute, watts = 0, 0
			for _, id in ipairs(item.Parts or {}) do
				local part = Machine.Part(id)
				if part then compute, watts = compute + (part.Compute or 0), watts + (part.Watts or 0) end
			end
			if compute > 0 then
				local p = { item = item, cost = item.Price, extra = {}, order = { { item, 1 } }, compute = compute, watts = watts, built = true }
				p.gain, p.full = gain(compute, watts)
				p.back = p.gain > 0 and p.cost / p.gain or math.huge
				list[#list + 1] = p
			end
		end
	end
	for _, p in ipairs(list) do p.trips = #breakers > 0 and p.watts > spare end
	table.sort(list, function(a, b)
		if a.trips ~= b.trips then return b.trips end
		if a.back ~= b.back then return a.back < b.back end
		return a.cost < b.cost
	end)
	return list, locked
end

---------------------------------------------------------------- labels on parts lying around
local screen = Instance.new("ScreenGui")
screen.Name, screen.ResetOnSpawn, screen.IgnoreGuiInset, screen.DisplayOrder = "Port0Lab", false, true, 5
if not pcall(function() screen.Parent = gethui and gethui() or game:GetService("CoreGui") end) then screen.Parent = me:WaitForChild("PlayerGui") end
local tags = {}
local function draw()
	local cam, n = workspace.CurrentCamera, 0
	if cam and cfg.parts then
		for _, t in ipairs(loose) do
			if t.obj.Parent and n < 40 then
				local spot = t.obj:GetPivot().Position
				local away = (spot - cam.CFrame.Position).Magnitude
				local p, seen = cam:WorldToViewportPoint(spot + Vector3.new(0, 1, 0))
				if seen and away > 3 and away < 400 then
					n = n + 1
					if not tags[n] then
						local l = Instance.new("TextLabel")
						l.AnchorPoint, l.BackgroundTransparency, l.Size = Vector2.new(0.5, 1), 1, UDim2.fromOffset(240, 18)
						l.Font, l.TextSize, l.TextStrokeTransparency, l.Parent = Enum.Font.BuilderSansBold, 15, 0.35, screen
						tags[n] = l
					end
					tags[n].Position, tags[n].Visible = UDim2.fromOffset(p.X, p.Y), true
					tags[n].Text, tags[n].TextColor3 = t.name, t.junk and Color3.fromRGB(148, 148, 157) or Color3.fromRGB(74, 222, 128)
				end
			end
		end
	end
	for i = n + 1, #tags do tags[i].Visible = false end
end

---------------------------------------------------------------- menu
local Window = UI:Window({
	Title = "Build an AI", Subtitle = "Build an AI", Key = Enum.KeyCode.RightShift,
	OnClose = function()
		open = false
		for _, c in ipairs(conns) do c:Disconnect() end
		screen:Destroy()
	end,
})
local pressBuy, pressTrain, choose, forget = nil, nil, nil, function() end -- filled in below
local name, reason, botStatus
local Home = Window:Tab("Overview", "home", "Your lab right now, and the one thing to do next")
local stats = Home:Stats({ "Cash", "Profit a minute", "Compute", "Your AI" })
local best = Home:Card({ Title = "Looking at your lab", OnAction = function() pressBuy("best") end })
local lesson = Home:Card({ Title = "Looking at your AI", OnAction = function() pressTrain() end })
Home:Section("Since you opened this")
local session = Home:List()

local Buy = Window:Tab("What to buy", "search", "Ranked by how fast it pays for itself. Click one for details")
local detail = Buy:Card({ Title = "Looking at the shop", OnAction = function() pressBuy("picked") end })
Buy:Section("Everything worth buying", "Prices include the extra parts it needs")
local ranked = Buy:List({ Empty = "Nothing yet. Build a computer first.", OnClick = function(row) choose(row.Key) end })
Buy:Section("Next goals")
local goals = Buy:List({ Empty = "You're at the top." })

local Health = Window:Tab("Power and heat", "eye", "Spot trouble before it stops your computers")
Health:Section("Computers")
local machines = Health:List({ Empty = "No computers yet." })
Health:Section("Breakers", "Over 100% and it trips")
local power = Health:List({ Empty = "No breaker panel found." })
Health:Section("Room")
local heat = Health:List({ Empty = "No thermometer found." })

local Farm = Window:Tab("Farm", "bot", "Presses the game's own buttons for you")
local pilot, botRow = {}, nil
Farm:Section("Autopilot", "Trains, buys, builds and repeats for as long as your PC is on. The game's server can see this, so it's easier to notice than the advisor.")
local autopilot = Farm:Toggle({ Name = "Autopilot 24/7", Info = "Everything below, plus stay connected and come back", Default = false, Callback = function(v)
	for _, h in ipairs(pilot) do h:Set(v) end
	for _, flag in ipairs(v and { "XAfk", "XBack" } or {}) do if UI.Flags[flag] then UI.Flags[flag]:Set(true) end end
end })
botRow = Farm:List({ Empty = "The builder is off." })
local awayToggle
local away = UI:Away({ OnHide = function() if awayToggle then awayToggle:Set(false) end end })
awayToggle = Farm:Toggle({ Name = "Progress screen", Info = "Covers the game and stops drawing it, so your PC stays cool", Default = false, Callback = function(v) away:Show(v) end })
Farm:Section("One by one", "Always off when you start.")
pilot[1] = Farm:Toggle({ Name = "Auto train", Info = "Starts the next AI as soon as one is done", Default = false, Callback = function(v) cfg.train = v end })
pilot[2] = Farm:Toggle({ Name = "Auto buy the best upgrade", Info = "Orders it with in-game cash", Default = false, Callback = function(v) cfg.buy = v if not v then forget() end end })
pilot[3] = Farm:Toggle({ Name = "Auto install", Info = "Walks over, opens boxes, puts parts in and plugs in", Default = false, Callback = function(v) cfg.build = v end })
pilot[4] = Farm:Toggle({ Name = "Throw away empty boxes", Info = "So deliveries always have room. Needs auto install", Default = false, Callback = function(v) cfg.tidy = v end })
pilot[5] = Farm:Toggle({ Name = "Auto reset breakers", Info = "Switches one back on after it trips, 3 tries at most", Default = false, Callback = function(v) cfg.breaker = v end })
pilot[6] = Farm:Toggle({ Name = "Auto daily crate", Info = "Claims the free one when it's ready", Default = false, Callback = function(v) cfg.crate = v end })
pilot[7] = Farm:Toggle({ Name = "Auto season rewards", Info = "Claims the ones you've already earned", Default = false, Callback = function(v) cfg.season = v end })
Farm:Slider({ Name = "Always keep", Info = "Cash it won't spend, in dollars", Min = 0, Max = 1000, Step = 20, Default = 20, Flag = "Keep", Callback = function(n) cfg.keep = n end })
Farm:Section("What it did")
local diary = Farm:List({ Empty = "Nothing yet." })

UI:Extras(Window, { Resume = [[getgenv().Port0Resume = true
local ok, code = pcall(readfile, "Port0/build-an-ai.lua")
loadstring(ok and code or game:HttpGet("https://port0-loader.onrender.com/games/build-an-ai.lua"))()]] })
UI:AI(Window, { Rules = "The game is Build an AI: you build computers, train AIs and earn money for every TF of compute.", Ideas = { "What should I do next?", "Why is my PC stopped?", "Always keep $500" }, Facts = function()
	local _, g = pay()
	local list, bits = plans(), {}
	for i = 1, math.min(4, #list) do bits[i] = name(list[i]) .. " costs " .. money(list[i].cost) .. " and earns " .. money(list[i].gain) .. " a minute" end
	local rigs = {}
	for i, pc in ipairs(pcs) do rigs[i] = pc.title .. " " .. pc.info.compute .. " TF " .. (pc.running and "running" or "stopped: " .. reason(pc.need)) end
	return ("cash %s, income %s a minute, bill %s a minute, AI %s, demand %s TF. Computers: %s. Best buys: %s. Builder: %s"):format(money(cash()), money(attr("IncomePerMin", 0)), money(attr("BillPerMin", 0)), attr("Gen", -1) < 0 and "none" or g.Name, short(attr("DemandCap", 0)), table.concat(rigs, "; "), table.concat(bits, "; "), botStatus())
end })
local Set = Window:Tab("Settings", "settings", "Labels and messages")
Set:Toggle({ Name = "Show parts and boxes", Info = "Labels on everything lying around on your lot", Default = true, Flag = "Parts", Callback = function(v) cfg.parts = v end })
Set:Toggle({ Name = "Tell me when I can afford the best buy", Default = true, Flag = "Afford", Callback = function(v) cfg.afford = v end })
Set:Toggle({ Name = "Tell me about trouble", Info = "Breakers, heat, glitches and computers that stop", Default = true, Flag = "Trouble", Callback = function(v) cfg.trouble = v end })
Set:Toggle({ Name = "Tell me when my AI is done", Default = true, Flag = "Done", Callback = function(v) cfg.done = v end })

---------------------------------------------------------------- keeping it up to date
function name(p) return p.board and p.board.Name .. " + " .. p.item.Name or p.new and "New PC with " .. (p.new > 1 and p.new .. "x " or "") .. p.item.Name or p.item.Name end
local WHY = { PsuTooSmall = "a bigger power supply", NoNetwork = "no network cable", NoPower = "no power" }
function reason(id) return WHY[id] or (id:gsub("(%l)(%u)", "%1 %2"):lower()) end
local function describe(p)
	local how = p.board and "a bigger motherboard for your " .. p.pc.title .. ", then a second card in it" or p.new and "all parts: " .. p.parts or p.built and "ready-made computer" or p.out and "replaces " .. p.out.Name or "goes in an open slot"
	if #p.extra > 0 then how = how .. ", also needs " .. table.concat(p.extra, " and ") end
	return how
end
local notes = {}
local function wrote(text, bad)
	table.insert(notes, 1, { Title = text, Value = os.date("%H:%M"), Tone = bad and "bad" or nil })
	notes[9] = nil
	diary:Set(notes)
end
local io = {} -- the only calls this script can make
local CALLS = { TrainingIntent = true, ShopIntent = true, CrateIntent = true, SeasonIntent = true, BreakerIntent = true, PartIntent = true, PowerIntent = true }
function io.call(remoteName, ...)
	if not CALLS[remoteName] then return false, "not allowed" end
	local remote = RS.Shared.RBXUtil.Net:FindFirstChild("RF/" .. remoteName)
	if not remote then return false, "not found" end
	local all = table.pack(pcall(remote.InvokeServer, remote, ...))
	if not all[1] then return false, tostring(all[2]) end
	return table.unpack(all, 2, all.n)
end
local function words(answer, text) return tostring(type(text) == "string" and text ~= "" and text or answer or "no answer") end
local waiting, waitingSince, busy, ordering, forNew = nil, 0, false, false, false -- forNew: those parts are for a whole new computer -- waiting = the compute you had when parts were ordered
local target, targetKey, tried = nil, nil, {} -- the computer the last order was for, and plans that didn't work out
forget = function() waiting, target = nil, nil table.clear(tried) end
local function planKey(p) return name(p) .. (p.pc and p.pc.obj.Name or "") end
local function order(plan) -- buys everything a plan needs with in-game cash
	if ordering then return end
	ordering = true
	forNew = plan.new ~= nil
	target, targetKey = plan.pc and plan.pc.obj:GetAttribute("Uid") or nil, planKey(plan)
	waiting, waitingSince = owned(), os.clock() -- set first, so auto buy can't order the same thing again
	local count, failed = 0, nil
	local good, why = pcall(function()
		for _, o in ipairs(plan.order) do
			local need = o[2] - (plan.new and 0 or spare[o[1].Id] or 0) -- parts you already have aren't bought twice
			local yes, answer, text = true, nil, nil
			for _ = 1, need > 0 and 15 or 0 do
				yes, answer, text = io.call("ShopIntent", "Buy", o[1].Id, need)
				if yes == true or answer ~= "TooManyOrders" or not open then break end
				task.wait(6) -- the shop takes 12 orders at a time, so wait for a delivery
			end
			if yes ~= true then failed = o[1].Name .. ": " .. words(answer, text) break end
			count = count + 1
			wrote((need > 0 and "Ordered " or "Using your spare ") .. (need > 1 and need .. "x " or "") .. o[1].Name)
			task.wait(0.6)
		end
	end)
	ordering = false
	if not good then failed = "something went wrong" warn("[Port0] Build an AI order: " .. tostring(why)) end
	if count == 0 then waiting = nil end
	if failed then
		wrote("Couldn't order " .. failed, true)
		UI:Notify({ Title = count > 0 and "Only part of it was ordered" or "Couldn't order it", Text = failed, Duration = 8 })
	else
		UI:Notify({ Title = "Ordered: " .. name(plan), Text = "Put it in when it arrives.", Duration = 8 })
	end
end
local function training() return run.RunGen ~= nil or attr("TrainPhase", "") ~= "" end
local function train()
	local yes, answer, text = io.call("TrainingIntent", "StartRun")
	if yes == true then wrote("Started training the next AI") end
	return yes == true, words(answer, text)
end
local nextTrain, nextCrate, nextBuy, nextSeason = 0, 0, 0, 0
local fixed = {} -- missing parts already on their way
local function orderFix(item)
	if (fixed[item.Id] or 0) > os.clock() then return end
	fixed[item.Id] = os.clock() + 180 -- deliveries take a minute at most
	local yes, answer, text = io.call("ShopIntent", "Buy", item.Id, 1)
	wrote(yes == true and "Ordered the missing " .. item.Name or "Couldn't order " .. item.Name .. ": " .. words(answer, text), yes ~= true)
	if yes ~= true then fixed[item.Id] = os.clock() + 20 end
end
local wasOn, tries = {}, {} -- breakers this script saw switched on, and how often it reset them
local function farm(top, broken, have)
	if busy or ordering then return end
	busy = true
	task.spawn(function()
		local good, why = pcall(function()
			local clock = os.clock()
			if cfg.train and clock > nextTrain and not training() then
				nextTrain = clock + 20
				train()
			end
			if cfg.crate and clock > nextCrate and workspace:GetServerTimeNow() >= attr("DailyCrateAt", math.huge) then
				nextCrate = clock + 60
				local answer = io.call("CrateIntent", "Daily", "Daily")
				if type(answer) == "table" and answer.Ok == true then wrote("Claimed the free daily crate") end
			end
			if cfg.season and clock > nextSeason and attr("SeasonClaimable", 0) > 0 then
				nextSeason = clock + 60
				if io.call("SeasonIntent", "ClaimAll") == true then wrote("Claimed your season rewards") end
			end
			for _, b in ipairs(breakers) do
				if b.on then
					wasOn[b.n] = true
					if tries[b.n] and clock - tries[b.n].at > 60 then tries[b.n] = nil end -- it held for a minute
				elseif cfg.breaker and wasOn[b.n] then
					local t = tries[b.n] or { count = 0, at = 0 }
					if t.count < 3 and clock - t.at > 8 then
						tries[b.n] = { count = t.count + 1, at = clock }
						local yes = io.call("BreakerIntent", b.n, true)
						wrote(yes == true and "Switched " .. b.name .. " back on" or "Couldn't switch " .. b.name .. " on", yes ~= true)
					end
				end
			end
			local part = nil
			for _, pc in ipairs(cfg.buy and not ordering and pcs or {}) do if not part and not pc.running and pc.info.parts > 0 then part = missing(pc) end end
			part = part and (not waiting or clock - waitingSince > 150) and part or nil -- right after an order it may just be in the mail
			if part and part.Price <= have then orderFix(part) end -- a stopped computer comes before "always keep"
			if waiting and owned() > waiting then waiting, target, tried[targetKey or ""] = nil, nil, nil wrote("Upgrade is in, looking for the next one") end
			if waiting and clock - waitingSince > (cfg.build and 240 or 900) then -- it never made a difference: after two tries leave that plan alone
				tried[targetKey or ""] = (tried[targetKey or ""] or 0) + 1
				waiting, target = nil, nil
			end
			if cfg.buy and not waiting and not broken and clock > nextBuy and top and top.back < math.huge and not top.trips and top.cost <= have - cfg.keep then
				nextBuy = clock + 15
				order(top)
			end
		end)
		if not good then warn("[Port0] Build an AI farm: " .. tostring(why)) end
		busy = false
	end)
end
---------------------------------------------------------------- the builder: opens boxes, seats parts, plugs in leads
local UIS, Paths = game:GetService("UserInputService"), game:GetService("PathfindingService")
local PARTS = { Motherboard = 1, Psu = 2, Cpu = 3, Cooler = 4, Ram = 5, Gpu = 6, Storage = 7, Fan = 8 } -- also the order to put them in
local bot = { status = "Off", tone = nil, busy = false, mine = nil, failed = {}, handsOff = 0, power = {}, never = {} }
function botStatus() return bot.status end
local MOVE = { Enum.KeyCode.W, Enum.KeyCode.A, Enum.KeyCode.S, Enum.KeyCode.D, Enum.KeyCode.Space }
local function takeover() -- you're moving yourself, so the builder waits
	if not UIS:GetFocusedTextBox() then for _, k in ipairs(MOVE) do if UIS:IsKeyDown(k) then bot.handsOff = os.clock() + 6 end end end
	return os.clock() < bot.handsOff
end
local function live() return open and cfg.build and not takeover() end
local function body() local c = me.Character return c and c:FindFirstChild("HumanoidRootPart"), c and c:FindFirstChildOfClass("Humanoid") end
local function near(obj)
	local root = body()
	if not root or not obj.Parent then return false end
	if (root.Position - obj:GetPivot().Position).Magnitude < 6.3 then return true end -- the game allows 8
	local good, yes = pcall(Handling.InReach, root.Position, obj, -1.8)
	return good and yes == true
end
local function walled(from, to, also) -- is there a wall between these two points?
	local gap = to - from
	if gap.Magnitude < 1 then return false end
	local ray = RaycastParams.new()
	ray.FilterType, ray.FilterDescendantsInstances = Enum.RaycastFilterType.Exclude, { me.Character, myLot:FindFirstChild("Objects"), myLot:FindFirstChild("Cables"), also }
	return workspace:Raycast(from, gap * (1 - math.min(0.8, gap.Magnitude * 0.5) / gap.Magnitude), ray) ~= nil
end
local function route(obj, root) -- a walk that ends next to it, on the same side of the wall
	local pos, list = obj:GetPivot().Position, {}
	local ray = RaycastParams.new()
	ray.FilterType, ray.FilterDescendantsInstances = Enum.RaycastFilterType.Exclude, { me.Character }
	for _, d in ipairs({ 3, 4.5, 6 }) do
		for a = 0, 330, 30 do
			local q = Vector3.new(pos.X + math.cos(math.rad(a)) * d, root.Position.Y, pos.Z + math.sin(math.rad(a)) * d)
			local floor = workspace:Raycast(q, Vector3.new(0, -7, 0), ray)
			if floor and q.Y - floor.Position.Y > 2 and (q - pos).Magnitude < 5.8 and not walled(q, pos, obj) then list[#list + 1] = floor.Position + Vector3.new(0, 0.3, 0) end
		end
	end
	table.sort(list, function(m, n) return (m - root.Position).Magnitude < (n - root.Position).Magnitude end)
	for i = 1, math.min(#list, 8) do
		local path = Paths:CreatePath({ AgentRadius = 1.6, AgentHeight = 5, AgentCanJump = true })
		local good = pcall(path.ComputeAsync, path, root.Position, list[i])
		if good and path.Status == Enum.PathStatus.Success then return path:GetWaypoints() end
	end
end
local function go(obj) -- walks like you would
	local root, human = body()
	if not root or not human then return false end
	for _ = 1, 3 do
		if near(obj) then human:MoveTo(root.Position) return true end
		local goal = obj:GetPivot().Position
		local points = route(obj, root) or { { Position = goal } }
		for i = math.min(2, #points), #points do
			local spot, limit = points[i].Position, os.clock() + 3.5
			human:MoveTo(spot)
			while os.clock() < limit do
				if not live() then human:MoveTo(root.Position) return false end
				if near(obj) then human:MoveTo(root.Position) task.wait(0.35) return true end
				if ((root.Position - spot) * Vector3.new(1, 0, 1)).Magnitude < (i == #points and 0.4 or 1.5) then break end -- the last step has to be exact
				task.wait(0.05)
			end
		end
	end
	return near(obj)
end
local function each() -- everything on your lot, leads included
	local list = {}
	if myLot and myLot.Parent then
		for _, o in ipairs(myLot.Objects:GetChildren()) do list[#list + 1] = o end
		local cables = myLot:FindFirstChild("Cables")
		for _, c in ipairs(cables and cables:GetChildren() or {}) do for _, e in ipairs(c:GetChildren()) do if e:GetAttribute("Kind") == "Plug" then list[#list + 1] = e end end end
	end
	return list
end
local function inHand() for _, o in ipairs(each()) do if o:GetAttribute("State") == "Held" and o:GetAttribute("Holder") == me.UserId then return o end end end
local function machineOf(case) local good, m = pcall(function() return Machine.Deserialise(Http:JSONDecode(case:GetAttribute("MachineJson"))) end) return good and m or nil end
local function send(remoteName, verb, ...) -- true, or false and the game's reason
	local yes, code, why = io.call(remoteName, verb, ...)
	if yes ~= true and code == "TooFar" then -- with a slow connection the game still sees you a step back
		task.wait(0.7)
		yes, code, why = io.call(remoteName, verb, ...)
	end
	task.wait(0.25)
	return yes == true, words(code, why)
end
local function act(verb, ...) return send("PartIntent", verb, ...) end
local function plug(verb, ...) return send("PowerIntent", verb, ...) end
local function take(obj)
	if not go(obj) then return false, "couldn't get there" end
	local lead = obj:GetAttribute("Intent") == "PowerIntent"
	local yes, why = (lead and plug or act)("Take", obj:GetAttribute("Uid"))
	if yes then bot.mine = obj:GetAttribute("Uid") end
	return yes, why
end
local function restSpot(obj, points) -- a free, flat place for it
	local good, part = pcall(Handling.RootOf, obj)
	local size = good and part and part.Size or obj:GetExtentsSize()
	local skip = { me.Character, obj }
	local ray = RaycastParams.new()
	ray.FilterType, ray.FilterDescendantsInstances = Enum.RaycastFilterType.Exclude, skip
	for _, p in ipairs(points) do
		local hit = workspace:Raycast(p + Vector3.new(0, 2, 0), Vector3.new(0, -9, 0), ray)
		if hit and hit.Instance:IsDescendantOf(myLot) and not hit.Instance:IsDescendantOf(myLot.Objects) and hit.Position.Y < p.Y then
			local fine, spot = pcall(Handling.Settle, CFrame.new(hit.Position + Vector3.new(0, size.Y / 2 + 0.1, 0)), size, skip)
			if fine and spot then return spot end
		end
	end
end
local function around(center, from, to)
	local list = {}
	for d = from, to, 1.5 do for a = 0, 330, 30 do list[#list + 1] = center + Vector3.new(math.cos(math.rad(a)) * d, 0, math.sin(math.rad(a)) * d) end end
	return list
end
local function putDown(obj)
	local root = body()
	local spot = root and restSpot(obj, around(root.Position, 3, 6))
	if not spot then return false, "no free spot to put it down" end
	local yes, why = act("PutDown", obj:GetAttribute("Uid"), spot)
	if yes then bot.mine = nil end
	return yes, why
end
local function dropLead(obj)
	-- with one end plugged in it only reaches the floor near that computer, so walk back there first
	for _, e in ipairs(obj.Parent and obj.Parent:GetChildren() or {}) do
		if e ~= obj and e:GetAttribute("State") == "Plugged" then
			local host = myLot.Objects:FindFirstChild((e:GetAttribute("Port") or ""):match("^(.-)/") or "")
			if host then go(host) end
		end
	end
	local root = body()
	local spot = root and restSpot(obj, around(root.Position, 2.5, 6))
	local yes, why = plug("PutDown", obj:GetAttribute("Uid"), spot)
	if yes then bot.mine = nil end
	return yes, why
end
local function slotsOf(row) return count(row, "Gpu") end
local function grade(row) return row.Kind == "Gpu" and (row.Compute or 0) or row.Kind == "Psu" and (row.CapacityWatts or 0) or row.Kind == "Ram" and (row.RamGB or 0) or row.Kind == "Motherboard" and slotsOf(row) or 0 end
local function powered(m, row, old) -- would this card still have enough power and memory?
	if row.Kind ~= "Gpu" then return true end
	local good, sum = pcall(Machine.Summary, m)
	if not good then return true end
	local cap, draw, ram, need = sum.PsuCapacity or 0, (sum.Draw or 0) + (row.Watts or 0) - (old and old.Watts or 0), 0, (row.RamNeedGB or 0) - (old and old.RamNeedGB or 0)
	for _, k in ipairs(Machine.Sockets(m)) do
		local part = k.Part and Machine.Part(k.Part.Id)
		if part then ram, need = ram + (part.RamGB or 0), need + (part.RamNeedGB or 0) end
	end
	return (cap == 0 or draw <= cap) and (ram == 0 or need <= ram)
end
local function freePorts(kind) -- every wall socket or router port with room
	local list = {}
	for _, d in ipairs(myLot:GetDescendants()) do
		if d:IsA("Attachment") and d:GetAttribute("PortType") == kind and d:GetAttribute("PortRole") == "Source" and d:GetAttribute("Plugged") == nil then
			local x = d.Parent
			while x and x ~= myLot and x:GetAttribute("HostKind") == nil do x = x.Parent end
			if x and x ~= myLot and x:GetAttribute("HostKind") ~= "Machine" then
				local b = breakers[x:GetAttribute("Circuit") or 0]
				list[#list + 1] = { host = x, port = d.Name:match("^Port_(.+)$"), pos = d.WorldPosition, full = b ~= nil and b.most > 0 and b.watts / b.most > 0.8 }
			end
		end
	end
	return list
end
local function freePort(kind, from) -- the best one: nearest, but not on a breaker that's almost full
	local best, score
	for _, x in ipairs(freePorts(kind)) do
		local away = (x.pos - from).Magnitude + (x.full and 100 or 0)
		if not score or away < score then best, score = x, away end
	end
	return best, score
end
local function longest(leads, kind) -- how far your longest unused lead reaches
	local most = 0
	for _, e in ipairs(leads) do if e:GetAttribute("PortType") == kind and e:GetAttribute("State") ~= "Plugged" then most = math.max(most, e:GetAttribute("Length") or 0) end end
	return (most > 0 and most or 12) - 1.5
end
local badSpots = {}
local function placesFor(leads) -- floor and desk spots that reach both a socket and the router, best first
	local list, power, net = {}, freePorts("Power"), freePorts("Net")
	local far, wide = longest(leads, "Power"), longest(leads, "Net")
	local ray = RaycastParams.new()
	ray.FilterType, ray.FilterDescendantsInstances = Enum.RaycastFilterType.Exclude, { me.Character, myLot.Objects }
	local done = {}
	for _, a in ipairs(power) do
		if not done[a.host] and #net > 0 then
			done[a.host] = true
			for x = -10, 10, 1.25 do
				for z = -10, 10, 1.25 do
					local q = Vector3.new(a.pos.X + x, a.pos.Y, a.pos.Z + z)
					local away, up = (q - a.pos).Magnitude, math.huge
					for _, b in ipairs(net) do up = math.min(up, (q - b.pos).Magnitude) end
					local key = math.floor(q.X) .. "/" .. math.floor(q.Z)
					if away > 2 and away < far and up < wide and not badSpots[key] then
						local toWall = a.pos - q
						local hit = workspace:Raycast(q, toWall * math.max(0, 1 - 0.7 / toWall.Magnitude), ray)
						list[#list + 1] = { q, away + (a.full and 100 or 0) + (hit and 50 or 0), key } -- something in between: probably another room
					end
				end
			end
		end
	end
	table.sort(list, function(m, n) return m[2] < n[2] end)
	return list
end
local nextJob
function nextJob() -- the first useful thing to do: { key, text, run }
	local boxes, parts, cases, lying, covered, leads = {}, {}, {}, {}, {}, {}
	for _, o in ipairs(each()) do
		local kind, state = o:GetAttribute("Kind"), o:GetAttribute("State")
		if o:GetAttribute("On") then covered[o:GetAttribute("On")] = true end
		if kind == "Plug" then leads[#leads + 1] = o
		elseif state == "Loose" and kind == "Box" then boxes[#boxes + 1] = o
		elseif kind == "Case" and o:GetAttribute("MachineJson") then cases[#cases + 1] = o
		elseif state == "Loose" and PARTS[kind] and not o:GetAttribute("Locked") then
			local row = Machine.Part(o:GetAttribute("PartId"))
			if row then parts[#parts + 1] = { obj = o, row = row, uid = o:GetAttribute("Uid"), name = o:GetAttribute("Title") or row.Name } end
		end
	end
	local function fresh(key) local f = bot.failed[key] return not f or os.clock() > f.till end
	local function job(key, text, run) return fresh(key) and { key = key, text = text, run = run } or nil end

	local machines = {}
	for _, c in ipairs(cases) do if c:GetAttribute("State") ~= "Held" then local m = machineOf(c) if m then machines[#machines + 1] = { case = c, m = m, uid = c:GetAttribute("Uid"), title = c:GetAttribute("Title") or "computer" } end end end
	table.sort(machines, function(m, n) if (m.uid == target) ~= (n.uid == target) then return m.uid == target end return m.uid < n.uid end) -- parts go to the computer they were bought for
	-- parts for a new computer aren't used to upgrade an old one
	local function lacks(x, kind) for _, k in ipairs(Machine.Sockets(x.m)) do if k.Part and k.Kind == kind then return false end end return true end
	local unfinished = false
	for _, x in ipairs(machines) do
		x.lacking = 0
		for _, kind in ipairs({ "Motherboard", "Psu", "Cpu", "Cooler", "Ram", "Gpu", "Storage", "Fan" }) do if lacks(x, kind) then x.lacking = x.lacking + 1 end end
		if x.lacking > 0 and Machine.Part(x.case:GetAttribute("PartId")).Form == nil then unfinished = true end
	end
	local saving = unfinished or waiting ~= nil and forNew and os.clock() - waitingSince < 240
	-- a lead that's plugged into a computer but can't reach a socket comes out again, so the computer can move
	for _, x in ipairs(machines) do
		for _, port in ipairs({ "Power", "Net" }) do
			local at = x.case:FindFirstChild("Port_" .. port, true)
			local mineEnd, near_ = at and at:GetAttribute("Plugged"), nil
			for _, e in ipairs(mineEnd and x.case:GetAttribute("Running") ~= true and leads or {}) do if e:GetAttribute("Uid") == mineEnd then near_ = e end end
			if near_ then
				local other
				for _, q in ipairs(leads) do if q ~= near_ and q:GetAttribute("Cable") == near_:GetAttribute("Cable") then other = q end end
				local _, gap = freePort(port, x.case:GetPivot().Position)
				if other and other:GetAttribute("State") == "Loose" and (gap or 0) % 100 > (near_:GetAttribute("Length") or 12) then
					local j = job("unplug" .. mineEnd, "Unplugging " .. x.title .. " so it can move", function()
						local yes, why = take(near_)
						if not yes then return false, why end
						return dropLead(near_)
					end)
					if j then return j end
				end
			end
		end
	end
	-- a new case goes on the floor, close to a socket and the router
	for _, c in ipairs(cases) do
		local on = c:GetAttribute("On")
		local pw, net = c:FindFirstChild("Port_Power", true), c:FindFirstChild("Port_Net", true)
		if c:GetAttribute("State") == "Loose" and pw and net and pw:GetAttribute("Plugged") == nil and net:GetAttribute("Plugged") == nil and not c:GetAttribute("Rail") then
			local here = c:GetPivot().Position
			local a, da = freePort("Power", here)
			local b, db = freePort("Net", here)
			local cut = a ~= nil and walled(here + Vector3.new(0, 1, 0), a.pos, a.host)
			if a and b and (on or cut or da > longest(leads, "Power") or db > longest(leads, "Net")) then
				local j = job("case" .. c.Name, "Finding a spot for " .. tostring(c:GetAttribute("Title")), function()
					local spot, key
					for _, q in ipairs(placesFor(leads)) do
						spot = restSpot(c, { q[1] })
						if spot then key = q[3] break end
					end
					if not spot then
						if cfg.buy and longest(leads, "Net") < 12 then orderFix(Eco.Item("NetLeadLong")) return false, "it needs a longer network lead" end
						return false, "no free spot that reaches a socket and the router"
					end
					local yes, why = take(c)
					if not yes then return false, why end
					local mark = Instance.new("Part") -- only on your screen, something to walk to
					mark.Anchored, mark.CanCollide, mark.CanQuery, mark.Transparency, mark.Size, mark.CFrame, mark.Parent = true, false, false, 1, Vector3.one, spot, workspace
					local there = go(mark)
					mark:Destroy()
					if there then yes, why = act("PutDown", c:GetAttribute("Uid"), spot) else yes, why = false, "couldn't get there" end
					if yes then bot.mine = nil elseif live() then badSpots[key] = true putDown(c) end
					return yes, why
				end)
				if j then return j end
			end
		end
	end
	-- leads: the computer's end first, then the wall or the router
	for _, x in ipairs(machines) do if x.lacking == 0 then
		for _, port in ipairs({ "Power", "Net" }) do
			local at = x.case:FindFirstChild("Port_" .. port, true)
			if at and not x.case:GetAttribute("On") then
				local mineEnd = at:GetAttribute("Plugged")
				local first, second
				local _, gap = freePort(port, x.case:GetPivot().Position)
				gap = (gap or 0) % 100
				for _, e in ipairs(leads) do
					if e:GetAttribute("PortType") == port then
						local other
						for _, q in ipairs(leads) do if q ~= e and q:GetAttribute("Cable") == e:GetAttribute("Cable") then other = q end end
						if mineEnd == nil and e:GetAttribute("State") ~= "Plugged" and other and (e:GetAttribute("Length") or 12) > gap then
							local source = other:GetAttribute("State") == "Plugged"
							if not source or not (other:GetAttribute("Port") or ""):find("^p%d") then if not first or source then first = e end end
						elseif mineEnd ~= nil and e:GetAttribute("Uid") == mineEnd and other and other:GetAttribute("State") ~= "Plugged" and (e:GetAttribute("Length") or 12) > gap then second = other end
					end
				end
				if first then
					local j = job("lead" .. first:GetAttribute("Uid"), "Plugging the " .. port:lower() .. " lead into " .. x.title, function()
						local yes, why = take(first)
						if not yes then return false, why end
						if go(x.case) then yes, why = plug("Plug", first:GetAttribute("Uid"), x.case, port) else yes, why = false, "couldn't get there" end
						if not yes then dropLead(first) end
						local now = inHand() -- the game hands you the other end by itself
						bot.mine = now and now:GetAttribute("Cable") == first:GetAttribute("Cable") and now:GetAttribute("Uid") or nil
						return yes, why
					end)
					if j then return j end
				elseif second then
					local to = freePort(port, x.case:GetPivot().Position)
					local j = to and job("lead" .. second:GetAttribute("Uid"), "Plugging the other end in", function()
						local yes, why = true, nil
						if inHand() ~= second then yes, why = take(second) end
						if not yes then return false, why end
						if go(to.host) then yes, why = plug("Plug", second:GetAttribute("Uid"), to.host, to.port) else yes, why = false, "couldn't get there" end
						if yes then wrote("Plugged in " .. x.title) bot.mine = nil else dropLead(second) end
						return yes, why
					end)
					if j then return j end
				end
			end
		end
		-- everything is in and plugged, but it's switched off
		local pw, net = x.case:FindFirstChild("Port_Power", true), x.case:FindFirstChild("Port_Net", true)
		if x.case:GetAttribute("Running") ~= true and pw and pw:GetAttribute("Plugged") and (not net or net:GetAttribute("Plugged")) and os.clock() > (bot.power[x.uid] or 0) then
			local need = x.case:GetAttribute("Need") or ""
			if need == "" or need:find("Off") or need:find("Switch") then
				local j = job("power" .. x.uid, "Switching on " .. x.title, function()
					bot.power[x.uid] = os.clock() + 20
					if not go(x.case) then return false, "couldn't get there" end
					return act("Power", x.uid)
				end)
				if j then return j end
			end
		end
	end end
	for _, b in ipairs(boxes) do
		local held = Machine.Part(b:GetAttribute("Contains") or "")
		if b:GetAttribute("Open") ~= true and not covered[b:GetAttribute("Uid")] and not b:GetAttribute("Locked") and held and (PARTS[held.Kind] or held.Kind == "Case") then
			local j = job("open" .. b.Name, "Opening the " .. held.Name .. " box", function()
				if not go(b) then return false, "couldn't get there" end
				return act("OpenBox", b:GetAttribute("Uid"))
			end)
			if j then return j end
		end
	end
	-- a box you need is under something else
	local under = {}
	for _, q in ipairs(parts) do if covered[q.uid] then under[#under + 1] = q.obj end end
	for _, b in ipairs(boxes) do under[#under + 1] = b end
	for _, b in ipairs(under) do
		local loosePart = b:GetAttribute("Kind") ~= "Box"
		local held = Machine.Part(loosePart and b:GetAttribute("PartId") or b:GetAttribute("Contains") or "")
		if (loosePart or b:GetAttribute("Open") ~= true) and covered[b:GetAttribute("Uid")] and held and (PARTS[held.Kind] or held.Kind == "Case") then
			local top = b
			for _ = 1, 8 do
				local above
				for _, o in ipairs(each()) do if o:GetAttribute("On") == top:GetAttribute("Uid") then above = o end end
				if not above then break end
				top = above
			end
			local j = top ~= b and job("off" .. top.Name, "Taking " .. tostring(top:GetAttribute("Title")) .. " off the " .. held.Name .. (loosePart and "" or " box"), function()
				local yes, why = take(top)
				if not yes then return false, why end
				return putDown(top)
			end)
			if j then return j end
		end
	end
	table.sort(parts, function(a, b)
		if PARTS[a.row.Kind] ~= PARTS[b.row.Kind] then return PARTS[a.row.Kind] < PARTS[b.row.Kind] end
		if grade(a.row) ~= grade(b.row) then return grade(a.row) > grade(b.row) end
		return a.uid < b.uid
	end)
	-- swaps come before filling: a bigger board has to go in before its parts do.
	-- Once one starts (bot.swap) nothing else gets built until the new part is in, or it would undo its own work.
	local sw = bot.swap
	if sw then
		local x, p
		for _, y in ipairs(machines) do if y.uid == sw.case then x = y end end
		for _, q in ipairs(parts) do if q.uid == sw.part then p = q end end
		if not x or not p or os.clock() - sw.at > 150 then
			bot.swap = nil
		else
			local there, out = nil, nil
			for _, q in ipairs(Machine.Sockets(x.m)) do
				if q.Path == sw.path then there = q.Part and Machine.Part(q.Part.Id) or false end
				if q.Part and (q.Path == sw.path or q.Path:sub(1, #sw.path + 1) == sw.path .. "/") and Machine.CanRemove(x.m, q.Path) then out = q.Path end
			end
			if there then -- take out the deepest part first
				local obj
				for _, d in ipairs(x.case:GetDescendants()) do if out and d:GetAttribute("Socket") == out and d:GetAttribute("Uid") then obj = d end end
				local j = obj and job("out" .. obj.Name, "Taking out " .. tostring(obj:GetAttribute("Title")) .. " to fit " .. p.name, function()
					if not go(x.case) then return false, "couldn't get there" end
					local yes, why = act("Take", obj:GetAttribute("Uid"))
					if not yes and why ~= "Too far away" and x.case:GetAttribute("Running") then act("Power", x.uid) task.wait(0.6) yes, why = act("Take", obj:GetAttribute("Uid")) end
					if not yes then return false, why end
					bot.mine = obj:GetAttribute("Uid")
					return putDown(obj)
				end)
				if j then return j end
			elseif there == false then
				local j = job("swap" .. p.uid, "Putting " .. p.name .. " in " .. x.title, function()
					local yes, why = take(p.obj)
					if not yes then return false, why end
					if go(x.case) then yes, why = act("Seat", p.uid, x.uid, sw.path) else yes, why = false, "couldn't get there" end
					if yes then bot.mine, bot.swap = nil, nil wrote("Swapped in " .. p.name) else putDown(p.obj) end
					return yes, why
				end)
				if j then return j end
			end
			bot.never[sw.part] = true -- it didn't work, so don't start this one again
			bot.swap = nil
		end
	end
	for _, x in ipairs(machines) do
		local weak = x.case:GetAttribute("Need") == "PsuTooSmall" -- this one can't wait
		for _, k in ipairs((weak or not saving) and Machine.Sockets(x.m) or {}) do
			local old = k.Part and Machine.Part(k.Part.Id)
			if old and (old.Kind == "Gpu" or old.Kind == "Psu" or old.Kind == "Ram" or old.Kind == "Motherboard") then
				for _, p in ipairs(parts) do
					local good, fits = pcall(Machine.Fits, p.row, k)
					if p.row.Kind == old.Kind and (not saving or p.row.Kind == "Psu") and not covered[p.uid] and not bot.never[p.uid] and good and fits and grade(p.row) > grade(old) and not (Machine.FindSocket(x.m, p.obj:GetAttribute("PartId")) and powered(x.m, p.row)) and powered(x.m, p.row, old) then
						bot.swap = { case = x.uid, path = k.Path, part = p.uid, at = os.clock() }
						return nextJob()
					end
				end
			end
		end
	end
	for _, p in ipairs(parts) do
		for _, x in ipairs(machines) do
			local path = Machine.FindSocket(x.m, p.obj:GetAttribute("PartId"))
			if path and not covered[p.uid] and powered(x.m, p.row) and (not saving or lacks(x, p.row.Kind) or p.row.Kind == "Ram" and x.lacking > 0) then -- memory goes in first, or the good card won't fit
				local j = job("seat" .. p.uid, "Putting " .. p.name .. " in " .. x.title, function()
					local yes, why = take(p.obj)
					if not yes then return false, why end
					if not go(x.case) then putDown(p.obj) return false, "couldn't get there" end
					yes, why = act("Seat", p.uid, x.uid, path)
					if yes then bot.mine = nil wrote("Put " .. p.name .. " in " .. x.title) else putDown(p.obj) end
					return yes, why
				end)
				if j then return j end
			end
		end
	end
	-- server nodes slide into a rack that's bolted down
	for _, x in ipairs(machines) do
		local row = Machine.Part(x.case:GetAttribute("PartId"))
		if row and row.Form ~= nil and x.case:GetAttribute("State") == "Loose" and not x.case:GetAttribute("Rail") then
			for _, o in ipairs(each()) do
				if o:GetAttribute("Kind") == "Rack" and o:GetAttribute("Bolted") == true then
					local taken = {}
					for _, y in ipairs(machines) do if y.case:GetAttribute("Rack") == o:GetAttribute("Uid") or y.case:GetAttribute("On") == o:GetAttribute("Uid") then taken[y.case:GetAttribute("Rail") or 0] = true end end
					for rail = 1, 12 do
						local j = not taken[rail] and job("rack" .. x.uid .. "/" .. o.Name .. "/" .. rail, "Sliding " .. x.title .. " into a rack", function()
							local yes, why = take(x.case)
							if not yes then return false, why end
							if go(o) then yes, why = act("Rack", x.uid, o:GetAttribute("Uid"), rail) else yes, why = false, "couldn't get there" end
							if yes then bot.mine = nil wrote("Slid " .. x.title .. " into a rack") else putDown(x.case) end
							return yes, why
						end)
						if j then return j end
					end
				end
			end
		end
	end
	if cfg.tidy then
		local bin = myLot:FindFirstChild("RecycleBin", true)
		for _, b in ipairs(bin and boxes or {}) do
			local inside_ = b:GetAttribute("Content")
			if b:GetAttribute("Open") == true and not covered[b:GetAttribute("Uid")] and not b:GetAttribute("Locked") and (not inside_ or not myLot.Objects:FindFirstChild(inside_)) then
				local j = job("bin" .. b.Name, "Throwing away an empty box", function()
					local yes, why = take(b)
					if not yes then return false, why end
					if go(bin) then yes, why = act("Recycle") else yes, why = false, "couldn't get there" end
					if yes then bot.mine = nil else putDown(b) end
					return yes, why
				end)
				if j then return j end
			end
		end
	end
	return nil
end
local function work()
	if not cfg.build then bot.status, bot.tone = "Off", nil return end
	if takeover() then bot.status, bot.tone = "Waiting: you're moving", "warn" return end
	if not myLot or not body() then bot.status, bot.tone = "Waiting for your lot", "warn" return end
	local held = inHand()
	if held then
		local uid = held:GetAttribute("Uid")
		if uid ~= bot.mine then
			if bot.holding ~= uid then bot.holding, bot.since = uid, os.clock() end
			local half = false -- a lead with one end plugged in: only the other end is left to do
			if held:GetAttribute("Kind") == "Plug" and held.Parent then for _, e in ipairs(held.Parent:GetChildren()) do if e ~= held and e:GetAttribute("State") == "Plugged" then half = true end end end
			if os.clock() - bot.since < (half and 3 or 30) then bot.status, bot.tone = "Waiting: your hands are full", "warn" return end
			bot.mine = uid -- you've been standing still with it for a while
		end
		if held:GetAttribute("Kind") ~= "Plug" then putDown(held) return end -- left over from something you interrupted
	end
	local job = nextJob()
	if held and not (job and job.key == "lead" .. held:GetAttribute("Uid")) then -- a lead with nowhere to go
		bot.status, bot.tone = "Putting down a lead", "info"
		local yes = dropLead(held)
		if not yes then task.wait(3) end
		return
	end
	if not job then bot.status, bot.tone = "Nothing to build right now", "good" return end
	bot.status, bot.tone = job.text, "info"
	local good, yes, why = pcall(job.run)
	if good and yes then bot.failed[job.key] = nil return end
	if not live() then return end -- you took over, that isn't a failure
	local f = bot.failed[job.key] or { count = 0 }
	f.count = f.count + 1
	f.till = os.clock() + (f.count >= 3 and 300 or 10)
	bot.failed[job.key] = f
	if not good then warn("[Port0] Build an AI builder: " .. tostring(yes)) end
	if f.count == 1 or f.count == 3 then wrote(job.text .. " didn't work: " .. (good and tostring(why) or "error"), true) end
end
local said, gen = {}, attr("Gen", -1)
local function tell(key, on, title, body) -- says something once, until it stops being true
	if on and not said[key] then UI:Notify({ Title = title, Text = body, Duration = 7 }) end
	said[key] = on or nil
end
local current, picked, sure = {}, nil, { key = nil, till = 0 } -- plans by name, the one clicked, and the "press again" check
local shownBest, fixItem
local keyOf = planKey
local step
local function asking(p) return sure.key == keyOf(p) and os.clock() < sure.till end
pressBuy = function(which)
	if which == "best" and fixItem then
		if fixItem.Price <= cash() then task.spawn(orderFix, fixItem) end
		return
	end
	local p = current[which == "best" and shownBest or picked or shownBest]
	if not p or ordering then return end
	if p.cost > cash() then UI:Notify({ Title = "Not enough cash yet", Text = "You need " .. money(p.cost - cash()) .. " more." }) return end
	if not asking(p) then sure = { key = keyOf(p), till = os.clock() + 5 } step() return end
	sure.key = nil
	task.spawn(order, p)
end
pressTrain = function()
	task.spawn(function()
		local yes, why = train()
		UI:Notify({ Title = yes and "Training started" or "Couldn't start training", Text = not yes and why or nil })
	end)
end
choose = function(key) picked = key step() end
local first = true
local began, lastStep, earned = os.clock(), os.clock(), 0
local function planCard(p, have, profit, now)
	local can = p.cost <= have
	local note = p.trips and "Careful: this could trip your breaker." or now < 0 and "It starts earning once your first AI is trained." or nil
	return {
		Title = name(p), Text = describe(p):gsub("^%l", string.upper) .. "." .. (note and "\n" .. note or ""),
		Tone = p.trips and "warn" or can and "good" or nil,
		Chips = {
			{ "Price", money(p.cost) }, { "Earns a minute", "+" .. money(math.max(p.gain, 0)), p.gain > 0 and "good" or "bad" },
			{ "Paid back in", p.back < math.huge and minutes(p.back) or "never" },
			{ "You can buy it", can and "now" or profit > 0 and "in " .. minutes((p.cost - have) / profit) or "need " .. money(p.cost - have), can and "good" or nil },
		},
		Bar = not can and math.clamp(have / p.cost, 0, 1) or nil,
		Action = can and (ordering and "Ordering..." or asking(p) and "Press again to spend " .. money(p.cost) or "Order it for " .. money(p.cost)) or nil,
	}
end
step = function()
	readLot()
	local have, income, bill = cash(), attr("IncomePerMin", 0), attr("BillPerMin", 0) + attr("AwayBillPerMin", 0)
	local profit = income - bill
	local list, locked = plans()
	local now = attr("Gen", -1)
	local _, g = pay()
	local clock = os.clock()
	earned, lastStep = earned + profit * (clock - lastStep) / 60, clock
	stats:Set("Cash", money(have))
	stats:Set("Profit a minute", (profit > 0 and "+" or "") .. money(profit), profit > 0 and "good" or profit < 0 and "bad" or nil)
	stats:Set("Compute", short(attr("SiteCompute", 0) + attr("AwayCompute", 0)) .. " TF")
	stats:Set("Your AI", now < 0 and "None yet" or g.Name)

	local top = list[1]
	current, shownBest = {}, top and keyOf(top)
	for i = #list, 1, -1 do current[keyOf(list[i])] = list[i] end
	if picked and not current[picked] then picked = nil end
	local broken, lost = nil, 0
	for _, pc in ipairs(pcs) do if not pc.running and pc.info.compute > 0 and pc.info.parts > 4 then broken, lost = broken or pc, lost + pc.info.compute end end
	fixItem = broken and missing(broken) or nil
	if broken then
		local cap, up = attr("DemandCap", 0), attr("SiteCompute", 0) + attr("AwayCompute", 0)
		local back = cap > 0 and math.max(0, math.min(cap, up + lost) - math.min(cap, up)) or lost
		best:Set({ Tag = "Fix this first", Tone = "bad", Title = broken.title .. " stopped", Text = "Why: " .. (broken.need ~= "" and reason(broken.need) or "it's switched off") .. ".",
			Chips = now >= 0 and back > 0 and { { "Worth a minute", "up to " .. money(back * g.PayPerTF), "good" }, { "Compute lost", short(lost) .. " TF", "bad" } } or nil,
			Action = fixItem and (fixItem.Price > have and "Needs " .. money(fixItem.Price) .. " for a " .. fixItem.Name or (fixed[fixItem.Id] or 0) > clock and "On its way" or "Order the missing " .. fixItem.Name .. " for " .. money(fixItem.Price)) or nil })
	elseif top and top.back < math.huge then
		local d = planCard(top, have, profit, now)
		d.Tag = "Best next buy"
		best:Set(d)
	else
		best:Set({ Tag = "Best next buy", Title = "Nothing to buy right now", Text = top and top.full and "People don't want more than you already make. Train the next AI before buying more cards." or "Train the next AI to unlock more." })
	end
	local chosen = current[picked or shownBest]
	if chosen then
		local d = planCard(chosen, have, profit, now)
		d.Tag = picked and picked ~= shownBest and "You picked" or "Best next buy"
		detail:Set(d)
	else detail:Set({ Title = "Nothing to buy yet", Text = "Build a computer first." }) end

	local nextAI
	for _, n in ipairs(Gens) do if n.Gen == now + 1 then nextAI = n end end
	if training() then
		local n
		for _, x in ipairs(Gens) do if x.Gen == run.RunGen then n = x end end
		local glitch = type(run.Glitch) == "string" and run.Glitch ~= ""
		local share = tonumber(run.Share) or 0
		lesson:Set({ Tag = glitch and "Glitch! Go fix it" or run.Paused and "Training is paused" or "Training", Tone = glitch and "bad" or run.Paused and "warn" or "info", Title = n and n.Name or "Your next AI",
			Text = glitch and "Fix it at your lab before the time runs out." or nil, Bar = share,
			Chips = { { "Done", ("%d%%"):format(share * 100) }, { "Time left", run.Left and minutes(run.Left / 60) or "waiting" }, { "Then earns per TF", n and money(n.PayPerTF) or "?", "good" } } })
		if cfg.trouble and not first then
			if glitch and not said.glitch then UI:Notify({ Title = "Your training has a glitch", Text = "Fix it before the time runs out.", Duration = 7 }) end
			said.glitch = glitch or nil
		end
	elseif nextAI then
		lesson:Set({ Tag = "Next AI", Tone = "info", Title = nextAI.Name, Text = type(nextAI.WaitsText) == "string" and nextAI.WaitsText .. "." or nextAI.Blurb,
			Chips = { { "Earns per TF", money(nextAI.PayPerTF), "good" }, { "Now you get", now < 0 and "$0" or money(g.PayPerTF) }, { "People want", short(nextAI.DemandCap) .. " TF" } }, Action = "Start training" })
	else lesson:Set({ Tag = "Your AI", Tone = "good", Title = g.Name, Text = "This is the best one there is." }) end

	local mins = (clock - began) / 60
	session:Set({
		{ Title = "Earned", Text = "Income minus the power bill", Value = money(earned), Tone = earned > 0 and "good" or nil },
		{ Title = "At this speed", Value = money(profit * 60), Note = "an hour" , Text = "If nothing changes" },
		{ Title = "Time", Value = mins >= 60 and ("%.1fh"):format(mins / 60) or math.floor(mins) .. " min" },
	})

	if away:IsShown() then
		local up = 0
		for _, pc in ipairs(pcs) do if pc.running then up = up + 1 end end
		local share = training() and tonumber(run.Share) or nil
		away:Set({ Big = { (profit > 0 and "+" or "") .. money(profit), "profit a minute" }, Status = cfg.build and bot.status or training() and "Training the next AI" or "Autopilot is off", Tone = cfg.build and bot.tone or nil, Bar = share, BarName = "Next AI, in training",
			Stats = { { "Cash", money(have) }, { "Earned", money(earned), earned > 0 and "good" or nil }, { "Your AI", now < 0 and "None yet" or g.Name }, { "Compute", short(owned()) .. " TF" }, { "Computers running", up .. " of " .. #pcs, up < #pcs and "warn" or "good" }, { "Time", mins >= 60 and ("%.1f h"):format(mins / 60) or math.floor(mins) .. " min" } } })
	end

	local lines = {}
	for i, p in ipairs(list) do
		if i > 12 then break end
		local can = p.cost <= have
		lines[i] = { Key = keyOf(p), Badge = i, Title = name(p), Text = money(p.cost) .. (p.back < math.huge and ", back in " .. minutes(p.back) or p.full and ", demand is full" or ", costs more than it earns"),
			Value = "+" .. money(math.max(p.gain, 0)), Note = "a minute", Tag = p.trips and "TRIPS" or can and "BUY NOW" or nil, TagTone = p.trips and "warn" or "good", On = keyOf(p) == (picked or shownBest) }
	end
	ranked:Set(lines)
	local aims = {}
	if nextAI then aims[1] = { Title = "Train " .. nextAI.Name, Text = "Every TF earns " .. money(nextAI.PayPerTF) .. " instead of " .. (now < 0 and "$0" or money(g.PayPerTF)) } end
	if locked then aims[#aims + 1] = { Title = "Unlock " .. locked.item.Name, Text = tostring(locked.why), Value = money(locked.item.Price) } end
	local cap = attr("DemandCap", 0)
	if cap > 0 then aims[#aims + 1] = { Title = "Fill the demand", Text = ("People want %s TF, you make %s"):format(short(cap), short(owned())), Value = ("%d%%"):format(math.min(1, owned() / cap) * 100), Bar = owned() / cap, Tone = owned() >= cap and "good" or nil } end
	goals:Set(aims)

	local rows = {}
	for _, b in ipairs(breakers) do
		local part = b.most > 0 and b.watts / b.most or 0
		rows[#rows + 1] = { Title = b.name, Text = ("%d of %d W"):format(b.watts, b.most), Value = ("%d%%"):format(part * 100), Bar = part, Tone = not b.on and "bad" or part >= 1 and "bad" or part >= 0.9 and "warn" or part > 0 and "good" or nil,
			Tag = not b.on and "OFF" or part >= 1 and "TRIPPING" or part >= 0.9 and "FULL" or nil }
		if cfg.trouble and not first then
			tell("off" .. b.name, not b.on, b.name .. " tripped", "Unplug something, then switch it back on.")
			tell("full" .. b.name, b.on and part >= 0.9, b.name .. " is almost full", ("%d of %d W. Use another breaker for the next computer."):format(b.watts, b.most))
		end
	end
	power:Set(rows)
	if room then
		local left = room.cool - room.heat
		heat:Set({
			{ Title = "Temperature", Text = room.state == "Ok" and "All good" or "Too warm", Value = ("%d C"):format(room.temp), Tone = room.state == "Ok" and "good" or "bad" },
			{ Title = "Heat and cooling", Text = ("Makes %s W, can cool %s W"):format(short(room.heat), short(room.cool)), Value = left >= 0 and short(left) .. " W left" or "+" .. short(-left) .. " W", Tone = left < 0 and "bad" or nil, Bar = room.cool > 0 and room.heat / room.cool or 0, Tag = left < 0 and "ADD COOLING" or nil },
		})
		if cfg.trouble and not first then tell("hot", room.heat > room.cool or room.state ~= "Ok", "Your room is getting hot", "Heat slows your computers down. Add fans or cooling.") end
	else heat:Set({}) end
	rows = {}
	for _, pc in ipairs(pcs) do
		local i = pc.info
		rows[#rows + 1] = { Title = pc.title, Text = (pc.need ~= "" and "Needs: " .. reason(pc.need) .. ". " or "") .. (i.psu > 0 and ("Power %d of %d W"):format(i.draw, i.psu) or "") .. (i.free > 0 and ", " .. i.free .. " open card slot" .. (i.free > 1 and "s" or "") or ""),
			Value = short(i.compute) .. " TF", Tag = pc.running and "RUNNING" or "STOPPED", TagTone = pc.running and "good" or "bad", Bar = i.psu > 0 and i.draw / i.psu or nil }
		if cfg.trouble and not first then tell("stop" .. pc.obj.Name, not pc.running and i.parts > 4, pc.title .. " stopped", pc.need ~= "" and "Why: " .. reason(pc.need) .. "." or "Check its power and parts.") end
	end
	machines:Set(rows)

	if not first then
		tell("afford", cfg.afford and not broken and not waiting and top ~= nil and top.back < math.huge and not top.trips and top.cost <= have, top and "You can afford " .. name(top), top and "Paid back in " .. minutes(math.min(top.back, 1e6)) .. ". " .. describe(top):gsub("^%l", string.upper) .. ".")
		if now > gen and cfg.done then UI:Notify({ Title = g.Name .. " is trained", Text = "Every TF now earns " .. money(g.PayPerTF) .. " a minute.", Duration = 7 }) end
	end
	gen, first = now, false
	botRow:Set(cfg.build and { { Title = "Builder", Text = bot.status, Tag = bot.tone == "info" and "WORKING" or bot.tone == "warn" and "WAITING" or "READY", TagTone = bot.tone or "good" } } or {})
	if cfg.train or cfg.buy or cfg.crate or cfg.season or cfg.breaker then 
		local good
		for _, p in ipairs(list) do if not good and (tried[planKey(p)] or 0) < 2 then good = p end end
		farm(good, broken, have)
	end
end
conns[#conns + 1] = RunService.RenderStepped:Connect(draw)
Window:Load()
task.spawn(function()
	local told
	while open do
		local good, why = pcall(step)
		if not good and told ~= why then told = why warn("[Port0] Build an AI: " .. tostring(why)) end
		task.wait(1)
	end
end)
task.spawn(function()
	while open do
		local good, why = pcall(work)
		if not good then warn("[Port0] Build an AI builder: " .. tostring(why)) end
		task.wait(cfg.build and 0.4 or 1)
	end
end)
UI:Notify({ Title = "Your advisor is ready", Text = "RightShift hides the menu." })
local env = getgenv and getgenv() or _G
if env.Port0Resume then env.Port0Resume = nil autopilot:Set(true) end -- it was running before the disconnect
env.Port0Lab = { autopilot = autopilot, missing = missing, plans = plans, pcs = function() return pcs end, loose = function() return loose end, breakers = function() return breakers end, cash = cash, short = short, cfg = cfg, io = io, waiting = function() return waiting end, press = function(w) pressBuy(w) end, choose = function(k) choose(k) end, breakerTest = function(b) breakers = b end, run = run, farm = farm, bot = bot, nextJob = function() return nextJob() end, inHand = inHand, live = live, pilot = pilot }
