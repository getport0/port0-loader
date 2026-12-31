-- Port0 co-driver for One Armed Drivers: what's ahead on the road, fuel range, gas stations and crash warnings.
-- Show only: it reads the road and cars your game already has. It never steers, brakes, refuels or sends anything.
local UI = (function()
	for _, url in ipairs({ "https://port0-loader.onrender.com/ui.lua", "https://loader.port0.org/ui.lua" }) do
		local ok, ui = pcall(function() return loadstring(game:HttpGet(url))() end)
		if ok and ui then return ui end
	end
	error("Port0 couldn't load its menu. Try again in a minute.", 0)
end)()

local Players, RunService, RS, Tags = game:GetService("Players"), game:GetService("RunService"), game:GetService("ReplicatedStorage"), game:GetService("CollectionService")
local me = Players.LocalPlayer
if not RS:FindFirstChild("Map") then
	UI:Notify({ Title = "Start a drive first", Text = "Press PLAY, get in the car, then run Port0 again.", Duration = 8 })
	task.delay(9, function() UI:Destroy() end)
	return
end
local ok, Road = pcall(function() return require(RS.Map:WaitForChild("MapGen", 10)) end)
local lanes, meter = 7.5, 0.28
if ok then
	pcall(function() lanes = Road.LaneOffset(1) end)
	pcall(function() meter = require(RS.OneArmedDriving.Config).MetersPerStud or meter end)
else
	UI:Notify({ Title = "Couldn't read the road", Text = "The game may still be loading, or it was updated. Try again in a minute.", Duration = 8 })
	task.delay(9, function() UI:Destroy() end)
	return
end

local cfg = { hud = true, guide = true, labels = true, warn = true, sound = true, turns = true, reach = 260 }
local conns, open = {}, true
local WHITE, GOOD, BAD, WARN, DIM = Color3.fromRGB(244, 244, 245), Color3.fromRGB(74, 222, 128), Color3.fromRGB(248, 113, 113), Color3.fromRGB(250, 204, 21), Color3.fromRGB(148, 148, 157)
local DANGERS = {
	RoadBoulder = "Boulder", FallingPine = "Falling tree", OilPatch = "Oil", OilTank = "Oil tank", CrashedCar = "Crashed car",
	BuffaloStampede = "Buffalos", ElephantHerd = "Elephants", BigWave = "Big wave",
}

---------------------------------------------------------------- where the car is on the road
local at = {} -- car, path, u (studs along the road), dir (1 = the right way), pos, vel, fuel
local function locate()
	local cars = workspace:FindFirstChild("Cars")
	local car = cars and cars:FindFirstChild("SharedCar")
	local root = car and car.PrimaryPart
	if not root then at = {} return end
	local path, u, off = Road.Nearest(root.Position)
	local a = { car = car, pos = root.Position, vel = root.AssemblyLinearVelocity, path = path, u = u, off = off, fuel = car:GetAttribute("Fuel"), full = car:GetAttribute("FuelCapacity") or 100, trip = car:GetAttribute("Journey") or 0, dead = car:GetAttribute("Dead") == true }
	if path then
		local mid, ahead, right = Road.PathFrame(path, u)
		local facing = root.CFrame.LookVector:Dot(ahead)
		a.dir = facing < -0.5 and -1 or facing > -0.2 and 1 or at.dir or 1 -- sideways still counts as the way you were going
		a.side = (a.pos - mid):Dot(right) * a.dir
	end
	at = a
end
local function along(pos) -- how far ahead something is (studs) and how far right of the middle line
	local path, u = Road.Nearest(pos)
	if not path or path ~= at.path then return nil end
	local mid, _, right = Road.PathFrame(path, u)
	return (u - at.u) * at.dir, (pos - mid):Dot(right) * at.dir
end
local function meters(studs) return math.floor(studs * meter / 5 + 0.5) * 5 end

---------------------------------------------------------------- fuel: learns how much this car really burns
local burn, mark = 0.024, nil -- fuel per meter
local function watchFuel()
	if not at.fuel then return end
	if not mark or at.fuel > mark.fuel + 0.2 or at.trip < mark.trip then mark = { fuel = at.fuel, trip = at.trip } return end
	if at.trip - mark.trip >= 120 then
		burn = burn * 0.4 + math.clamp((mark.fuel - at.fuel) / (at.trip - mark.trip), 0.004, 0.2) * 0.6
		mark = { fuel = at.fuel, trip = at.trip }
	end
