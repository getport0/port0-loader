-- Port0 for Steal An Egg: finds the best eggs, says which guards you can outrun, and watches your own eggs.
-- The field tabs only show things: nothing here picks up eggs, teleports or touches other players.
-- Base autoplay (off when you start) works inside your own base with the game's own buttons, at a person's pace:
-- treadmill, hatching, placing your eggs, equipping your best pets, upgrades with in-game money. Never Robux.
local UI = (function()
	for _, url in ipairs({ "https://port0-loader.onrender.com/ui.lua", "https://loader.port0.org/ui.lua" }) do
		local ok, ui = pcall(function() return loadstring(game:HttpGet(url))() end)
		if ok and ui then return ui end
	end
	error("Port0 couldn't load its menu. Try again in a minute.", 0)
end)()

local Players, RunService, RS = game:GetService("Players"), game:GetService("RunService"), game:GetService("ReplicatedStorage")
local me = Players.LocalPlayer
local game_ = {}
local ok, err = pcall(function()
	game_.eggs = require(RS.Client.EggState)
	game_.assets = require(RS.Data.Assets).Directory
	game_.areas = require(RS.Data.Areas)
	game_.areas = game_.areas.Directory or game_.areas
	game_.money = require(RS.Shared.Util.AssetEarnings)
	game_.records = require(RS.Shared.Util.EggRecords)
	game_.guards = workspace:WaitForChild("World", 10).Areas.GuardAreas
end)
if not ok then
	UI:Notify({ Title = "Couldn't read the game", Text = "It may still be loading, or it was updated. Try again in a minute.", Duration = 8 })
	warn("[Port0] Steal An Egg: " .. tostring(err))
	task.delay(9, function() UI:Destroy() end)
	return
end

local TIERS = { "Common", "Uncommon", "Rare", "Epic", "Legendary", "Mythic", "Cosmic", "Secret", "Eternal", "Divine", "Titan" } -- in the order of the game's own ranks 1-11
local cfg = { eggs = true, guards = true, players = false, safe = true, rank = 1, most = 15, alert = true, alertRank = 8, chase = true, ready = true, area = nil }
local conns, open = {}, true

---------------------------------------------------------------- numbers
local POWER = { K = 1e3, M = 1e6, B = 1e9, T = 1e12, QA = 1e15, QD = 1e15, Q = 1e15, QI = 1e18, QN = 1e18, SX = 1e21, SP = 1e24 }
local function short(n)
	for _, s in ipairs({ { 1e18, "Qi" }, { 1e15, "Qa" }, { 1e12, "T" }, { 1e9, "B" }, { 1e6, "M" }, { 1e3, "K" } }) do
		if n >= s[1] then return (("%.1f"):format(n / s[1]):gsub("%.0$", "")) .. s[2] end
	end
	return tostring(math.floor(n))
end
local function read(player, stat) -- the game hides invisible characters in these texts
	local stats = player:FindFirstChild("leaderstats")
	local v = stats and stats:FindFirstChild(stat)
	local num, tail = (v and tostring(v.Value) or ""):gsub("[^%w%.]", ""):match("^([%d%.]+)(%a*)")
	return (tonumber(num) or 0) * (tail and tail ~= "" and POWER[tail:upper()] or 1)
