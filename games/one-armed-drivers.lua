-- Port0 for One Armed Drivers: a co-driver that shows what's ahead, and an autopilot that drives.
-- The co-driver only reads. The autopilot is off until you switch it on: it turns the wheel and presses the pedals you have,
-- catches the cash, fills up and presses the free Retry. No speed changes, no teleport, and it never presses anything that costs Robux.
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
			t.speed = vel:Dot(ahead) * at.dir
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

---------------------------------------------------------------- autopilot
local auto = { corner = 26, hand = false, fix = false, hive = false, parked = false, fixes = 0, thrown = 0, runs = 0, kilometers = 0, on = false, cash = false, gas = false, retry = false, pass = false, top = 60, status = "Off", tone = nil, gasNow = false, brakeNow = false, lat = nil, steer = nil, reverse = 0, stuck = 0, stop = nil, mine = 0, caught = 0, fills = 0 }
local UIS = game:GetService("UserInputService")
local Kit = RS.OneArmedDriving
local S -- the game's own driving object, picked up when it asks for the controls
local Driving, Pedals, Physics, Config
pcall(function() Driving, Pedals, Physics, Config = require(Kit.DriveSession), require(Kit.TouchPedals), require(Kit.CarPhysics), require(Kit.Config) end)
local function yours() -- you grabbed the wheel or a pedal: the autopilot lets go for a moment
	if UIS:GetFocusedTextBox() then return os.clock() < auto.mine end
	local hand = S and S.hand and S.hand.state
	if UIS:IsKeyDown(Enum.KeyCode.W) or UIS:IsKeyDown(Enum.KeyCode.S) or UIS:IsKeyDown(Enum.KeyCode.Up) or UIS:IsKeyDown(Enum.KeyCode.Down) or hand == "Steer" or hand == "Gear" or hand == "Handbrake" then auto.mine = os.clock() + 1 end
	return os.clock() < auto.mine
end
local function driving() return open and auto.on and S ~= nil and S.physics ~= nil and S.hasFeet == true and at.car ~= nil and not at.dead and not yours() end
local realControls, realDown = Driving and Driving.SimControls, Pedals and Pedals.Down
local function controls(self)
	S = self
	local c = realControls(self)
	if driving() and not self.physics.docked then
		if auto.steer then c.steer = auto.steer end
		if auto.reverse > os.clock() then c.gear = "R"
		elseif self.hand.gate.nodes.D then c.gear = "D" -- whatever gear you left it in
		else c.gear = tostring(math.clamp(math.floor(math.max(at.vel.Magnitude, 0) / 17) + 1, 1, 5)) end -- cars with a gear stick
		c.handbrake, c.clutch = auto.hand and 1 or 0, 0
	end
	return c
end
local function down(self, key) -- "is this pedal pressed?"
	if driving() then return key == "Gas" and auto.gasNow or key == "Brake" and auto.brakeNow end
	return realDown(self, key)
end
if realControls and realDown then Driving.SimControls, Pedals.Down = controls, down end

local GRIP = { Clear = 1, Fog = 1, Rain = 0.72, HeavyRain = 0.62, Snow = 0.5, Snowstorm = 0.42 }
local function roadPoint(u, lat)
	local mid, ahead, right = Road.PathFrame(at.path, math.clamp(u, Road.PathStart(at.path) + 1, Road.PathEnd(at.path) - 1))
	return mid + right * lat, ahead
end
local function aim(root, point) -- the wheel angle that brings the car through this point
	local p = root.CFrame:PointToObjectSpace(point)
	local far = math.max(Vector3.new(p.X, 0, p.Z).Magnitude, 4)
	local base = (S.physics.halfBase or 4) * 2
	local angle = math.deg(math.atan2(2 * base * math.sin(math.atan2(-p.X, -p.Z)), far)) -- plus is left
	local spin = root.AssemblyAngularVelocity:Dot(root.CFrame.UpVector)
	local want = angle * (1.1 + at.vel.Magnitude * 0.006) - math.deg(spin) * 0.06
	local most = Physics.MaxSteer(Config, root)
	return math.clamp(want, -most, most)
end
local function pedals(now, want, hard)
	local off = want - now
	local turning = S and math.abs(at.car.PrimaryPart.AssemblyAngularVelocity.Y) > 0.22 and now > 20
	if want < 1 then auto.gasNow, auto.brakeNow = false, now > 0.25 return end
	-- braking in the middle of a turn makes this game's cars slide, so there it only lets go of the gas
	if auto.brakeNow then auto.brakeNow = off < -1 else auto.brakeNow = off < (hard and -2.5 or turning and -14 or -4) end
	if auto.gasNow then auto.gasNow = off > 0 and not auto.brakeNow else auto.gasNow = off > 1.5 and not auto.brakeNow end
end
local function curveSpeed(v, grip) -- how fast you may go now, so every turn ahead is slow enough by the time you're there
	local best = auto.top
	local _, last = roadPoint(at.u, 0)
	for d = 15, 75 + v * 3.4, 15 do
		local _, here = roadPoint(at.u + d, 0)
		local bend = math.acos(math.clamp(last:Dot(here), -1, 1)) / 15
		last = here
		if bend > 0.0012 then best = math.min(best, math.sqrt(auto.corner * grip / bend + 2 * 24 * grip * math.max(0, d - 30 - v * 0.3))) end
	end
	return best