end

---------------------------------------------------------------- what's coming up on the road
local nextUp = {}
local function lookAhead()
	local n = {}
	if not at.path or at.dir ~= 1 then nextUp = n return end
	n.seen = Road.PathEnd(at.path) - at.u
	for _, g in ipairs(Road.GasStations()) do
		local d
		if g.p == at.path then
			d = (g.s1 or g.s0) - at.u
		else -- on a side road that leaves this one further on
			local good, parent, from = pcall(Road.PathParent, g.p)
			if good and parent == at.path and from > at.u then d = from - at.u + (g.s1 or g.s0) - Road.PathStart(g.p) end
		end
		if d and d > -40 and (not n.gas or d < n.gas) then n.gas, n.gasSide, n.turnoff = math.max(d, 0), g.side, g.p ~= at.path end
	end
	for _, path in ipairs(Road.Paths()) do
		local parent, from = Road.PathParent(path)
		if parent == at.path and from > at.u and (not n.fork or from - at.u < n.fork) then
			local mid, _, right = Road.PathFrame(at.path, from + 100)
			local good, there = pcall(Road.PathPoint, path, Road.PathStart(path) + 100)
			n.fork, n.forkSide = from - at.u, good and ((there - mid):Dot(right) > 0 and "right" or "left") or nil
		end
	end
	-- the first real bend: the road turns a lot within 110 studs
	local last = math.min(at.u + 480, Road.PathEnd(at.path) - 130)
	for u = at.u + 20, last, 20 do
		local _, a, right = Road.PathFrame(at.path, u)
		local _, b = Road.PathFrame(at.path, u + 110)
		local turn = math.deg(math.acos(math.clamp(a:Dot(b), -1, 1)))
		if turn >= 32 then n.bend, n.bendSide, n.sharp = u - at.u, b:Dot(right) > 0 and "right" or "left", turn >= 55 break end
	end
	local good, stretches = pcall(Road.BiomeStretches)
	if good then
		for _, s in ipairs(stretches) do
			if s.from > at.u and (not n.land or s.from - at.u < n.land) then n.land, n.landName = s.from - at.u, s.biome end
		end
	end
	nextUp = n
end

