-- Port0 for Just a baseplate: your hats leave your head and move in patterns around you.
-- It unhooks each hat you wear and moves it every frame while your client is in charge of its physics.
-- Hats never collide, so they can't push or fling anyone.
local UI = (function()
	for _, url in ipairs({ "https://port0-loader.onrender.com/ui.lua", "https://loader.port0.org/ui.lua" }) do
		local ok, ui = pcall(function() return loadstring(game:HttpGet(url))() end)
		if ok and ui then return ui end
	end
	error("Port0 couldn't load its menu. Try again in a minute.", 0)
end)()

local Players, RunService = game:GetService("Players"), game:GetService("RunService")
local me = Players.LocalPlayer
local cfg = { on = false, pattern = "Ring", speed = 1.5, radius = 5, height = 0, spin = true }
local hats, conns, trail = {}, {}, {}
local clock = 0

local function drop(hat)
	local i = table.find(hats, hat)
	if i then table.remove(hats, i) end
end

-- unhook one hat, remembering where it sat so "Worn" can put it back in place
local function take(acc)
	if not acc:IsA("Accessory") then return end
	for _, h in ipairs(hats) do if h.acc == acc then return end end
	local handle = acc:WaitForChild("Handle", 3)
	local weld = handle and (handle:FindFirstChild("AccessoryWeld") or handle:WaitForChild("AccessoryWeld", 2))
	if not weld or not weld.Part1 or not acc:IsDescendantOf(workspace) then return end
	local hat = { acc = acc, handle = handle, home = weld.Part1, rest = weld.C1 * weld.C0:Inverse() }
	weld:Destroy()
	handle.CanCollide, handle.CanTouch, handle.Massless = false, false, true
	hats[#hats + 1] = hat
end
local function takeAll()
	if not cfg.on or not me.Character then return end
	for _, acc in ipairs(me.Character:GetChildren()) do task.spawn(take, acc) end
end

---------------------------------------------------------------- patterns: hat i of n, at time t -> where it goes
local TAU = math.pi * 2
local function around(root, angle, radius, y)
	return CFrame.new(root.Position + Vector3.new(math.cos(angle) * radius, y, math.sin(angle) * radius)) * CFrame.Angles(0, -angle, 0)
end
local PATTERNS = {
	Ring = function(i, n, t, root) return around(root, i / n * TAU + t, cfg.radius, cfg.height) end,
	Halo = function(i, n, t, root) return around(root, i / n * TAU + t, math.max(1.2, cfg.radius * 0.4), cfg.height + 3.6) end,
	Spiral = function(i, n, t, root)
		local along = (t / TAU + i / n) % 1
		return around(root, along * TAU * 2 + t, cfg.radius * (1 - along * 0.6), cfg.height - 2 + along * 7)
	end,
	Atom = function(i, n, t, root)
		local tilt = CFrame.Angles(0, (i % 3) * TAU / 6, 0) * CFrame.Angles(math.rad(65), 0, 0)
		local a = i / n * TAU + t
		return CFrame.new(root.Position + Vector3.new(0, cfg.height, 0)) * tilt * CFrame.new(math.cos(a) * cfg.radius, 0, math.sin(a) * cfg.radius)
	end,
	Wings = function(i, n, t, root)
		local side, k = i % 2 == 0 and 1 or -1, math.ceil(i / 2)
		local reach = cfg.radius / math.max(1, math.ceil(n / 2))
		return root.CFrame * CFrame.new(side * (1 + k * reach), cfg.height + 1 + k * 0.35 + math.sin(t * 2 - k * 0.5) * k * 0.3, 1.2 + k * 0.15)
	end,
	Snake = function(i, n, t, root)
		local spot = trail[math.max(1, #trail - i * math.floor(4 + cfg.radius))] or root.CFrame
		return spot * CFrame.new(0, cfg.height + math.sin(t * 2 + i) * 0.4, 0)
	end,
	Worn = function(i, n, t, root, hat) return hat.home.Parent and hat.home.CFrame * hat.rest or root.CFrame end,
}
local NAMES = { "Ring", "Halo", "Spiral", "Atom", "Wings", "Snake", "Worn" }

local mine = 0
local function step(dt)
	local char = me.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if not root then return end
	clock = clock + dt * cfg.speed
	trail[#trail + 1] = root.CFrame
	if #trail > 600 then table.remove(trail, 1) end
	for _, hat in ipairs(table.clone(hats)) do
		if not hat.handle:IsDescendantOf(workspace) then drop(hat) end
	end
	mine = 0
	local pattern = PATTERNS[cfg.on and cfg.pattern or "Worn"]
	for i, hat in ipairs(hats) do
		local part = hat.handle
		local goal = pattern(i, #hats, clock, root, hat)
		if cfg.spin and cfg.on and cfg.pattern ~= "Worn" then goal = goal * CFrame.Angles(0, clock * 2, 0) end
		-- a tiny wobble keeps the physics awake, so the position keeps being sent
		goal = goal + Vector3.new(0, math.sin(clock * 40 + i) * 0.01, 0)
		local move = (goal.Position - (hat.last or goal.Position)) / math.max(dt, 1 / 240)
		hat.last = goal.Position
		part.CFrame = goal
		part.AssemblyLinearVelocity = move.Magnitude > 60 and move.Unit * 60 or move
		part.AssemblyAngularVelocity = Vector3.zero
		if not isnetworkowner or isnetworkowner(part) then mine = mine + 1 end
	end
end

---------------------------------------------------------------- menu
local shared = {}
UI:Splash("Loading hats")
local Window = UI:Window({
	Title = "Just a baseplate", Subtitle = "Just a baseplate", Height = 440, Key = Enum.KeyCode.RightShift,
	OnClose = function()
		for _, c in ipairs(conns) do c:Disconnect() end
		if shared.OnClose then shared.OnClose() end
	end,
})
local Hats = Window:Tab("Hats", "home", "Make your hats fly")
local stats = Hats:Stats({ "Hats", "Under your control" })
Hats:Section("Hats", "Put hats on with -gh in chat, then switch this on. To wear them normally again, reset your character.")
local toggle = Hats:Toggle({ Name = "Float hats", Info = "Takes every hat you're wearing", Default = false, Callback = function(v) cfg.on = v takeAll() end })
Hats:Dropdown({ Name = "Pattern", Options = NAMES, Default = cfg.pattern, Flag = "Pattern", Callback = function(v) cfg.pattern = v or "Ring" end })
Hats:Toggle({ Name = "Spin each hat", Default = true, Flag = "Spin", Callback = function(v) cfg.spin = v end })
Hats:Section("Movement")
Hats:Slider({ Name = "Speed", Min = 0, Max = 6, Step = 0.1, Default = cfg.speed, Flag = "Speed", Callback = function(n) cfg.speed = n end })
Hats:Slider({ Name = "Size", Info = "How far out they go", Min = 2, Max = 15, Step = 0.5, Default = cfg.radius, Flag = "Radius", Callback = function(n) cfg.radius = n end })
Hats:Slider({ Name = "Height", Min = -2, Max = 10, Step = 0.5, Default = cfg.height, Flag = "Height", Callback = function(n) cfg.height = n end })
Hats:Section("Keys")
Hats:Keybind({ Name = "Float hats", Default = Enum.KeyCode.G, Flag = "Key", Callback = function() toggle:Set(not toggle:Get()) end })
Hats:Button({ Name = "Save settings", Callback = function()
	local ok, err = Window:Save()
	UI:Notify({ Title = ok and "Settings saved" or "Couldn't save", Text = not ok and tostring(err) or nil })
end })

local function watch(char)
	table.clear(hats)
	table.clear(trail)
	conns[#conns + 1] = char.ChildAdded:Connect(function(child) if cfg.on then task.spawn(take, child) end end)
	takeAll()
end
if me.Character then watch(me.Character) end
conns[#conns + 1] = me.CharacterAdded:Connect(watch)
conns[#conns + 1] = RunService.Heartbeat:Connect(function(dt)
	step(dt)
	local worn = 0
	for _, a in ipairs(me.Character and me.Character:GetChildren() or {}) do if a:IsA("Accessory") then worn = worn + 1 end end
	stats:Set("Hats", worn)
	stats:Set("Under your control", #hats > 0 and mine .. " of " .. #hats or "-")
end)
-- the anti fling lives in its own file and adds its tab to this window
local env = getgenv and getgenv() or _G
shared.Window, env.Port0Shared = Window, shared
local ok, err = pcall(function()
	-- Port0 anti tool fling: throws away any item another player forces into your hand, and puts you back if it moved you.
-- How the attack works: they delete their own Humanoid so the item they hold counts as dropped, then touch you with it.
-- The game puts it in your hand while it's still stuck to theirs, so they drag you around.
local env = getgenv and getgenv() or _G
if env.Port0AntiFling then pcall(env.Port0AntiFling) end -- running it again replaces the old one
local UI = UI

local Players, RunService = game:GetService("Players"), game:GetService("RunService")
local me = Players.LocalPlayer
local cfg = { block = true, fling = true, strict = false }
local conns, charConns = {}, {}
local mine, foreign = {}, {} -- [tool] = true / name of whoever held it last
local handled = {}
local blocked, lastFrom, lastNote = 0, "-", 0
local guardUntil, history, softened = 0, {}, {}
local onBlocked

local function on(list, signal, fn) list[#list + 1] = signal:Connect(fn) end
local function rootOf(char) return char and char:FindFirstChild("HumanoidRootPart") end

---------------------------------------------------------------- whose item is it
local function seen(tool)
	local holder = tool.Parent
	if not holder or holder == me.Character then return end
	if holder == workspace and mine[tool] then return end -- I dropped my own item
	local plr = Players:GetPlayerFromCharacter(holder)
	mine[tool] = nil
	foreign[tool] = plr and plr.Name or foreign[tool] or "the floor"
end

-- true when the item is still attached to someone else's body
local function stuckToOther(tool)
	for _, part in ipairs(tool:GetDescendants()) do
		if part:IsA("BasePart") then
			for _, joint in ipairs(part:GetJoints()) do
				if joint:IsA("JointInstance") or joint:IsA("WeldConstraint") then
					for _, p in ipairs({ joint.Part0, joint.Part1 }) do
						if not p:IsDescendantOf(tool) and not p:IsDescendantOf(me.Character) then return true end
					end
				end
			end
		end
	end
	return false
end

local function forced(tool)
	if mine[tool] then return false end
	return foreign[tool] ~= nil or cfg.strict or stuckToOther(tool)
end

---------------------------------------------------------------- getting rid of it
local function cut(tool) -- let go right now
	for _, part in ipairs(tool:GetDescendants()) do
		if part:IsA("BasePart") then
			part.CanCollide, part.CanTouch = false, false
			for _, joint in ipairs(part:GetJoints()) do pcall(joint.Destroy, joint) end
		end
	end
end

local function block(tool)
	if handled[tool] then cut(tool) return end
	handled[tool] = true
	guardUntil = os.clock() + 1.2
	cut(tool)
	blocked, lastFrom = blocked + 1, foreign[tool] or "unknown"
	-- changing a parent isn't allowed inside the event that reported it, so finish a moment later
	task.defer(function()
		local hum = me.Character and me.Character:FindFirstChildOfClass("Humanoid")
		if hum and tool.Parent == me.Character then pcall(hum.UnequipTools, hum) end
		cut(tool)
		pcall(tool.Destroy, tool)
	end)
	if onBlocked then task.spawn(onBlocked, tool.Name, lastFrom) end
end

local function arrived(tool)
	if not tool:IsA("Tool") then return end
	if cfg.block and forced(tool) then block(tool) elseif not foreign[tool] then mine[tool] = true end
end

---------------------------------------------------------------- staying where you were
local function sane(root)
	local v = root.AssemblyLinearVelocity
	return v.Magnitude < 150 and root.AssemblyAngularVelocity.Magnitude < 60 and root.Position.Y > workspace.FallenPartsDestroyHeight + 40
end
local function launched(root) -- falling doesn't count
	local v = root.AssemblyLinearVelocity
	return Vector3.new(v.X, math.max(v.Y, 0), v.Z).Magnitude > 400 or root.AssemblyAngularVelocity.Magnitude > 120
end
local function hold(root)
	local spot = history[1] and history[1].cf
	if not spot then return end
	if (root.Position - spot.Position).Magnitude > 12 or not sane(root) then
		root.CFrame = spot
		root.AssemblyLinearVelocity, root.AssemblyAngularVelocity = Vector3.zero, Vector3.zero
	end
end

local function guard()
	local char = me.Character
	local root = rootOf(char)
	if not root then return end
	local now = os.clock()
	if cfg.block then
		for _, tool in ipairs(char:GetChildren()) do
			if tool:IsA("Tool") and forced(tool) then block(tool) end
		end
	end
	if cfg.block and now < guardUntil then return hold(root) end
	if cfg.fling and launched(root) then return hold(root) end
	if sane(root) then
		history[#history + 1] = { t = now, cf = root.CFrame }
		while #history > 1 and now - history[2].t > 0.2 do table.remove(history, 1) end
	end
end

---------------------------------------------------------------- other players can't bump you
local solid, nextScan = {}, 0
local function soften()
	if not cfg.fling then return end
	if os.clock() > nextScan then
		nextScan = os.clock() + 0.5
		solid = {}
		for _, plr in ipairs(Players:GetPlayers()) do
			if plr ~= me and plr.Character then
				for _, part in ipairs(plr.Character:GetDescendants()) do
					if part:IsA("BasePart") then solid[#solid + 1] = part end
				end
			end
		end
	end
	for _, part in ipairs(solid) do
		if part.CanCollide then softened[part] = true part.CanCollide = false end
	end
end
local function harden()
	for part in pairs(softened) do if part.Parent then part.CanCollide = true end end
	softened = {}
end

local function clear(list) for _, c in ipairs(list) do c:Disconnect() end table.clear(list) end
local function watch(char)
	clear(charConns)
	history = {}
	guardUntil = 0
	local bag = me:WaitForChild("Backpack", 10)
	if me.Character ~= char or not bag then return end
	for _, tool in ipairs(bag:GetChildren()) do if not foreign[tool] then mine[tool] = true end end
	on(charConns, bag.ChildAdded, arrived)
	on(charConns, char.ChildAdded, arrived)
	-- the grip can show up after the item, so cut that too
	on(charConns, char.DescendantAdded, function(d)
		if not cfg.block or d.Name ~= "RightGrip" or not d:IsA("JointInstance") then return end
		local tool = d.Part1 and d.Part1:FindFirstAncestorOfClass("Tool")
		if tool and forced(tool) then block(tool) task.defer(function() pcall(d.Destroy, d) end) end
	end)
	for _, tool in ipairs(char:GetChildren()) do arrived(tool) end
end

---------------------------------------------------------------- menu
local menuOpen, stopped = true, false
local function toast(title, body)
	pcall(function() game:GetService("StarterGui"):SetCore("SendNotification", { Title = title, Text = body, Duration = 5 }) end)
end
local function stop()
	stopped = true
	env.Port0AntiFling = nil
	clear(conns)
	clear(charConns)
	harden()
end
local function closed()
	menuOpen = false
	if not stopped then toast("Still protecting you", "Run it again to open the menu.") end
end
local shared = env.Port0Shared -- set when this runs as a tab inside another Port0 menu
local Window = shared and shared.Window or UI:Window({ Title = "Anti fling", Subtitle = "Just a baseplate", Height = 400, Key = Enum.KeyCode.RightShift, OnClose = closed })
if shared then shared.OnClose = closed end
local before = #Window._toggles
local Tab = Window:Tab("Protect", "eye", "Stops people flinging you")
local stats = Tab:Stats({ "Items blocked", "Last one from" })
Tab:Section("Protection", "Keeps working after you close this menu. To turn it off, switch these off.")
Tab:Toggle({ Name = "Block forced items", Info = "Throws away items other players put in your hand", Default = true, Callback = function(v) cfg.block = v end })
Tab:Toggle({ Name = "Anti fling", Info = "Players go through you, and launches get cancelled", Default = true, Callback = function(v) cfg.fling = v if not v then harden() end end })
Tab:Toggle({ Name = "Strict", Info = "Only allows items you equip from your backpack", Default = false, Callback = function(v) cfg.strict = v end })
for i = #Window._toggles, before + 1, -1 do table.remove(Window._toggles, i) end -- closing a menu normally switches everything off; this one has to stay on
env.Port0AntiFling = stop
onBlocked = function(name, from)
	stats:Set("Items blocked", blocked)
	stats:Set("Last one from", from)
	if os.clock() - lastNote < 3 then return end
	lastNote = os.clock()
	if menuOpen then UI:Notify({ Title = "Blocked " .. name, Text = "From " .. from }) else toast("Blocked " .. name, "From " .. from) end
end

for _, d in ipairs(workspace:GetDescendants()) do if d:IsA("Tool") then seen(d) end end
on(conns, workspace.DescendantAdded, function(d) if d:IsA("Tool") then seen(d) end end)
on(conns, me.CharacterAdded, watch)
on(conns, RunService.Heartbeat, guard)
on(conns, RunService.Stepped, function() soften() guard() end)
if me.Character then task.spawn(watch, me.Character) end
task.spawn(function() -- forget items that no longer exist
	while conns[1] do
		task.wait(15)
		for _, list in ipairs({ mine, foreign, handled }) do
			for tool in pairs(list) do if not tool:IsDescendantOf(game) then list[tool] = nil end end
		end
	end
end)
stats:Set("Items blocked", 0)
stats:Set("Last one from", "-")
if not shared then UI:Notify({ Title = "Anti fling is on", Text = "Forced items get thrown away. RightShift hides the menu." }) end

end)
env.Port0Shared = nil
if not ok then warn("[Port0] anti fling: " .. tostring(err)) end
Window:Load()
UI:Notify({ Title = "Hats are ready", Text = "Put some on with -gh, then press G." })