end
local function clock(s) s = math.ceil(s) return s >= 3600 and ("%dh %dm"):format(s // 3600, s % 3600 // 60) or s >= 60 and ("%dm %ds"):format(s // 60, s % 60) or s .. "s" end
local function areaName(id) local a = game_.areas[id] return type(a) == "table" and a.DisplayName or tostring(id) end

---------------------------------------------------------------- reading the game
local guards, field, mine, value = {}, {}, {}, {}
local mySpeed = 0
local function person(id) -- the game writes who a guard is after as a player id
	local p = tonumber(id) and Players:GetPlayerByUserId(tonumber(id))
	return p and p.DisplayName or ""
end
local function readGuards()
	mySpeed = read(me, "Speed")
	local seen = {}
	for _, folder in ipairs(game_.guards:GetChildren()) do
		local need, body = folder:GetAttribute("GuardEscapeSpeeds"), folder:FindFirstChild("Guard")
		local id = body and body:GetAttribute("AreaId") or folder.Name
		seen[id] = {
			id = id, name = areaName(id), body = body, need = typeof(need) == "Vector2" and need.X or nil,
			state = body and body:GetAttribute("GuardState") or "Sleeping",
		}
		local g, after = seen[id], body and (body:GetAttribute("TargetPlayer") or "") or ""
		if after == "" and body then after = body:GetAttribute("WakeTargetPlayer") or "" end
		g.awake, g.target, g.me = g.state ~= "Sleeping", person(after), after == tostring(me.UserId)
		g.doing = g.state == "Sleeping" and "asleep" or g.state == "Waking" and "WAKING UP" or g.state == "Chasing" and "CHASING" or "going back"
		if g.target ~= "" then g.doing = g.doing .. (g.me and ", you" or ", " .. g.target) end
		seen[id].safe = seen[id].need ~= nil and mySpeed >= seen[id].need
	end
	guards = seen
end
local function worth(r)
	local key = r.Uid .. "/" .. tostring(r.Version)
	if value[key] == nil then
		local good, n = pcall(game_.money.MutationOnlyRatePerSecond, {
			Category = r.AssetCategory, Scale = r.AssetScale, Mutations = r.Mutations or {}, ColorIndex = r.AssetColorIndex, ColorSeed = r.AssetColorSeed, EyeColor = r.AssetEyeColor,
		})
		value[key] = good and n or false
	end
	return value[key] or 0
end
local function readField()
	local list, keep = {}, {}
	for _, r in ipairs(game_.eggs.ReadFieldEggs().Records) do
		local owner = tostring(r.Uid):match("^FirstAreaEgg_(%d+)_") -- everyone gets their own starter eggs
		local pet = game_.assets[r.AssetCategory]
		if pet and (not owner or owner == tostring(me.UserId)) then
			local rarity, changes = pet.Rarity or {}, {}
			for _, m in pairs(r.Mutations or {}) do changes[#changes + 1] = tostring(m) end
			local e = {
				uid = r.Uid, name = pet.DisplayName or r.AssetCategory, rarity = rarity.DisplayName or "?", rank = rarity.Rank or 0, color = typeof(rarity.Color) == "Color3" and rarity.Color or Color3.new(1, 1, 1),
				area = r.AreaId, areaName = areaName(r.AreaId), spot = (r.BoundsCFrame or r.BottomCFrame).Position, state = r.State, carrier = r.CarrierUserId, money = worth(r), extra = table.concat(changes, ", "),
			}
			e.safe = guards[e.area] ~= nil and guards[e.area].safe
			if e.color.R + e.color.G + e.color.B < 0.7 then e.color = e.color:Lerp(Color3.new(1, 1, 1), 0.55) end -- Secret is almost black
			list[#list + 1] = e
			keep[r.Uid .. "/" .. tostring(r.Version)] = true
		end
	end
	for key in pairs(value) do if not keep[key] then value[key] = nil end end
	table.sort(list, function(a, b) if a.money ~= b.money then return a.money > b.money end return a.uid < b.uid end)
	field = list
end
local function readMine()
	local list, now = {}, workspace:GetServerTimeNow()
	for _, row in ipairs(game_.eggs.ReadOwnedEggs()) do
		if row.OwnerUserId == me.UserId then
			for uid, r in pairs(row.Records) do
				if r.Placement then
					local speed = r.GrowthSpeedMultiplier or 1
					local good, left = pcall(function() return game_.records.WallSecondsRemaining(r, now, speed, game_.records.CurrentNightCredit(r, now, speed)) end)
					local pet = game_.assets[r.AssetCategory]
					list[#list + 1] = { uid = uid, name = pet and pet.DisplayName or r.AssetCategory, left = good and left or nil }
				end
			end
		end
	end
	table.sort(list, function(a, b) local x, y = a.left or math.huge, b.left or math.huge if x ~= y then return x < y end return tostring(a.uid) < tostring(b.uid) end)
	mine = list
end

---------------------------------------------------------------- labels on screen
local screen = Instance.new("ScreenGui")
screen.Name, screen.ResetOnSpawn, screen.IgnoreGuiInset, screen.DisplayOrder = "Port0Eggs", false, true, 5
if not pcall(function() screen.Parent = gethui and gethui() or game:GetService("CoreGui") end) then screen.Parent = me:WaitForChild("PlayerGui") end
local pool, tags = {}, {} -- tags: { spot or body, text, color }
local line = Instance.new("Frame")
line.AnchorPoint, line.BorderSizePixel, line.BackgroundColor3, line.Visible, line.Parent = Vector2.new(0.5, 0.5), 0, Color3.new(1, 1, 1), false, screen
local function label(i)
	if not pool[i] then
		local l = Instance.new("TextLabel")
		l.AnchorPoint, l.BackgroundTransparency, l.Size = Vector2.new(0.5, 1), 1, UDim2.fromOffset(260, 36)
		l.Font, l.TextSize, l.TextStrokeTransparency, l.TextYAlignment = Enum.Font.BuilderSansBold, 15, 0.35, Enum.TextYAlignment.Bottom
		l.Parent = screen
		pool[i] = l
	end
	return pool[i]
end
local tracked -- uid of the egg the line points to
local function shown(e) return (not cfg.area or e.areaName == cfg.area) and e.rank >= cfg.rank and (e.safe or not cfg.safe) and e.state ~= "Claimed" end
local function retag()
	local list, left = {}, cfg.most
	for _, e in ipairs(field) do
		if e.uid == tracked or cfg.eggs and left > 0 and shown(e) then
			if e.uid ~= tracked then left = left - 1 end
			list[#list + 1] = { spot = e.spot, color = e.color, text = e.name .. (e.extra ~= "" and " (" .. e.extra .. ")" or "") .. (e.state == "Dropped" and " - DROPPED" or "") .. "\n$" .. short(e.money) .. "/s", track = e.uid == tracked, up = 2 }
		end
	end
	if cfg.guards then
		for _, g in pairs(guards) do
			if g.body and g.body.Parent then
				list[#list + 1] = { body = g.body, color = g.awake and Color3.fromRGB(248, 113, 113) or Color3.fromRGB(148, 148, 157), text = "Guard " .. g.doing, up = 6 }
			end
		end
	end
	if cfg.players then
		local carrying = {}
		for _, e in ipairs(field) do if e.carrier then carrying[e.carrier] = e end end
		for _, p in ipairs(Players:GetPlayers()) do
			local root = p ~= me and p.Character and p.Character:FindFirstChild("HumanoidRootPart")
			local e = carrying[p.UserId]
			if root then list[#list + 1] = { body = p.Character, color = e and Color3.fromRGB(250, 204, 21) or Color3.new(1, 1, 1), text = p.DisplayName .. (e and "\ncarrying " .. e.name .. " $" .. short(e.money) .. "/s" or ""), up = 4 } end
		end
	end
	tags = list
end
local function draw()
	local cam = workspace.CurrentCamera
	if not cam then return end
	local from, n, target = cam.CFrame.Position, 0, nil
	for _, t in ipairs(tags) do
		local spot = t.spot or t.body.Parent and t.body:GetPivot().Position
		if spot then
			local p, visible = cam:WorldToViewportPoint(spot + Vector3.new(0, t.up, 0))
			if t.track then target = p end
			if visible then
				n = n + 1
				local l = label(n)
				l.Position, l.TextColor3, l.Visible = UDim2.fromOffset(p.X, p.Y), t.color, true
				l.Text = t.text .. "  " .. math.floor((spot - from).Magnitude) .. "m"
			end
		end
	end
	for i = n + 1, #pool do pool[i].Visible = false end
	line.Visible = target ~= nil
	if target then
		local view = cam.ViewportSize
		local a, b = Vector2.new(view.X / 2, view.Y * 0.85), Vector2.new(target.X, target.Y)
		if target.Z < 0 then b = Vector2.new(view.X - b.X, view.Y) end -- behind you: point backwards
		local d = b - a
		line.Position, line.Size, line.Rotation = UDim2.fromOffset((a.X + b.X) / 2, (a.Y + b.Y) / 2), UDim2.fromOffset(d.Magnitude, 2), math.deg(math.atan2(d.Y, d.X))
	end
end

---------------------------------------------------------------- base autoplay
local play = { run = false, hatch = false, place = false, wear = false, treadmill = false, base = false, status = "Off", tone = nil, hatched = 0, placed = 0, worn = 0, bought = 0, mine = 0, retry = {}, nextWear = 0, nextBuy = 0, nextPlace = 0, rest = 0 }
local kit = {}
local kitOk, kitWhy = pcall(function()
	kit.plot = require(RS.Client.PlotState)
	kit.save = require(RS.Shared.Save)
	kit.remotes = require(RS.Shared.Remotes)
	kit.tread = require(RS.Controllers.GUI.TreadmillUpgradeController.Client)
	kit.base = require(RS.Client.BaseUpgrade)
	kit.egg = require(RS.Shared.Eggs.EggToolDisplay)
end)
if not kitOk then warn("[Port0] base autoplay is off, the game changed: " .. tostring(kitWhy)) end
local UIS, Tags = game:GetService("UserInputService"), game:GetService("CollectionService")
local function human() local c = me.Character local h = c and c:FindFirstChildOfClass("Humanoid") return h and h.Health > 0 and h or nil end
local function rootPart() return me.Character and me.Character:FindFirstChild("HumanoidRootPart") end
local function atHome() local part = rootPart() if not part then return false end local good, yes = pcall(kit.plot.ContainsLocalPoint, part.Position) return good and yes == true end
local function onBelt() return #Tags:GetTagged("ActiveTreadmill") > 0 end
local function yours() -- you're walking yourself: it waits a few seconds after you let go
	if UIS:GetFocusedTextBox() then return os.clock() < play.mine end
	for _, k in ipairs({ "W", "A", "S", "D", "Up", "Down", "Left", "Right", "Space" }) do if UIS:IsKeyDown(Enum.KeyCode[k]) then play.mine = os.clock() + 6 end end
	return os.clock() < play.mine
end
local function working() return open and (play.run or play.hatch or play.place or play.wear or play.treadmill or play.base) end
local function walk(spot, close) -- plain walking, like holding W. True when it got there
	local began = os.clock()
	while open and working() and not yours() and os.clock() - began < 9 do
		local h, part = human(), rootPart()
		if not h or not part then return false end
		local flat = (spot - part.Position) * Vector3.new(1, 0, 1)
		if flat.Magnitude <= close then h:MoveTo(part.Position) return true end
		h:MoveTo(spot)
		task.wait(0.1)
	end
	return false
end
local function leaveBelt() -- what jumping does
	if not onBelt() then return true end
	pcall(function() kit.remotes.Treadmill.AskDoff:InvokeServer() end)
	local began = os.clock()
	repeat task.wait(0.1) until not onBelt() or os.clock() - began > 3
	play.rest = os.clock() + 1.5
	return not onBelt()
end
-- the button hangs on an invisible part the game moves along with the egg, not in the egg itself.
-- Only one that says Hatch! counts: on an egg that isn't ready the same button would offer a Robux skip
local function hatchPrompt(spot)
	local best, far
	for _, part in ipairs(workspace:GetChildren()) do
		if part.Name == "SmartPromptPart" and part:IsA("BasePart") then
			local d = ((part.Position - spot) * Vector3.new(1, 0, 1)).Magnitude
			if d < 8 and (not far or d < far) then
				for _, x in ipairs(part:GetDescendants()) do
					if x:IsA("ProximityPrompt") and x.Enabled and x.ActionText == "Hatch!" and x:GetAttribute("PlacedEggPrompt") == true then best, far = x, d end
				end
			end
		end
	end
	return best
end
local function eggModel(uid) local f = workspace:FindFirstChild("PlacedEggRenders") return f and f:FindFirstChild(me.UserId .. "_" .. uid) end
local function readyEggs() local list = {} for _, e in ipairs(mine) do if e.left and e.left <= 0 then local good, yes = pcall(game_.eggs.IsReadyToHatch, e.uid) local r = game_.eggs.ReadOwnedEgg(me.UserId, e.uid) if good and yes and r and not r.Locked and os.clock() > (play.retry[e.uid] or 0) then list[#list + 1] = e.uid end end end return list end
local function hatchOne()
	local ready = readyEggs()
	if #ready == 0 then return false end
	play.status, play.tone = #ready == 1 and "Hatching an egg" or "Hatching " .. #ready .. " eggs", "good"
	if not leaveBelt() then return false end
	local uid = ready[1]
	local egg = eggModel(uid)
	if not egg or not walk(egg:GetPivot().Position, 4.5) then play.retry[uid] = os.clock() + 6 return true end
	task.wait(0.5 + math.random() * 0.4)
	local prompt = hatchPrompt(egg:GetPivot().Position)
	if not prompt or not game_.eggs.IsReadyToHatch(uid) then play.retry[uid] = os.clock() + 6 return true end
	fireproximityprompt(prompt)
	local began = os.clock()
	repeat task.wait(0.25) until game_.eggs.ReadOwnedEgg(me.UserId, uid) == nil or os.clock() - began > 20 or not open
	if game_.eggs.ReadOwnedEgg(me.UserId, uid) then play.retry[uid] = os.clock() + 60 else play.hatched = play.hatched + 1 play.nextWear = math.min(play.nextWear, os.clock() + 2) end
	return true
end
local function loose() -- my eggs that aren't placed yet
	local list = {}
	for uid, r in pairs(game_.eggs.ReadOwnerEggs(me.UserId)) do if not r.Placement and os.clock() > (play.retry[uid] or 0) then list[#list + 1] = { uid = uid, money = worth({ Uid = uid, Version = 0, AssetCategory = r.AssetCategory, AssetScale = r.AssetScale, Mutations = r.Mutations, AssetColorIndex = r.AssetColorIndex, AssetColorSeed = r.AssetColorSeed, AssetEyeColor = r.AssetEyeColor }) } end end
	table.sort(list, function(a, b) if a.money ~= b.money then return a.money > b.money end return a.uid < b.uid end)
	return list
end
local function freeSpots(plot) -- open places on my egg area, nearest to me first
	local area, center, taken, list = plot.PetArea, plot.CenterPoint.CFrame, {}, {}
	for _, r in pairs(game_.eggs.ReadOwnerEggs(me.UserId)) do if r.Placement and r.Placement.LocalCFrame then taken[#taken + 1] = (center * r.Placement.LocalCFrame).Position end end
	local here = rootPart().Position
	for x = -area.Size.X / 2 + 6, area.Size.X / 2 - 6, 8 do for z = -area.Size.Z / 2 + 6, area.Size.Z / 2 - 6, 8 do
		local spot, clear = area.CFrame:PointToWorldSpace(Vector3.new(x, area.Size.Y / 2, z)), true
		for _, t in ipairs(taken) do if ((t - spot) * Vector3.new(1, 0, 1)).Magnitude < 7.5 then clear = false break end end
		if clear then list[#list + 1] = spot end
	end end
	table.sort(list, function(a, b) return (a - here).Magnitude < (b - here).Magnitude end)
	return list, center
end
local function placeOne()
	if os.clock() < play.nextPlace then return false end
	local egg = loose()[1]
	local plot = egg and kit.plot.ResolvePlot()
	if not plot then return false end
	play.status, play.tone = "Placing an egg", "good"
	if not leaveBelt() then return false end
	local spots, center = freeSpots(plot)
	if #spots == 0 then play.nextPlace = os.clock() + 60 return false end
	if not walk(spots[1], 9) then return true end
	local good = game_.eggs.WearEggTool(egg.uid)
	task.wait(0.6)
	local done = false
	for i = 1, good and math.min(3, #spots) or 0 do
		done = game_.eggs.PlantEgg(egg.uid, center:ToObjectSpace(CFrame.new(spots[i])), i - 1) == true
		if done then break end
		task.wait(1)
	end
	if done then play.placed = play.placed + 1 else play.retry[egg.uid] = os.clock() + 60 end
	play.nextPlace = os.clock() + 1.5
	return true
end
local function wearBest()
	if os.clock() < play.nextWear then return end
	play.nextWear = os.clock() + 300
	local before = tonumber(me:GetAttribute("MoneyPerSecond")) or 0
	local good, why = kit.remotes.Haul.WearBest:InvokeServer() -- the game's own Equip Best button. It wants 5 seconds in between
	if good ~= true then play.nextWear = os.clock() + 20 play.wearSaid = tostring(why) return end
	task.wait(1)
	local now = tonumber(me:GetAttribute("MoneyPerSecond")) or 0
	if now > before then play.worn = play.worn + 1 UI:Notify({ Title = "Equipped your best pets", Text = "$" .. short(before) .. "/s is now $" .. short(now) .. "/s." }) end
end
local function prices() -- what the next treadmill and base cost, in game money
	local data = kit.save.Await()
	local _, belt = kit.tread.GetNextConfig(data)
	local _, tier = kit.base.ResolveNextTier(data)
	return tonumber(data.Money) or 0, belt, tier
end
local function buyOne()
	if os.clock() < play.nextBuy then return end
	play.nextBuy = os.clock() + 5
	local cash, belt, tier = prices()
	if play.treadmill and belt and cash >= belt.Price then
		play.status = "Upgrading the treadmill"
		if kit.tread.RequestCashUpgrade() then play.bought = play.bought + 1 end
		play.nextBuy = os.clock() + 8
	elseif play.base and tier and cash >= tier.Cost then
		play.status = "Upgrading the base"
		if kit.base.PurchaseNextTier() then play.bought = play.bought + 1 end
		play.nextBuy = os.clock() + 8
	end
end
local function train()
	if onBelt() then play.status, play.tone = "Running on the treadmill", "good" return end
	if os.clock() < play.rest then return end
	local belt
	for _, m in ipairs(workspace:FindFirstChild("__ClientTreadmillRenders") and workspace.__ClientTreadmillRenders:GetChildren() or {}) do if m.Name == "TreadmillRender_" .. tostring(kit.plot.ResolveLocalSlot()) then belt = m end end
	if not belt then play.status, play.tone = "Your base has no treadmill yet", "warn" return end
	play.status, play.tone = "Walking to the treadmill", nil
	local spot = belt:GetPivot().Position
	if walk(spot, 1.5) then local began = os.clock() repeat task.wait(0.2) until onBelt() or os.clock() - began > 4 end
	if not onBelt() then play.rest = os.clock() + 8 end
end
local function playStep()
	if not working() then play.status, play.tone = "Off", nil return end
	if not kitOk then play.status, play.tone = "The game was updated, this needs a new version", "bad" return end
	if play.wear then wearBest() end
	if play.treadmill or play.base then buyOne() end
	if not (play.run or play.hatch or play.place) then play.status, play.tone = "Watching your base", nil return end
	if yours() then play.status, play.tone = "You're walking, it waits", "warn" return end
	if not human() or not onBelt() and not atHome() then play.status, play.tone = "Waiting until you're back in your base", "warn" return end
	if play.hatch and hatchOne() then return end
	if play.place and placeOne() then return end
	if play.run then train() else play.status, play.tone = "Waiting for the next egg", nil end
end

---------------------------------------------------------------- menu
local Window = UI:Window({
	Title = "Steal An Egg", Subtitle = "Steal An Egg", Key = Enum.KeyCode.RightShift,
	OnClose = function()
		open = false
		for _, c in ipairs(conns) do c:Disconnect() end
		screen:Destroy()
	end,
})
local Eggs = Window:Tab("Eggs", "search", "The best eggs in the field right now")
local stats = Eggs:Stats({ "Your money a second", "Your speed" })
local pointBest = function() end
local star = Eggs:Card({ Title = "Looking at the field", OnAction = function() pointBest() end })
local pick = Eggs:Dropdown({ Name = "Point me to", Info = "Draws a line to that egg", Options = { "Nothing" }, Default = "Nothing", Callback = function() end })
Eggs:Section("Top eggs", "Money per second, before boosts. Click one to get a line to it")
local pointAt = function() end
local top = Eggs:List({ Empty = "No eggs fit. Switch off \"Only guards I can outrun\" to see the rest.", OnClick = function(row) pointAt(row.Key) end })
Eggs:Section("Show")
Eggs:Toggle({ Name = "Egg labels", Info = "Name and money through walls", Default = true, Flag = "Eggs", Callback = function(v) cfg.eggs = v retag() end })
Eggs:Toggle({ Name = "Only guards I can outrun", Info = "Hides eggs in areas you're too slow for", Default = true, Flag = "Safe", Callback = function(v) cfg.safe = v retag() end })
local places = { "Every area" }
for id in pairs(game_.areas) do local n = areaName(id) if not table.find(places, n) and type(game_.areas[id]) == "table" then places[#places + 1] = n end end
table.sort(places, function(a, b) if (a == "Every area") ~= (b == "Every area") then return a == "Every area" end return a < b end)
Eggs:Dropdown({ Name = "Only this area", Options = places, Default = "Every area", Callback = function(v) cfg.area = v ~= "Every area" and v or nil retag() end })
Eggs:Dropdown({ Name = "Lowest rarity", Options = TIERS, Default = TIERS[1], Flag = "Rank", Callback = function(v) cfg.rank = table.find(TIERS, v) or 1 retag() end })
Eggs:Slider({ Name = "Most labels at once", Min = 5, Max = 50, Step = 5, Default = cfg.most, Flag = "Most", Callback = function(n) cfg.most = n retag() end })
Eggs:Section("Alerts")
Eggs:Toggle({ Name = "Tell me about rare eggs", Default = true, Flag = "Alert", Callback = function(v) cfg.alert = v end })
Eggs:Dropdown({ Name = "Rare means", Info = "This rarity or better", Options = TIERS, Default = TIERS[8], Flag = "AlertRank", Callback = function(v) cfg.alertRank = table.find(TIERS, v) or 8 end })

local Guards = Window:Tab("Guards", "eye", "Who's awake, and who you can outrun")
Guards:Toggle({ Name = "Guard labels", Default = true, Flag = "Guards", Callback = function(v) cfg.guards = v retag() end })
Guards:Toggle({ Name = "Warn me when a guard chases me", Default = true, Flag = "Chase", Callback = function(v) cfg.chase = v end })
local goal = Guards:Card({ Title = "Looking at the guards" })
Guards:Section("Areas", "The speed you need to get away with an egg")
local areas = Guards:List({ Empty = "No guards found." })

local Base = Window:Tab("My eggs", "home", "Eggs growing in your base")
local doing = Base:Card({ Title = "Base autoplay is off", Text = "Switch it on below and stay in your base." })
local parts = {}
Base:Section("Base autoplay", "Only inside your own base, with the game's own buttons. This game kicks for cheats, so it never teleports or steals. It's still a bot, so use it at your own risk.")
Base:Toggle({ Name = "Autoplay 24/7", Info = "Everything below except upgrades, plus stay connected", Default = false, Callback = function(v)
	for i = 1, 4 do parts[i]:Set(v) end
	if v and UI.Flags.XAfk then UI.Flags.XAfk:Set(true) end
end })
parts[1] = Base:Toggle({ Name = "Run on the treadmill", Info = "More speed, so you outrun more guards", Default = false, Callback = function(v) play.run = v if not v then task.spawn(leaveBelt) end end })
parts[2] = Base:Toggle({ Name = "Hatch ready eggs", Info = "Never touches a skip that costs Robux", Default = false, Callback = function(v) play.hatch = v end })
parts[3] = Base:Toggle({ Name = "Place my eggs", Info = "Best one first, in a free spot", Default = false, Callback = function(v) play.place = v end })
parts[4] = Base:Toggle({ Name = "Equip my best pets", Info = "Now, after every hatch, and every 5 minutes", Default = false, Callback = function(v) play.wear = v play.nextWear = 0 end })
Base:Toggle({ Name = "Upgrade the treadmill", Info = "As soon as you have the game money for it", Default = false, Callback = function(v) play.treadmill = v end })
Base:Toggle({ Name = "Upgrade the base", Info = "As soon as you have the game money for it", Default = false, Callback = function(v) play.base = v end })
Base:Section("Next upgrades", "At the money you make now")
local upgrades = Base:List({ Empty = "Looking at your base." })
Base:Section("Tools")
Base:Toggle({ Name = "Tell me when an egg is ready", Default = true, Flag = "Ready", Callback = function(v) cfg.ready = v end })
local awayToggle
local away = UI:Away({ OnHide = function() if awayToggle then awayToggle:Set(false) end end })
awayToggle = Base:Toggle({ Name = "Progress screen", Info = "Covers the game and stops drawing it, so your PC stays cool", Default = false, Callback = function(v) away:Show(v) end })
Base:Section("Growing")
local growing = Base:List({ Empty = "You have no eggs growing." })
Base:Section("Since you opened this")
local session = Base:List()

UI:Extras(Window, { Resume = [[local ok, code = pcall(readfile, "Port0/steal-an-egg.lua")
loadstring(ok and code or game:HttpGet("https://port0-loader.onrender.com/games/steal-an-egg.lua"))()]] })
local mySpot = function() return "" end
UI:AI(Window, { Rules = "The game is Steal An Egg: players carry eggs home from areas with guards. You can only get away if you're faster than the guard. Port0 only shows things here, it can't steal or move.", Ideas = { "Which egg should I go for?", "Only show Secret eggs", "What speed do I need next?" }, Facts = function() return mySpot() end })
local People = Window:Tab("Players", "users", "Everyone in this server")
People:Toggle({ Name = "Player labels", Info = "Also shows which egg they're carrying", Default = false, Flag = "Players", Callback = function(v) cfg.players = v retag() end })
People:Section("Richest", "Money per second and speed")
local rich = People:List({ Empty = "Nobody here." })

---------------------------------------------------------------- keeping it up to date
local names, known, told, chasing = {}, nil, nil, {} -- names: dropdown text -> uid
pointAt = function(uid) -- clicking the same egg again switches the line off
	for text, id in pairs(names) do if id == uid then pick:Set(tracked == uid and "Nothing" or text) tracked = names[pick:Get() or ""] return end end
end
local function watchGuards()
	readGuards()
	local list, rows = {}, {}
	for _, g in pairs(guards) do list[#list + 1] = g end
	table.sort(list, function(a, b) local x, y = a.need or math.huge, b.need or math.huge if x ~= y then return x < y end return a.name < b.name end)
	for _, g in ipairs(list) do
		rows[#rows + 1] = { Title = g.name, Text = g.doing, Value = g.need and short(math.round(g.need)) or "?", Note = "speed needed", Tag = g.safe and "SAFE" or "TOO FAST", TagTone = g.safe and "good" or "bad" }
		local stage = g.me and g.state or nil -- one warning when it wakes up, one when it starts running
		if stage and stage ~= chasing[g.id] and cfg.chase and (stage == "Waking" or stage == "Chasing") then
			UI:Notify({ Title = stage == "Waking" and "A guard is waking up" or "RUN! A guard is after you", Text = g.name .. (g.safe and ". You're fast enough, keep going." or ". You're slower than it.") })
		end
		chasing[g.id] = stage
	end
	areas:Set(rows)
	local nextUp -- the slowest guard you still can't outrun
	for _, g in ipairs(list) do if g.need and not g.safe and not nextUp then nextUp = g end end
	if nextUp then
		goal:Set({ Tag = "Next area", Tone = "info", Title = nextUp.name, Text = wait_(nextUp.need) and "At your pace you're fast enough in about " .. wait_(nextUp.need) .. "." or "Get faster than this guard and its eggs are yours.", Bar = nextUp.need > 0 and mySpeed / nextUp.need or 0,
			Chips = { { "Your speed", short(mySpeed) }, { "You need", short(math.ceil(nextUp.need)) }, { "Missing", short(math.ceil(nextUp.need - mySpeed)), "warn" } } })
	elseif #list > 0 then goal:Set({ Tag = "Guards", Tone = "good", Title = "You outrun every guard", Text = "Every egg in the field is safe for you to take." }) end
	retag()
end
local bestEgg
local began, startRate = os.clock(), nil
local startSpeed, hatched, topSeen = nil, 0, nil -- since you opened this
local function wait_(need) -- how long until your speed gets there, at the pace you've had so far
	local mins = (os.clock() - began) / 60
	local pace = startSpeed and mins >= 2 and (mySpeed - startSpeed) / mins or 0
	return pace > 0 and need > mySpeed and clock((need - mySpeed) / pace * 60) or nil
end
mySpot = function()
	local eggs, guardsNow = {}, {}
	for i = 1, math.min(8, #field) do local e = field[i] eggs[i] = ("%s %s in %s $%s/s %s"):format(e.rarity, e.name, e.areaName, short(e.money), e.safe and "safe" or "guard is faster") end
	for _, g in pairs(guards) do guardsNow[#guardsNow + 1] = ("%s needs %s speed, %s"):format(g.name, g.need and short(g.need) or "?", g.doing) end
	return ("speed %s. Eggs: %s. Guards: %s"):format(short(mySpeed), table.concat(eggs, "; "), table.concat(guardsNow, "; "))
end
pointBest = function() if bestEgg then pointAt(bestEgg.uid) end end
local function step()
	readField()
	readMine()

	local best, lines, options, by = nil, {}, { "Nothing" }, {}
	for _, e in ipairs(field) do
		if e.safe and e.state == "Slot" and not best then best = e end
		if #lines < 10 and shown(e) then
			lines[#lines + 1] = { Key = e.uid, Badge = #lines + 1, Title = e.name, Text = e.rarity .. " in " .. e.areaName, Value = "$" .. short(e.money), Note = "a second", Tag = not e.safe and "TOO SLOW" or nil, TagTone = "bad" }
			local text = e.name .. "  $" .. short(e.money)
			while by[text] do text = text .. " " end
			by[text] = e.uid
			options[#options + 1] = text
		end
	end
	local chosen = names[pick:Get() or ""]
	names = by
	if table.concat(options, "|") ~= told then
		told = table.concat(options, "|")
		pick:Refresh(options)
		if chosen and names[pick:Get() or ""] ~= chosen then pick:Set("Nothing") end -- that egg is gone
	end
	tracked = names[pick:Get() or ""]
	local rate = read(me, "Money/s")
	startRate = startRate or rate
	startSpeed = startSpeed or (mySpeed > 0 and mySpeed or nil)
	if field[1] and (not topSeen or field[1].money > topSeen.money) then topSeen = field[1] end
	bestEgg = best
	stats:Set("Your money a second", "$" .. short(rate))
	if best then
		star:Set({ Tag = "Best egg you can steal", Tone = "good", Title = best.name .. (best.extra ~= "" and " (" .. best.extra .. ")" or ""), Text = best.rarity .. " in " .. best.areaName .. ". You're faster than its guard.",
			Chips = { { "Money a second", "$" .. short(best.money), "good" }, { "Adds to yours", rate > 0 and ("+%d%%"):format(math.min(best.money / rate * 100, 99999)) or "all of it" }, { "An hour", "$" .. short(best.money * 3600) } },
			Action = tracked == best.uid and "Hide the line" or "Point me to it" })
	else star:Set({ Tag = "Best egg you can steal", Title = "None right now", Text = "Every egg out there has a guard that's faster than you, or someone is carrying it." }) end
	session:Set({
		{ Title = "Money a second", Text = "When you opened this: $" .. short(startRate), Value = "$" .. short(rate), Tone = rate > startRate and "good" or nil },
		{ Title = "Gained", Value = (rate >= startRate and "+$" or "-$") .. short(math.abs(rate - startRate)), Note = "a second", Text = "Eggs you hatched and sold" },
		{ Title = "Eggs hatched", Value = hatched },
		{ Title = "Best egg seen", Text = topSeen and topSeen.rarity .. " in " .. topSeen.areaName or nil, Value = topSeen and topSeen.name or "None yet", Note = topSeen and "$" .. short(topSeen.money) .. "/s" or nil },
		{ Title = "Time", Value = math.floor((os.clock() - began) / 60) .. " min" },
	})
	stats:Set("Your speed", short(mySpeed))
	for _, row in ipairs(lines) do row.On = row.Key == tracked end
	top:Set(lines)

	if kitOk then
		local good, cash, belt, tier = pcall(prices)
		if good then
			local rows = {}
			local function add(what, name, cost)
				local left = cost - cash
				rows[#rows + 1] = { Title = what, Text = name, Value = "$" .. short(cost), Note = left <= 0 and "you can buy it" or rate > 0 and "in " .. clock(left / rate) or "no income yet", Tone = left <= 0 and "good" or nil }
			end
			if belt then add("Treadmill", belt.DisplayName, belt.Price) else rows[#rows + 1] = { Title = "Treadmill", Value = "Best one" } end
			if tier then add("Base", "Next size", tier.Cost) else rows[#rows + 1] = { Title = "Base", Value = "Biggest" } end
			upgrades:Set(rows)
		end
	end
	doing:Set({ Tag = "Base autoplay", Tone = play.tone, Title = play.status == "Off" and "Off" or play.status, Text = play.status == "Off" and "Switch it on below and stay in your base." or "Walk or jump yourself and it waits for you.",
		Chips = play.status ~= "Off" and { { "Hatched", play.hatched }, { "Placed", play.placed }, { "Upgrades", play.bought } } or nil })
	local grow = {}
	for _, e in ipairs(mine) do grow[#grow + 1] = { Title = e.name, Value = e.left == nil and "Growing" or e.left <= 0 and "Ready" or clock(e.left), Tone = e.left and e.left <= 0 and "good" or nil } end
	growing:Set(grow)

	-- alerts only speak about things that happen after the menu opened
	local now, first = { eggs = {}, ready = {} }, known == nil
	for _, e in ipairs(field) do
		now.eggs[e.uid] = true
		if not first and cfg.alert and not known.eggs[e.uid] and e.rank >= cfg.alertRank then
			UI:Notify({ Title = e.rarity .. " egg: " .. e.name, Text = "$" .. short(e.money) .. "/s in " .. e.areaName .. (e.safe and "" or ". You're too slow for that guard."), Duration = 7 })
		end
	end
	for _, e in ipairs(mine) do
		if e.left and e.left <= 0 then
			now.ready[e.uid] = true
			if not first and cfg.ready and not known.ready[e.uid] then UI:Notify({ Title = e.name .. " is ready", Text = "Go hatch it in your base." }) end
		end
	end
	if known then -- a ready egg that's gone was hatched
		local still = {}
		for _, e in ipairs(mine) do still[e.uid] = true end
		for uid in pairs(known.ready) do if not still[uid] then hatched = hatched + 1 end end
	end
	known = now
	if away:IsShown() then
		local ready, soon, goalGuard = 0, nil, nil
		for _, e in ipairs(mine) do if e.left and e.left <= 0 then ready = ready + 1 elseif e.left and not soon then soon = e.left end end
		for _, g in pairs(guards) do if g.need and not g.safe and (not goalGuard or g.need < goalGuard.need) then goalGuard = g end end
		local mins = (os.clock() - began) / 60
		away:Set({ Big = { "$" .. short(rate), "a second" }, Status = play.status ~= "Off" and play.status or ready > 0 and (ready == 1 and "1 egg is ready to hatch" or ready .. " eggs are ready to hatch") or soon and "Next egg ready in " .. clock(soon) or "No eggs growing", Tone = play.status ~= "Off" and play.tone or ready > 0 and "good" or nil,
			Bar = goalGuard and goalGuard.need > 0 and math.min(mySpeed / goalGuard.need, 1) or nil, BarName = goalGuard and "Speed to outrun " .. goalGuard.name or nil,
			Stats = { { "Gained", (rate >= startRate and "+$" or "-$") .. short(math.abs(rate - startRate)) .. "/s", rate > startRate and "good" or nil }, { "Eggs growing", #mine - ready }, { "Eggs hatched", hatched }, { "Best egg for you", best and best.name or "None" }, { "Your speed", short(mySpeed) }, { "Time", mins >= 60 and ("%.1f h"):format(mins / 60) or math.floor(mins) .. " min" } } })
	end

	local who = {}
	for _, p in ipairs(Players:GetPlayers()) do who[#who + 1] = { name = p.DisplayName, money = read(p, "Money/s"), speed = read(p, "Speed") } end
	table.sort(who, function(a, b) return a.money > b.money end)
	for i, p in ipairs(who) do who[i] = { Badge = i, Title = p.name, Text = short(p.speed) .. " speed", Value = "$" .. short(p.money), Note = "a second" } end
	rich:Set(who)
	retag()
end
conns[#conns + 1] = RunService.RenderStepped:Connect(draw)
Window:Load()
task.spawn(function()
	while open do
		local good, why = pcall(step)
		if not good then warn("[Port0] Steal An Egg: " .. tostring(why)) end
		for _ = 1, 4 do task.wait(0.25) if open then pcall(watchGuards) end end
	end
end)
task.spawn(function()
	local said
	while open do
		local good, why = pcall(playStep)
		if not good and why ~= said then said = why warn("[Port0] base autoplay: " .. tostring(why)) end
		task.wait(good and 0.5 or 3)
	end
end)
UI:Notify({ Title = "Steal An Egg is ready", Text = "RightShift hides the menu. The labels stay." })
local env = getgenv and getgenv() or _G
env.Port0Eggs = { play = play, parts = parts, onBelt = onBelt, loose = loose, freeSpots = function() return freeSpots(kit.plot.ResolvePlot()) end, away = away, field = function() return field end, guards = function() return guards end, mine = function() return mine end, cfg = cfg, pick = pick, retag = retag, forget = function(uid) if known then known.eggs[uid] = nil end end }