---------------------------------------------------------------- cars and dangers around you
local things, crash = {}, nil
local function look()
	local list, hit = {}, nil
	if not at.path then things, crash = list, nil return end
	local function add(obj, name, moving)
		local pos = obj:IsA("Model") and obj:GetPivot().Position or obj:IsA("BasePart") and obj.Position or nil
		if not pos then return end
		local d, side = along(pos)
		if not d or d < -15 or d > 1000 then return end
		local t = { obj = obj, name = name, pos = pos, d = d, side = side, mine = side > 1, moving = moving }
		if moving then
			local root = obj.PrimaryPart
			local vel = root and root.AssemblyLinearVelocity or Vector3.zero
			local gap, rel = pos - at.pos, vel - at.vel
			local flatGap, flatRel = Vector3.new(gap.X, 0, gap.Z), Vector3.new(rel.X, 0, rel.Z)
			local closing = -flatGap:Dot(flatRel)
			if closing > 0 and flatRel.Magnitude > 12 then
				local when = closing / flatRel:Dot(flatRel)
				local miss = (flatGap + flatRel * when).Magnitude
				if when < 2.6 and miss < 6.5 and (not hit or when < hit.when) then hit = { when = when, name = name } end
			end
			local _, ahead = Road.PathFrame(at.path, at.u)
			t.toward = vel:Dot(ahead) * at.dir < -8
			t.wrong = t.toward and side > 2 -- coming at you in your own lane
		elseif d > 0 then
			local speed = at.vel.Magnitude
			if speed > 12 and math.abs(side - at.side) < 8 and d / speed < 2.6 and (not hit or d / speed < hit.when) then hit = { when = d / speed, name = name } end
		end
		list[#list + 1] = t
	end
	for _, obj in ipairs(Tags:GetTagged("OneArmedTraffic")) do add(obj, tostring(obj:GetAttribute("CarType") or "Car"), true) end
	for tag, name in pairs(DANGERS) do for _, obj in ipairs(Tags:GetTagged(tag)) do add(obj, name, false) end end
	table.sort(list, function(a, b) return a.d < b.d end)
	things, crash = list, hit
end

---------------------------------------------------------------- drawing
local screen = Instance.new("ScreenGui")
screen.Name, screen.ResetOnSpawn, screen.IgnoreGuiInset, screen.DisplayOrder, screen.ZIndexBehavior = "Port0Drive", false, true, 5, Enum.ZIndexBehavior.Sibling
if not pcall(function() screen.Parent = gethui and gethui() or game:GetService("CoreGui") end) then screen.Parent = me:WaitForChild("PlayerGui") end
local function new(class, props, parent)
	local obj = Instance.new(class)
	if obj:IsA("GuiObject") then obj.BorderSizePixel = 0 end
	for k, v in pairs(props) do obj[k] = v end
	obj.Parent = parent
	return obj
end
local function words(parent, props)
	local base = { BackgroundTransparency = 1, Font = Enum.Font.BuilderSansBold, Text = "", TextColor3 = WHITE, TextSize = 16, TextXAlignment = Enum.TextXAlignment.Left }
	for k, v in pairs(props) do base[k] = v end
	return new("TextLabel", base, parent)
end
local LINES = 6
local card = new("Frame", { BackgroundColor3 = Color3.fromRGB(10, 10, 11), BackgroundTransparency = 0.12, Position = UDim2.fromOffset(16, 120), Size = UDim2.fromOffset(268, 92 + LINES * 24) }, screen)
new("UICorner", { CornerRadius = UDim.new(0, 14) }, card)
new("UIStroke", { Color = Color3.fromRGB(39, 39, 43) }, card)
UI:Mark(card, 20, { Position = UDim2.fromOffset(14, 14) })
local speedText = words(card, { Position = UDim2.fromOffset(42, 10), Size = UDim2.fromOffset(120, 28), Font = Enum.Font.MontserratBold, TextSize = 20 })
local tripText = words(card, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -14, 0, 14), Size = UDim2.fromOffset(110, 20), TextColor3 = DIM, TextXAlignment = Enum.TextXAlignment.Right })
local fuelBack = new("Frame", { BackgroundColor3 = Color3.fromRGB(39, 39, 43), Position = UDim2.fromOffset(14, 48), Size = UDim2.new(1, -28, 0, 8) }, card)
new("UICorner", { CornerRadius = UDim.new(1, 0) }, fuelBack)
local fuelBar = new("Frame", { BackgroundColor3 = GOOD, Size = UDim2.fromScale(1, 1) }, fuelBack)
new("UICorner", { CornerRadius = UDim.new(1, 0) }, fuelBar)
local fuelText = words(card, { Position = UDim2.fromOffset(14, 60), Size = UDim2.new(1, -28, 0, 20), Font = Enum.Font.BuilderSansMedium, TextColor3 = DIM, TextSize = 15 })
local rows = {}
for i = 1, LINES do rows[i] = words(card, { Position = UDim2.fromOffset(14, 84 + (i - 1) * 24), Size = UDim2.new(1, -28, 0, 22) }) end
local big = words(screen, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0.16), Size = UDim2.fromOffset(700, 48), Font = Enum.Font.MontserratBold, TextColor3 = BAD, TextSize = 36, TextStrokeTransparency = 0.3, TextXAlignment = Enum.TextXAlignment.Center, Visible = false })
local beep = new("Sound", { SoundId = "rbxasset://sounds/electronicpingshort.wav", Volume = 0.6 }, screen)
local dots, tags = {}, {}
for i = 1, 16 do
	dots[i] = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = GOOD, Visible = false }, screen)
	new("UICorner", { CornerRadius = UDim.new(1, 0) }, dots[i])