end
---- what's on the road that isn't a car. Herds, boulders and oil come from the game's own formulas, so it knows where they'll be
local function kit(name) local good, m = pcall(function() return require(Kit:WaitForChild(name, 3)) end) return good and m or nil end
local Herd, Stampede, Boulders, Oil, Wave = kit("ElephantHerd"), kit("Stampede"), kit("BoulderFall"), kit("OilSlick"), kit("BigWave")
local sights, strangers, wavy = {}, {}, false
local box = OverlapParams.new()
box.FilterType, box.MaxParts = Enum.RaycastFilterType.Exclude, 24
local function sense()
	local list = {}
	if not at.path then sights = list return end
	local v, now = math.max(at.vel.Magnitude, 8), workspace:GetServerTimeNow()
	local function put(pos, wide, name, soft, still)
		local d, side = along(pos)
		if d and d > -8 and d < 420 and math.abs(side) < 30 then list[#list + 1] = { d = d - (soft and 0 or wide), lo = side - wide, hi = side + wide, name = name, soft = soft, still = still } end
	end
	local function block(cf, size, name) -- a solid box: how much of the road it really covers, also when it lies across it
		local d, side = along(cf.Position)
		if not d or d < -60 or d > 460 then return end
		local _, ahead, right = Road.PathFrame(at.path, at.u + d * at.dir)
		ahead, right = ahead * at.dir, right * at.dir
		local function half(axis) return (math.abs(cf.RightVector:Dot(axis)) * size.X + math.abs(cf.UpVector:Dot(axis)) * size.Y + math.abs(cf.LookVector:Dot(axis)) * size.Z) / 2 end
		local long, wide = half(ahead), half(right)
		if d + long > -8 and side + wide > 1 and side - wide < 27 then list[#list + 1] = { d = math.max(d - long, math.min(d, 0)), lo = side - wide, hi = side + wide, name = name, still = true } end
	end
	if Herd then for _, inst in ipairs(Tags:GetTagged(Herd.Tag)) do local g = Herd.Get(inst) for _, e in ipairs(g and g.p == at.path and g.list or {}) do put(e.at, e.baby and 4 or 6.5, "elephant") end end end
	if Stampede then for _, inst in ipairs(Tags:GetTagged(Stampede.Tag)) do
		local g = Stampede.Get(inst)
		if g and g.p == at.path then
			local d = (g.s - at.u) * at.dir
			local near, past = (d - g.half - 10) / v, (d + g.half + 10) / v
			if d > -20 and d < 420 and g.startAt then
				local from, to = g.startAt + g.on - 1, g.startAt + g.over + 0.8
				if now + past > from and now + near < to then list[#list + 1] = { d = d - g.half - 8, gate = true, name = "buffalos" } end -- they're crossing when I'd be there
			end
		end
	end end
	if Boulders then for _, inst in ipairs(Tags:GetTagged(Boulders.Tag)) do local g = Boulders.Read(inst) for _, spot in ipairs(g and g.points or {}) do put(spot, (g.radius or 4) + 1.5, "boulder", nil, true) end end end
	if Oil then for _, o in pairs(Oil.All()) do put(o.place.Position, math.max(o.wide.X, o.wide.Y) * 0.8, "oil", true) end end
	wavy = Wave ~= nil and Wave.Any() == true
	for _, inst in ipairs(Tags:GetTagged("CrashedCar")) do if inst:IsA("Model") then put(inst:GetPivot().Position, 6, "crashed car", nil, true) end end
	-- a pine that's about to fall is known before it does: where its trunk will lie, and so where the gap will be
	for _, pine in ipairs(Tags:GetTagged("FallingPine")) do
		if pine:IsA("Model") and pine:IsDescendantOf(workspace) then
			local hinge, angle, hit = pine:GetAttribute("Hinge"), pine:GetAttribute("Angle"), false
			local lies = typeof(hinge) == "CFrame" and typeof(angle) == "number"
			for _, part in ipairs(pine:GetChildren()) do
				if part.Name == "Hitbox" and part:IsA("BasePart") then
					local rest = part:GetAttribute("Rest")
					hit = true
					block(lies and typeof(rest) == "CFrame" and hinge * CFrame.Angles(-angle, 0, 0) * hinge:ToObjectSpace(rest) or part.CFrame, part.Size, "fallen tree")
				end
			end
			if not hit and lies then
				local tall = pine:GetAttribute("Height") or 40
				block(hinge * CFrame.Angles(-angle, 0, 0) * CFrame.new(0, tall / 2, 0), Vector3.new(6, tall, 6), "fallen tree")
			end
		end
	end
	-- and anything else solid standing on my half of the road: horses, pigs, cows, trees, whatever it is
	local skip = { at.car, me.Character }
	for _, n in ipairs({ "LocalCabin", "LocalHand", "Traffic", "RoadVisuals", "CabinItems", "Crows", "CashFlights", "BigWaveSkins", "OilLook" }) do skip[#skip + 1] = workspace:FindFirstChild(n) end
	box.FilterDescendantsInstances = skip
	for d = 16, math.min(70 + v * 2.6, 300), 15 do
		for _, lat in ipairs({ 7.5, 19.5 }) do
			local u = at.u + d
			if u < Road.PathEnd(at.path) - 2 then
				local mid, ahead, right = Road.PathFrame(at.path, u)
				for _, part in ipairs(workspace:GetPartBoundsInBox(CFrame.lookAlong(mid + right * lat + Vector3.new(0, 3.3, 0), ahead), Vector3.new(11.5, 3.2, 15), box)) do
					if part.CanCollide and not part:FindFirstAncestor("GasStations") and not (part.Name == "Hitbox" and part.Parent and part.Parent:HasTag("FallingPine")) then
						local m = part:FindFirstAncestorWhichIsA("Model")
						local name = (m and m ~= workspace and m.Name or part.Name):gsub("(%l)(%u)", "%1 %2"):lower()
						block(part.CFrame, part.Size, name)
						strangers[name] = (strangers[name] or 0) + 1
					end
				end
			end
		end
	end
	table.sort(list, function(m, n) return m.d < n.d end)
	sights = list
end
local CAR = 3.8 -- half the car, and a bit
local SPOTS = { 7.5, 19.5, 13.5, 24, 4 } -- places across my half of the road: two lanes, and in between
local function free(lat, reach, v) -- how far this strip is free, up to reach
	local far = reach
	for _, x in ipairs(sights) do if not x.gate and not x.soft and x.d > -6 and x.d < far and lat > x.lo - CAR and lat < x.hi + CAR then far = math.max(x.d, 0) end end
	for _, t in ipairs(things) do
		if math.abs(t.side - lat) < 6.4 and t.d > -14 and t.d < far then
			if not t.moving then far = t.d elseif t.toward then far = math.min(far, t.d * 0.5) elseif t.speed < v + 4 then
				local gap = t.d - 15
				local meet = gap <= 0 and 0 or gap / math.max(v - t.speed, 0.5) * v -- where I'd catch up with it
				far = math.min(far, math.max(gap <= 2 and 0 or 12, meet))
			end
		elseif math.abs(t.side - lat) < 6.4 and t.d <= -14 and t.d > -60 and t.speed and t.speed > v + 12 then far = math.min(far, 25) end -- someone fast right behind in that lane
	end
	return far
end
local function plan(root, v) -- where on the road, and how fast
	local grip = (GRIP[workspace:GetAttribute("Weather") or "Clear"] or 0.7) * (auto.hurt and 0.8 or 1)
	local curve = curveSpeed(v, grip)
	local want, hard, say = curve, false, "Driving"
	if want < auto.top - 5 then say = "Slowing down for a turn" end
	if wavy then want, say = math.min(want, 34), "Careful, big waves" end
	local now, reach = auto.lane or 7.5, 70 + v * 3
	local mine = free(now, reach, v)
	if mine < reach and os.clock() > (auto.switch or 0) then -- something in my way: is another strip better?
		local best, gain = now, mine + 25
		local spots = table.clone(SPOTS)
		for _, x in ipairs(sights) do -- and right through the gaps beside whatever is in the way
			if not x.gate and not x.soft and x.d < reach and #spots < 17 then
				if x.lo > 9.4 then spots[#spots + 1] = math.max((2 + x.lo) / 2, x.lo - 6.5) end
				if x.hi < 19.6 then spots[#spots + 1] = math.min((27 + x.hi) / 2, x.hi + 6.5) end
			end
		end
		for _, lat in ipairs(spots) do
			local f = lat ~= now and free(lat, reach, v) - math.abs(lat - now) * 1.2 or 0
			if f > gain then best, gain = lat, f end
		end
		if best ~= now then auto.lane, auto.switch = best, os.clock() + 0.9 mine = free(best, reach, v) end
	elseif now ~= 7.5 and now ~= 19.5 and os.clock() > (auto.switch or 0) + 1.5 then -- back into a real lane
		local a, b = free(7.5, reach, v), free(19.5, reach, v)
		if math.max(a, b) >= mine then auto.lane, auto.switch = a >= b and 7.5 or 19.5, os.clock() + 1 end
	end
	local lat = auto.lane or 7.5
	auto.blocked = nil
	for _, x in ipairs(sights) do
		if x.gate and x.d > -5 and x.d < 90 + v * 3 then
			want, hard, say = math.min(want, math.sqrt(2 * 42 * grip * math.max(0, x.d - 6))), true, "Letting the " .. x.name .. " pass"
		elseif x.soft and x.d > -4 and x.d < 50 + v * 2 and lat > x.lo - 3 and lat < x.hi + 3 then
			want, say = math.min(want, 30), "Slow over the " .. x.name
		elseif not x.gate and not x.soft and x.d > 0 and x.d < 90 + v * 2.5 and lat > x.lo - 3.6 and lat < x.hi + 3.6 then
			local stop = math.sqrt(2 * 48 * grip * math.max(0, x.d - 15))
			if x.still and stop < 1 then auto.blocked = x end
			want, hard, say = math.min(want, stop), true, "Braking for " .. x.name
		elseif not x.gate and not x.soft and x.d > -8 and x.d < 60 + v and lat > x.lo - 9 and lat < x.hi + 9 then
			want, say = math.min(want, (lat > x.lo - 5.2 and lat < x.hi + 5.2) and 26 or 42), "Going around " .. x.name
		end
	end
	local front
	for _, t in ipairs(things) do
		if t.d > 1 and t.d < 260 and math.abs(t.side - (auto.lat or lat)) < 6 and (not t.toward or t.d < 200) and (not front or t.d < front.d) then front = t end
	end
	if front then
		if front.toward or not front.moving then
			want, hard, say = math.min(want, math.sqrt(2 * 48 * grip * math.max(0, front.d * (front.toward and 0.45 or 1) - 18))), true, "Braking for " .. front.name:lower()
			if not front.toward and want < 1 then auto.blocked = front end
		else
			local gap = front.d - 16 - v * 0.3
			local keep = math.max(0, front.speed) + (gap > 0 and math.min(35, gap * 0.5) or gap * 1.3)
			if keep < want then want, hard, say = math.max(0, keep), gap < 3, "Following a car" end
		end
	end
	if (at.fuel or 1) <= 0.3 then want, say = math.min(want, 22), "Out of fuel, rolling to a stop" end
	local seen = Road.PathEnd(at.path) - at.u
	if seen < 120 then want = math.min(want, math.max(8, seen * 0.35)) end -- the road ahead isn't built yet
	-- the handbrake is for emergencies: going straight, much too fast, something close
	auto.hand = hard and v - want > 22 and math.abs(auto.steer or 0) < 5 and v > 25
	return lat, want, hard, say
end

-- handbrake, getting out and straightening bent wheels, the way you'd do it
local function num(name) return tonumber(at.car and at.car:GetAttribute(name)) or 0 end
local function outside() return (tonumber(me:GetAttribute("CarOutside")) or 0) ~= 0 end
local function waitFor(check, secs) local t = os.clock() repeat task.wait(0.05) until check() or os.clock() - t > secs or not open return check() end
local function handbrake(v)
	local send = Kit.Remotes.ControlInput
	S.grabRemote:FireServer("Handbrake", true)
	for _ = 1, 8 do send:FireServer("Handbrake", v) task.wait(0.05) end
	S.grabRemote:FireServer("Handbrake", false, v)
	return waitFor(function() return math.abs(num("Handbrake") - v) < 0.3 end, 1.5)
end
local function damage(side) return num("Damage_F" .. side) + num("Damage_R" .. side) end
local function repair() -- runs on its own while the car stands still
	local before = damage("L") + damage("R")
	if not handbrake(1) then return end
	for dir, side in pairs({ [-1] = "L", [1] = "R" }) do
		if damage(side) > 0 and S:DoorClear(dir) then
			S.exitRemote:FireServer("Exit", dir)
			if waitFor(outside, 3) then
				task.wait(1.1)
				for _, wheel in ipairs({ "F" .. side, "R" .. side }) do
					for _ = 1, 30 do
						if num("Damage_" .. wheel) <= 0 or not outside() then break end
						S.bangRemote:FireServer(wheel)
						task.wait(0.27)
					end
				end
				S:GetBackIn()
				waitFor(function() return not outside() end, 4)
				task.wait(0.6)
			end
		end
	end
	handbrake(0)
	local after = damage("L") + damage("R")
	if after < before then auto.fixes = auto.fixes + 1 else auto.noFix = os.clock() + 20 end -- blocked here: try again further on
end
-- bees, crows, pigs, anything that got into the car goes out of the window. Fuel and money stay
local function throwOut()
	local items, hand = S and S.items, S and S.hand
	if not auto.hive or not items or not hand or hand.state ~= "Free" or items.holding or os.clock() < (auto.nextThrow or 0) then return end
	for model, view in pairs(items.views) do
		if not view.fuel and model:GetAttribute("Cash") == nil and items:HolderOf(model) == 0 and view.body and view.body.Parent then
			auto.nextThrow = os.clock() + 1.5
			hand.state, hand.heldItem = "Item", model
			items:Grab(model, CFrame.new())
			task.delay(0.5, function()
				pcall(function() items:Release(model, true, Vector3.new(1, 0.25, 0)) end)
				if hand.state == "Item" then hand.state, hand.heldItem = "Free", nil end
				auto.thrown = auto.thrown + 1
			end)
			return
		end
	end
end

-- gas: pull up at a pump, pay, hold the nozzle at the mouth on the dashboard, drive on
local fill = { stage = nil }
local HANDLE = CFrame.fromMatrix(Vector3.new(0.17, -0.1, 0.06), Vector3.new(0, 0.71, -0.71).Unit, Vector3.new(1, 0, 0), Vector3.new(0, -0.71, -0.71).Unit) -- how the hand holds the nozzle
local function bills() return tonumber(workspace:GetAttribute("CrewCash")) or 0 end
local function pickPump()
	local best, score
	for _, st in ipairs(workspace:FindFirstChild("GasStations") and workspace.GasStations:GetChildren() or {}) do
		for _, pump in ipairs(st:FindFirstChild("Pumps") and st.Pumps:GetChildren() or {}) do
			local spot = pump:GetAttribute("SpotCF")
			if typeof(spot) == "CFrame" and pump:GetAttribute("PumpState") == "Ready" then
				local path, u = Road.Nearest(spot.Position)
				local d = path == at.path and u - at.u or nil
				if d and d > 45 and d < 700 then
					local mid, ahead = Road.PathFrame(path, u)
					local go = spot.LookVector:Dot(ahead) >= 0 and spot.LookVector or -spot.LookVector
					local out = (spot.Position - mid).Magnitude -- the pump closest to the road is the easiest
					if not score or out < score then best, score = { pump = pump, spot = spot.Position, go = Vector3.new(go.X, 0, go.Z).Unit, u = u }, out end
				end
			end
		end
	end
	return best
end
local function pay() -- runs on its own while the car stands at the pump
	local pump, cash = S.pump.pump, S.cash
	local function num(x, name) return tonumber(x:GetAttribute(name)) or 0 end
	for _ = 1, 4 do
		local space = num(S.car, "FuelCapacity") - num(S.car, "Fuel")
		if space < 4 or S.pump.pump ~= pump then break end
		if num(pump, "Credit") < 0.05 then
			if bills() < 1 then break end
			for _ = 1, math.clamp(math.ceil(space / 25), 1, bills()) do
				cash.asks = cash.asks + 1
				cash.remote:FireServer("Wallet", cash.asks)
				task.wait(0.45)
				cash.remote:FireServer("Insert", pump)
				task.wait(0.55)
			end
		end
		local t = os.clock()
		while num(pump, "Credit") < 0.05 and os.clock() - t < 3 do task.wait(0.1) end
		if num(pump, "Credit") < 0.05 then break end
		if S.hand.state ~= "Free" then S.hand:Release(false) task.wait(0.2) end
		if not S.pump:GrabNozzle() then break end
		S.hand.state = "Nozzle"
		local look = CFrame.lookAlong(Vector3.zero, Vector3.new(0, -0.35, -1).Unit, Vector3.yAxis)
		S.pump.NozzleTarget = function(self) -- the tip goes to the mouth, the hand follows
			local mouth = S.cockpit and S.cockpit.mouthPoint
			if not mouth or not self.nozzle then return nil end
			return CFrame.new(mouth - look:VectorToWorldSpace(self.nozzle.tip) - look.LookVector * 0.25) * look * HANDLE
		end
		t = os.clock()
		local last, moved = num(S.car, "Fuel"), os.clock()
		while S.pump.nozzle and os.clock() - t < 20 do
			task.wait(0.1)
			local f = num(S.car, "Fuel")
			if f > last + 0.01 then last, moved = f, os.clock() end
			if f >= num(S.car, "FuelCapacity") - 0.5 or num(pump, "Credit") < 0.02 or os.clock() - moved > 3.5 then break end
		end
		S.pump.NozzleTarget = nil
		if S.hand.state == "Nozzle" then S.hand:Release(false) end
		task.wait(0.5)
	end
	auto.fills = auto.fills + 1
	if S.pump.pump then S.pump.remote:FireServer("Leave", S.pump.pump) end
	task.wait(0.6)
end
local function toPump(root, v) -- drives to the pump and stops on the spot. returns the wheel angle and speed, or nil
	local b = fill.to
	if not b.pump.Parent or b.pump:GetAttribute("PumpState") ~= "Ready" and S.pump.pump ~= b.pump then fill.stage = nil return nil end
	local off = b.spot - root.Position
	local ahead = Vector3.new(off.X, 0, off.Z):Dot(b.go) -- how far before the spot I am, measured along the pump
	local wide = Vector3.new(off.X, 0, off.Z) - b.go * ahead
	if ahead < -14 then fill.stage, fill.skip = nil, b.u return nil end -- drove past it
	local point = b.spot - b.go * math.max(ahead - (9 + v * 0.35), -8) -- a point that slides along the pump's own line
	if wide.Magnitude > 3 and ahead > 24 then point = b.spot - b.go * math.max(16, ahead - 14 - wide.Magnitude) end
	local speed = math.clamp(math.sqrt(math.max(0, 2 * 14 * (ahead - 0.5))), 0, 22)
	if ahead < 1.5 then speed = 0 end
	return aim(root, point), speed
end
local function steerNow()
	local root = at.car and at.car.PrimaryPart
	if not driving() then
		auto.gasNow, auto.brakeNow, auto.hand, auto.steer, auto.stuck = false, false, false, nil, 0
		auto.status, auto.tone = not auto.on and "Off" or not at.car and "Waiting for a car" or at.dead and "Crashed" or not S and "Waiting for the car's controls" or (not S.physics or not S.hasFeet) and "Only drives when you're alone in the car" or os.clock() < auto.mine and "You're driving" or "Waiting", auto.on and "warn" or nil
		return
	end
	local v = at.vel:Dot(root.CFrame.LookVector)
	auto.hand = false
	if fill.busy then auto.steer, auto.gasNow, auto.brakeNow, auto.status, auto.tone = 0, false, true, "Filling up", "info" return end
	if S.pump.pump then -- standing at a pump
		if auto.gas and fill.stage == "drive" then
			fill.busy = true
			task.spawn(function()
				local good, why = pcall(pay)
				if not good then warn("[Port0] filling up: " .. tostring(why)) if S and S.pump then S.pump.NozzleTarget = nil end end
				fill.busy, fill.stage, fill.skip = false, nil, fill.to and fill.to.u
			end)
			return
		end
		auto.steer, auto.gasNow, auto.brakeNow, auto.status, auto.tone = 0, false, true, "At the pump. Press Leave to go on", "warn"
		return
	end
	if not at.path then auto.steer, auto.gasNow, auto.brakeNow, auto.status, auto.tone = 0, false, true, "Looking for the road", "warn" return end
	if auto.parked then auto.steer, auto.gasNow, auto.brakeNow, auto.status, auto.tone = 0, false, true, "Fixing the wheels", "info" return end
	if at.dir == -1 then -- facing the wrong way: turn around in three goes
		auto.turn = auto.turn or { back = false, since = os.clock() }
		local turn = auto.turn
		if os.clock() - turn.since > (turn.back and 1.7 or 2.4) or (os.clock() - turn.since > 0.8 and math.abs(v) < 1) then turn.back, turn.since = not turn.back, os.clock() end
		auto.reverse, auto.straight = turn.back and os.clock() + 0.1 or 0, false
		auto.steer, auto.gasNow, auto.brakeNow = turn.back and -34 or 34, math.abs(v) < 11, math.abs(v) > 14
		auto.status, auto.tone = "Turning around", "info"
		return
	end
	auto.turn = nil

	-- fill up when it won't reach the station after this one
	if auto.gas and not fill.stage and at.fuel and os.clock() > (fill.look or 0) then
		fill.look = os.clock() + 1
		if bills() >= 1 and (at.fuel / at.full < 0.55 or at.full - at.fuel >= 25 and at.fuel / at.full < 0.8) then
			local to = pickPump()
			if to and to.u ~= fill.skip then fill.stage, fill.to = "drive", to end
		end
	end
	if fill.stage == "drive" and fill.to.u - at.u < 130 then
		local turn, speed = toPump(root, v)
		if turn then
			auto.steer = turn
			pedals(v, math.min(speed, 22 + math.max(0, fill.to.u - at.u - 60) * 0.35), true)
			if speed == 0 then auto.gasNow, auto.brakeNow = false, true end
			auto.status, auto.tone = "Pulling up at the gas station", "info"
			return
		end
	end

	local lat, want, hard, say = plan(root, v)
	-- bent wheels: stop and straighten them
	auto.hurt = damage("L") + damage("R") > 0
	if auto.fix and auto.hurt and os.clock() > (auto.noFix or 0) and (not sights[1] or sights[1].d > 60) then
-- stop in the open, with room for both doors. a broken wheel barely steers, so then right here is best
		local here = at.side or 7.5
		lat, want, hard, say = math.clamp(here, 6, 17), 0, v < 30, "Stopping to fix a wheel"
		if here < 3 and damage("L") + damage("R") < 2 then lat, want = 12, 22 end
		if want == 0 and math.abs(v) < 0.5 and at.vel.Magnitude < 0.7 then
			auto.parked = true
			task.spawn(function()
				local good, why = pcall(repair)
				if not good then warn("[Port0] fixing the wheels: " .. tostring(why)) auto.noFix = os.clock() + 60 end
				auto.parked = false
			end)
		end
	end
	auto.lat = auto.lat or math.clamp(at.side or lanes, -11, 24)
	auto.lat = auto.lat + math.clamp(lat - auto.lat, -0.3, 0.3) * math.clamp(v / 30, 0.5, 1.5)
	local look = math.clamp(11 + v * 0.42, 12, 46)
	auto.steer = aim(root, (roadPoint(at.u + look, auto.lat)))
	if at.off and at.off > 27 then want = math.min(want, 24) say = "Getting back on the road" end
	pedals(v, want, hard)
	-- stuck against something: back up a little and try again
	if auto.reverse > os.clock() then
		auto.steer, auto.gasNow, auto.brakeNow, auto.hand = auto.straight and math.clamp(-auto.steer, -8, 8) or -auto.steer, true, false, false
		say = "Backing up"
	elseif auto.blocked and want < 1 and math.abs(v) < 1.5 then
		-- standing in front of something that won't move: back up for room to turn, then go through the gap
		auto.wait = (auto.wait or 0) + 1
		say = "Looking for a way around"
		if auto.wait > 50 then
			auto.wait, auto.tries = 0, (auto.tries or 0) + 1
			local behind = false
			for _, t in ipairs(things) do if t.d < -4 and t.d > -32 and math.abs(t.side - (at.side or 7.5)) < 7 then behind = true end end
			if not behind then auto.reverse, auto.straight = os.clock() + 1.6 + math.min(auto.tries, 4) * 0.4, true end
			auto.switch = 0
		end
	elseif auto.gasNow and math.abs(v) < 1.5 and want > 6 then
		auto.stuck = auto.stuck + 1
		if auto.stuck > 60 then
			auto.stuck, auto.tries = 0, (auto.tries or 0) + 1
			auto.straight = false
			auto.reverse = os.clock() + 1.2 + math.min(auto.tries, 4) * 0.5 -- each time a bit further back, and another way out
			auto.lane = auto.tries % 2 == 0 and 7.5 or 19.5
		end
	else auto.stuck = 0 if v > 15 then auto.tries = 0 end end
	auto.status, auto.tone = say, hard and "warn" or "good"
end

-- cash blows through the car every now and then: catch it and put it in the purse
local function catch()
	local cash, hand = S and S.cash, S and S.hand
	if not auto.cash or not cash or not hand or hand.state ~= "Free" or cash.holding or at.dead then return end
	local now = workspace:GetServerTimeNow()
	for _, f in ipairs(cash.flights) do
		local part = (now - f.start) / f.duration
		if not f.gone and part > 0.4 and part < 0.7 then
			cash:Catch(f.id)
			hand:HoldCash()
			task.delay(0.55, function()
				if not cash.holding then return end
				local denied = cash.holding.denied
				cash:Release("Wallet", nil, CFrame.new(), Vector3.zero, CFrame.new())
				if hand.state == "Cash" then hand.state = "Free" end
				if not denied then auto.caught = auto.caught + 1 end
			end)
			return
		end
	end
end
-- a dirty windshield gets wiped with the game's own hand, just like holding the mouse on it. No wiper needed
local rub = { on = false, from = 0, rest = 0 }
local function rubEnd()
	if not rub.on then return end
	rub.on, rub.rest = false, os.clock() + 1.5
	if rub.glass then rub.glass.RayHit = nil end -- back to the game's own one
	if S and S.hand and S.hand.state == "Wipe" then S.hand:Release(false) end
end
local function wipe(dt)
	local glass, hand = S and S.windshield, S and S.hand
	local busy = not glass or not hand or not open or not auto.wipe or at.dead or fill.busy or auto.parked or (S.pump and S.pump.pump) or outside() or (S.cash and #S.cash.flights > 0)
	if busy or (rub.on and (hand.state ~= "Wipe" or glass ~= rub.glass or os.clock() - rub.from > 14)) then return rubEnd() end
	if not rub.on and (hand.state ~= "Free" or os.clock() < rub.rest or (glass.cover or 0) < 0.1 or not hand.shoulder) then return end
	-- how the glass lies in the car, measured once per car
	if rub.glass ~= glass then
		local p = glass:Clamp(Vector3.zero)
		local uv = glass:CabinToUV(p)
		rub.glass, rub.p, rub.uv = glass, p, uv
		rub.x, rub.y = 0.1 / (glass:CabinToUV(p + Vector3.xAxis * 0.1).X - uv.X), 0.1 / (glass:CabinToUV(p + glass.Up * 0.1).Y - uv.Y)
	end
	local reach, best, score = (Config.HandReach or 3) + 0.15, nil, -math.huge
	local now = rub.on and rub.spot or hand.shoulder
	for i, cover in ipairs(glass.tileCover) do -- 16 x 10 little squares, the first one is top left
		if cover > 0.12 then
			local u, w = ((i - 1) % 16 + 0.5) / 16, 1 - (math.floor((i - 1) / 16) + 0.5) / 10
			local spot = glass:Clamp(rub.p + Vector3.xAxis * ((u - rub.uv.X) * rub.x) + glass.Up * ((w - rub.uv.Y) * rub.y))
			local worth = cover - (spot - now).Magnitude * 0.9
			if worth > score and (spot - hand.shoulder).Magnitude < reach then best, score = spot, worth end
		end
	end
	if not best then return rubEnd() end
	if not rub.on then
		rub.on, rub.from, rub.spot = true, os.clock(), best
		auto.wipes = (auto.wipes or 0) + 1
		glass.RayHit = function() return rub.spot end -- the hand asks where to rub: here
		hand.state = "Wipe"
	end
	local go = best - rub.spot
	local step = 5.5 * dt -- about as fast as an arm really moves
	rub.spot = go.Magnitude <= step and best or rub.spot + go.Unit * step
end
-- after a crash: the free Retry, never the revive that costs Robux. Then past the shop before the run
local nextPress = 0
local function again()
	if not auto.retry or not S or os.clock() < nextPress then return end
	if S.death and S.death.up and not S.death.dark and S.death.t and S.death.t > 2.5 then
		nextPress = os.clock() + 3
		auto.runs = auto.runs + 1
		auto.lat, auto.lane, fill.stage, fill.skip, auto.turn, auto.tries = nil, nil, nil, nil, nil, 0
		S.death:Retry()
	elseif S.preRun and S.preRun.up and not S.preRun.waiting then
		nextPress = os.clock() + 2
		S.preRun:Done()
	end
end

---------------------------------------------------------------- menu
local Window = UI:Window({
	Title = "One Armed Drivers", Subtitle = "One Armed Drivers", Height = 440, Key = Enum.KeyCode.RightShift,
	OnClose = function()
		open = false
		for _, c in ipairs(conns) do c:Disconnect() end
		auto.on, auto.wipe = false, false rubEnd()
		if Driving and Driving.SimControls == controls then Driving.SimControls = realControls end -- hands the car back to the game
		if Pedals and Pedals.Down == down then Pedals.Down = realDown end
		screen:Destroy()
	end,
})
local Pilot = Window:Tab("Autopilot", "bot", "Drives for you. Grab the wheel, W or S and it lets go")
local doing = Pilot:Card({ Title = "Off", Text = "Switch on Auto drive below." })
local pilot, awayToggle = {}, nil
Pilot:Section("Autopilot", "Only works while you're alone in the car. The game's server can see how you drive, so it's easier to notice than the co-driver.")
Pilot:Toggle({ Name = "Autopilot 24/7", Info = "Everything below, plus stay connected", Default = false, Callback = function(v)
	for _, h in ipairs(pilot) do h:Set(v) end
	if v and UI.Flags.XAfk then UI.Flags.XAfk:Set(true) end
end })
Pilot:Section("One by one", "Always off when you start.")
pilot[1] = Pilot:Toggle({ Name = "Auto drive", Info = "Stays in your lane, brakes for turns and traffic", Default = false, Callback = function(v) auto.on = v auto.lat, auto.lane, fill.stage, auto.turn = nil, nil, nil, nil end })
pilot[2] = Pilot:Toggle({ Name = "Catch the cash", Info = "Grabs the bills that blow through the car", Default = false, Callback = function(v) auto.cash = v end })
pilot[3] = Pilot:Toggle({ Name = "Stop for gas", Info = "Pulls up, pays with your cash and fills up", Default = false, Callback = function(v) auto.gas = v if not v then fill.stage = nil end end })
pilot[4] = Pilot:Toggle({ Name = "Start again after the run ends", Info = "Crash or no fuel. The free one, never a paid revive", Default = false, Callback = function(v) auto.retry = v end })
pilot[5] = Pilot:Toggle({ Name = "Fix bent wheels", Info = "Pulls over, gets out and hammers them straight", Default = false, Callback = function(v) auto.fix = v end })
pilot[7] = Pilot:Toggle({ Name = "Wipe the windshield", Info = "Rubs it clean by hand. You don't need a wiper", Default = false, Callback = function(v) auto.wipe = v end })
pilot[6] = Pilot:Toggle({ Name = "Throw out animals", Info = "Bees, crows, pigs: everything except fuel and money", Default = false, Callback = function(v) auto.hive = v end })
Pilot:Slider({ Name = "Top speed", Info = "In km/h. Slower is safer", Min = 30, Max = 85, Step = 5, Default = 60, Flag = "AutoTop", Callback = function(n) auto.top = n / 3.6 / meter end })

Pilot:Section("While you're away")
local away = UI:Away({ OnHide = function() if awayToggle then awayToggle:Set(false) end end })
awayToggle = Pilot:Toggle({ Name = "Progress screen", Info = "Covers the game and stops drawing it, so your PC stays cool", Default = false, Callback = function(v) away:Show(v) end })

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
UI:Extras(Window, { Place = 118491569200856 })
UI:AI(Window, { Rules = "The game is One Armed Drivers: you share one car on an endless road and must refuel. Port0 only shows things here, it never steers.", Ideas = { "Will I make it to the next gas?", "Labels from further away" }, Facts = function()
	if not at.car then return "not in a car" end
	return ("%d km/h, %d m driven, fuel %d of %d, about %d m of range, next gas %s m, sharp turn ahead: %s"):format(at.vel.Magnitude * meter * 3.6, at.trip, at.fuel or 0, at.full or 0, (at.fuel or 0) / burn, nextUp.gas and meters(nextUp.gas) or "unknown", tostring(nextUp.sharp == true))
end })
local trip = { top = 0, moved = 0, time = 0, best = 0, close = 0, crashes = 0, last = os.clock() }
local function report()
	local now = os.clock()
	local dt = math.min(now - trip.last, 1)
	trip.last = now
	if not at.car then
		tank:Set({ Title = "No car yet", Text = "Get in and start driving." }) coming:Set({})
		if away:IsShown() then away:Set({ Big = { "...", "waiting for the car" }, Status = auto.status, Tone = "warn" }) end
		return
	end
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
	local tickets = tonumber(me:GetAttribute("Tickets")) or 0
	trip.tickets = trip.tickets or tickets
	trip.had = trip.had or tickets
	if tickets > trip.had then trip.won = (trip.won or 0) + tickets - trip.had end
	trip.had = tickets
	local hours = math.max((now - (trip.since or now)) / 3600, 1 / 3600)
	trip.since = trip.since or now
	doing:Set({ Tag = "Autopilot", Tone = auto.tone, Title = auto.status, Text = auto.on and "Grab the wheel or press W or S to take over." or "Switch on Auto drive below.",
		Chips = { { "Speed", math.floor(kmh + 0.5) .. " km/h" }, { "This run", at.trip >= 1000 and ("%.1f km"):format(at.trip / 1000) or math.floor(at.trip) .. " m" }, { "Tickets won", trip.won or 0, (trip.won or 0) > 0 and "good" or nil }, { "Cash", "$" .. bills() } } })
	if away:IsShown() then
		local mins = (now - trip.since) / 60
		away:Set({ Big = { at.trip >= 1000 and ("%.2f km"):format(at.trip / 1000) or math.floor(at.trip) .. " m", "driven in this run, " .. math.floor(kmh + 0.5) .. " km/h now" }, Status = auto.status, Tone = auto.tone, Bar = at.fuel and at.fuel / at.full or nil, BarName = "Fuel",
			Stats = { { "Tickets won", "+" .. (trip.won or 0), (trip.won or 0) > 0 and "good" or nil }, { "Tickets you have", tickets }, { "Cash", "$" .. bills() }, { "Best distance", ("%.2f km"):format(math.max(tonumber(me:GetAttribute("Best")) or 0, at.trip) / 1000) }, { "New runs", auto.runs }, { "Time", mins >= 60 and ("%.1f h"):format(mins / 60) or math.floor(mins) .. " min" } } })
	end
	log:Set({
		{ Title = "Tickets won", Text = ("You have %d"):format(tickets), Value = "+" .. (trip.won or 0), Note = trip.won and hours > 0.03 and math.floor((trip.won or 0) / hours + 0.5) .. " an hour" or nil, Tone = (trip.won or 0) > 0 and "good" or nil },
		{ Title = "Cash caught", Text = "By autopilot", Value = auto.caught },
		{ Title = "Tanks filled", Text = "By autopilot", Value = auto.fills },
		{ Title = "Wheels fixed", Text = "By autopilot", Value = auto.fixes },
		{ Title = "New runs started", Text = "By autopilot", Value = auto.runs },
		{ Title = "Windshield wiped", Text = "By autopilot", Value = auto.wipes or 0 },
		{ Title = "Thrown out of the car", Text = "By autopilot", Value = auto.thrown },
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
local nextLook, nextRoad, nextReport, nextSense = 0, 0, 0, 0
conns[#conns + 1] = RunService.RenderStepped:Connect(function(dt)
	try("locate", locate)
	if os.clock() > nextRoad then nextRoad = os.clock() + 0.5 try("fuel", watchFuel) try("road", lookAhead) end
	if os.clock() > nextLook then nextLook = os.clock() + 0.1 try("look", look) try("say", say) end
	if os.clock() > nextReport then nextReport = os.clock() + 0.5 try("trip", report) end
	if auto.on and os.clock() > nextSense then nextSense = os.clock() + 0.15 try("looking ahead", sense) end
	try("autopilot", steerNow) try("bees", throwOut) try("cash", catch) try("retry", again) try("windshield", function() wipe(dt) end)
	try("draw", draw)
end)
Window:Load()
UI:Notify({ Title = "Your co-driver is ready", Text = "RightShift hides the menu." })
local env = getgenv and getgenv() or _G
env.Port0Drive = { at = function() return at end, next = function() return nextUp end, things = function() return things end, crash = function() return crash end, burn = function() return burn end, cfg = cfg, trip = trip, auto = auto, fill = fill, pilot = pilot, session = function() return S end, pickPump = pickPump, sights = function() return sights end, strangers = strangers, repair = repair,
	peek = function(u) -- for tests: what the card would know from another spot on this road
		local real = at
		at = setmetatable({ u = u, dir = 1 }, { __index = real })
		local good, why = pcall(lookAhead)
		local seen = nextUp
		at = real
		return good and seen or why
	end,
}