end
local function draw()
	local cam = workspace.CurrentCamera
	if not cam then return end
	for i, dot in ipairs(dots) do
		dot.Visible = false
		if cfg.guide and at.path and at.dir == 1 and not at.dead then
			local u = at.u + 10 + i * 14
			if u < Road.PathEnd(at.path) then
				local mid, _, right = Road.PathFrame(at.path, u)
				local p, seen = cam:WorldToViewportPoint(mid + right * lanes + Vector3.new(0, 0.6, 0))
				if seen then
					local size = math.clamp(260 / p.Z, 3, 12)
					dot.Position, dot.Size, dot.Visible = UDim2.fromOffset(p.X, p.Y), UDim2.fromOffset(size, size), true
					dot.BackgroundTransparency = i / 22
				end
			end
		end
	end
	local n = 0
	if cfg.labels then
		for _, t in ipairs(things) do
			if t.obj.Parent and t.d > 0 and t.d <= cfg.reach and (t.toward or not t.moving or t.d < 90) then
				local spot = t.obj:IsA("Model") and t.obj:GetPivot().Position or t.obj.Position
				local p, seen = cam:WorldToViewportPoint(spot + Vector3.new(0, 5, 0))
				if seen then
					n = n + 1
					tags[n] = tags[n] or words(screen, { AnchorPoint = Vector2.new(0.5, 1), Size = UDim2.fromOffset(220, 20), TextStrokeTransparency = 0.35, TextXAlignment = Enum.TextXAlignment.Center })
					local l = tags[n]
					l.Position, l.Visible = UDim2.fromOffset(p.X, p.Y), true
					l.TextColor3 = (t.wrong or not t.moving) and BAD or t.toward and WARN or WHITE
					l.Text = (t.wrong and "WRONG LANE  " or "") .. t.name .. "  " .. math.floor(t.d * meter) .. "m"
				end
			end
		end
	end
	for i = n + 1, #tags do tags[i].Visible = false end
end

---------------------------------------------------------------- words on the card, and the big warning
local lastBeep, lowSaid = 0, false
local function say()
	card.Visible = cfg.hud and at.car ~= nil
	local warning
	if at.car then
		speedText.Text = math.floor(at.vel.Magnitude * meter * 3.6 + 0.5) .. " km/h"
		tripText.Text = math.floor(at.trip) .. " m"
		local list = {}
		local function line(text, color) if #list < LINES then list[#list + 1] = { text, color or WHITE } end end
		if at.fuel then
			local part = math.clamp(at.fuel / at.full, 0, 1)
			local range = at.fuel / burn
			fuelBar.Size = UDim2.fromScale(part, 1)
			fuelBar.BackgroundColor3 = part > 0.4 and GOOD or part > 0.2 and WARN or BAD
			fuelText.Text = ("Fuel %d%%, about %d m left"):format(math.floor(part * 100 + 0.5), math.floor(range / 50) * 50)
			if nextUp.gas then
				local far = nextUp.gas * meter
				local enough = range > far * 1.1
				line(nextUp.gas < 5 and "Gas station right here" or ("Gas in %d m%s"):format(meters(nextUp.gas), nextUp.turnoff and ", on the side road" or nextUp.gasSide == 1 and ", on the right" or nextUp.gasSide == -1 and ", on the left" or ""), enough and GOOD or BAD)
				if not enough then line("Save fuel, it's going to be close", BAD) end
			elseif nextUp.seen then
				line(("No gas for the next %d m"):format(meters(math.max(nextUp.seen, 0))), range < nextUp.seen * meter and BAD or DIM)
			end
			if part <= 0.2 and not lowSaid then lowSaid = true if cfg.warn then UI:Notify({ Title = "Fuel is low", Text = nextUp.gas and "Next gas in " .. meters(nextUp.gas) .. " m." or "No gas station in sight yet." }) end elseif part > 0.3 then lowSaid = false end
		end
		if at.path and at.dir == -1 then line("You're facing the wrong way", BAD)
		elseif at.off and at.off > 30 then line("You're off the road", WARN) end
		for _, t in ipairs(things) do
			if t.d > 0 and t.d <= 700 and (t.wrong or not t.moving and math.abs(t.side) < 32) then
				line(("%s in %d m%s"):format(t.wrong and "Car in YOUR lane" or t.name, meters(t.d), t.moving and "" or t.side > 3 and ", your lane" or t.side < -3 and ", other lane" or ", middle"), BAD)
				break
			end
		end
		if nextUp.bend then line(("%s %s in %d m"):format(nextUp.sharp and "SHARP turn" or "Turn", nextUp.bendSide, meters(nextUp.bend)), nextUp.sharp and WARN or WHITE) end
		if nextUp.fork then line(("Side road%s in %d m"):format(nextUp.forkSide and " " .. nextUp.forkSide or "", meters(nextUp.fork))) end
		if nextUp.land then line(("%s in %d m"):format(nextUp.landName, meters(nextUp.land)), DIM) end
		for i, r in ipairs(rows) do r.Text = list[i] and list[i][1] or "" if list[i] then r.TextColor3 = list[i][2] end end
		local kmh = at.vel.Magnitude * meter * 3.6
		if cfg.turns and nextUp.sharp and nextUp.bend and not at.dead and kmh > 60 and nextUp.bend / math.max(at.vel.Magnitude, 1) < 3 then warning = "SLOW DOWN: SHARP TURN " .. nextUp.bendSide:upper() end
		if crash and not at.dead then warning = "WATCH OUT: " .. crash.name:upper() end
	end
	big.Visible = cfg.warn and warning ~= nil
	if big.Visible then
		big.Text = warning
		if cfg.sound and os.clock() - lastBeep > 0.6 then lastBeep = os.clock() beep:Play() end
	end
end

---------------------------------------------------------------- menu
local Window = UI:Window({
	Title = "One Armed Drivers", Subtitle = "One Armed Drivers", Height = 440, Key = Enum.KeyCode.RightShift,
	OnClose = function()
		open = false
		for _, c in ipairs(conns) do c:Disconnect() end
		screen:Destroy()
	end,
})
local Main = Window:Tab("Co-driver", "eye", "Tells you what's ahead. You do the driving")
Main:Section("On screen", "Hide this menu with RightShift. The card and warnings stay.")
Main:Toggle({ Name = "Info card", Info = "Speed, fuel range, gas stations, turns", Default = true, Flag = "Hud", Callback = function(v) cfg.hud = v end })
Main:Toggle({ Name = "Lane guide", Info = "Green dots down your lane, also in fog and dark", Default = true, Flag = "Guide", Callback = function(v) cfg.guide = v end })
Main:Toggle({ Name = "Labels on cars and dangers", Info = "Red is danger, yellow comes toward you", Default = true, Flag = "Labels", Callback = function(v) cfg.labels = v end })
Main:Slider({ Name = "Label distance", Info = "In meters", Min = 20, Max = 200, Step = 10, Default = 70, Flag = "Reach", Callback = function(n) cfg.reach = n / meter end })
Main:Section("Warnings")
Main:Toggle({ Name = "Crash warning", Info = "Big red text when you're about to hit something", Default = true, Flag = "Warn", Callback = function(v) cfg.warn = v end })
Main:Toggle({ Name = "Too fast for a turn", Info = "Tells you to brake before a sharp one", Default = true, Flag = "Turns", Callback = function(v) cfg.turns = v end })
Main:Toggle({ Name = "Warning sound", Default = true, Flag = "Sound", Callback = function(v) cfg.sound = v end })

local Trip = Window:Tab("Trip", "home", "How this drive is going")
local stats = Trip:Stats({ "Distance", "Top speed", "Average speed", "Fuel left" })
local tank = Trip:Card({ Title = "Waiting for the car" })
Trip:Section("Coming up")
local coming = Trip:List({ Empty = "Nothing special ahead." })
Trip:Section("This session")
local log = Trip:List()
UI:Extras(Window)
UI:AI(Window, { Rules = "The game is One Armed Drivers: you share one car on an endless road and must refuel. Port0 only shows things here, it never steers.", Ideas = { "Will I make it to the next gas?", "Labels from further away" }, Facts = function()
	if not at.car then return "not in a car" end
	return ("%d km/h, %d m driven, fuel %d of %d, about %d m of range, next gas %s m, sharp turn ahead: %s"):format(at.vel.Magnitude * meter * 3.6, at.trip, at.fuel or 0, at.full or 0, (at.fuel or 0) / burn, nextUp.gas and meters(nextUp.gas) or "unknown", tostring(nextUp.sharp == true))
end })
local trip = { top = 0, moved = 0, time = 0, best = 0, close = 0, crashes = 0, last = os.clock() }
local function report()
	local now = os.clock()
	local dt = math.min(now - trip.last, 1)
	trip.last = now
	if not at.car then tank:Set({ Title = "No car yet", Text = "Get in and start driving." }) coming:Set({}) return end
	local kmh = at.vel.Magnitude * meter * 3.6
	if kmh > 5 and kmh < 500 then trip.top, trip.moved, trip.time = math.max(trip.top, kmh), trip.moved + kmh / 3.6 * dt, trip.time + dt end
	trip.best = math.max(trip.best, at.trip)
	if at.dead and not trip.dead then trip.crashes = trip.crashes + 1 end
	trip.dead = at.dead
	if crash and not trip.warned then trip.close = trip.close + 1 end
	trip.warned = crash ~= nil
	stats:Set("Distance", at.trip >= 1000 and ("%.1f km"):format(at.trip / 1000) or math.floor(at.trip) .. " m")
	stats:Set("Top speed", math.floor(trip.top + 0.5) .. " km/h")
	stats:Set("Average speed", trip.time > 3 and math.floor(trip.moved / trip.time * 3.6 + 0.5) .. " km/h" or "-")
	if at.fuel then
		local part, range = math.clamp(at.fuel / at.full, 0, 1), at.fuel / burn
		local tone = part > 0.4 and "good" or part > 0.2 and "warn" or "bad"
		local far = nextUp.gas and nextUp.gas * meter
		stats:Set("Fuel left", math.floor(part * 100 + 0.5) .. "%", tone)
		tank:Set({ Tag = "Fuel", Tone = far and range < far and "bad" or tone, Bar = part, Title = far and (range > far * 1.1 and "You'll make it to the next gas" or "It's going to be close") or "No gas station in sight",
			Chips = { { "You can drive", math.floor(range / 50) * 50 .. " m" }, { "Next gas", far and meters(nextUp.gas) .. " m" or "?" }, { "Uses per km", ("%.0f"):format(burn * 1000) } } })
	end
	local list = {}
	local function add(d, title, note, tone) if d then list[#list + 1] = { d = d, Title = title, Text = note, Value = meters(d) .. " m", Tone = tone } end end
	add(nextUp.gas, "Gas station", nextUp.turnoff and "On the side road" or nextUp.gasSide == 1 and "On the right" or nextUp.gasSide == -1 and "On the left" or nil, "good")
	add(nextUp.bend, (nextUp.sharp and "Sharp turn " or "Turn ") .. (nextUp.bendSide or ""), nil, nextUp.sharp and "warn" or nil)
	add(nextUp.fork, "Side road" .. (nextUp.forkSide and " on the " .. nextUp.forkSide or ""))
	add(nextUp.land, nextUp.landName or "New area")
	for _, t in ipairs(things) do if t.d > 0 and (t.wrong or not t.moving and math.abs(t.side) < 32) then add(t.d, t.wrong and "Car in your lane" or t.name, nil, "bad") if #list >= 8 then break end end end
	table.sort(list, function(a, b) return a.d < b.d end)
	coming:Set(list)
	log:Set({
		{ Title = "Furthest", Value = trip.best >= 1000 and ("%.1f km"):format(trip.best / 1000) or math.floor(trip.best) .. " m" },
		{ Title = "Close calls", Text = "Times the crash warning came up", Value = trip.close },
		{ Title = "Crashes", Value = trip.crashes, Tone = trip.crashes > 0 and "bad" or "good" },
	})
end

local told
local function try(name, fn)
	local good, why = pcall(fn)
	if not good and told ~= name then told = name warn("[Port0] co-driver, " .. name .. ": " .. tostring(why)) end
	return good
end
local nextLook, nextRoad, nextReport = 0, 0, 0
conns[#conns + 1] = RunService.RenderStepped:Connect(function()
	try("locate", locate)
	if os.clock() > nextRoad then nextRoad = os.clock() + 0.5 try("fuel", watchFuel) try("road", lookAhead) end
	if os.clock() > nextLook then nextLook = os.clock() + 0.1 try("look", look) try("say", say) end
	if os.clock() > nextReport then nextReport = os.clock() + 0.5 try("trip", report) end
	try("draw", draw)
end)
Window:Load()
UI:Notify({ Title = "Your co-driver is ready", Text = "RightShift hides the menu." })
local env = getgenv and getgenv() or _G
env.Port0Drive = { at = function() return at end, next = function() return nextUp end, things = function() return things end, crash = function() return crash end, burn = function() return burn end, cfg = cfg, trip = trip,
	peek = function(u) -- for tests: what the card would know from another spot on this road
		local real = at
		at = setmetatable({ u = u, dir = 1 }, { __index = real })
		local good, why = pcall(lookAhead)
		local seen = nextUp
		at = real
		return good and seen or why
	end,
}
