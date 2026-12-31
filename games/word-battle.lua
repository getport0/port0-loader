-- Port0 word helper for Word Battle: on your turn it shows words that fit. Click one to have it typed, or switch on Auto type.
-- It listens to the match events the game already sends you. Typing goes through the game's own text box and Send button.
local env = getgenv and getgenv() or _G
-- Round memory: every word played at every table, kept until that match ends. It runs quietly on its own,
-- so closing or restarting the card in the middle of a match forgets nothing.
local memo = env.Port0RoundMemory
if not memo then
	memo = { used = {}, typing = {} }
	env.Port0RoundMemory = memo
	function memo.of(t)
		memo.used[t] = memo.used[t] or {}
		return memo.used[t]
	end
	function memo.keep(t, word)
		word = type(word) == "string" and word:lower() or ""
		if t and word ~= "" and not word:find("#") then memo.of(t)[word] = true end
	end
	function memo.note(name, d)
		if type(d) ~= "table" or not d.t then return end
		local who = d.t .. "/" .. tostring(d.u)
		if name == "MatchStart" or name == "MatchEnd" then
			memo.used[d.t] = nil
		elseif name == "Typing" then
			memo.typing[who] = d.text
		elseif name == "TurnStart" then
			memo.keep(d.t, d.last)
			memo.typing[who] = nil
		elseif name == "WordOk" or name == "Strike" and d.reason ~= "letter" then
			memo.keep(d.t, d.word)
			-- the game censors some words as ####, but what they typed just before can still be read
			local typed = memo.typing[who]
			if tostring(d.word):find("#") and type(typed) == "string" and #typed == (d.len or #d.word) then memo.keep(d.t, typed) end
		end
	end
	memo.conn = game:GetService("ReplicatedStorage"):WaitForChild("Remotes"):WaitForChild("Game").OnClientEvent:Connect(function(name, d) pcall(memo.note, name, d) end)
end
if env.Port0Words then -- running it again replaces the old one
	pcall(function()
		for t, m in pairs(env.Port0Words.matches) do for word in pairs(m.used or {}) do memo.keep(t, word) end end
	end)
	pcall(env.Port0Words.stop)
end
local UI = (function()
	for _, url in ipairs({ "https://port0-loader.onrender.com/ui.lua", "https://loader.port0.org/ui.lua" }) do
		local ok, ui = pcall(function() return loadstring(game:HttpGet(url))() end)
		if ok and ui then return ui end
	end
	error("Port0 couldn't load its menu. Try again in a minute.", 0)
end)()

local Players, RunService, UIS, Http = game:GetService("Players"), game:GetService("RunService"), game:GetService("UserInputService"), game:GetService("HttpService")
local me, Theme = Players.LocalPlayer, UI.Theme
local LIST, SAVE = "Port0/word-battle-words.txt", "Port0/word-battle.json"
local ROWS, MODES = 8, { "Easy", "Short", "Long", "Tricky" }
local SPEEDS, NEXT = { Slow = 5, Normal = 9, Fast = 16 }, { Slow = "Normal", Normal = "Fast", Fast = "Slow" } -- letters a second
local conns = {}

---------------------------------------------------------------- words
-- first line of the file: common words, most common first. second line: every other valid word, shortest first
if not isfile(LIST) then
	local ok, list = pcall(function() return game:HttpGet("https://port0-loader.onrender.com/games/words.txt") end)
	if not ok or #list < 1e6 then UI:Notify({ Title = "Couldn't get the word list", Text = "Try again in a minute." }) return end
	if not isfolder("Port0") then makefolder("Port0") end
	writefile(LIST, list)
end
local common, rare, known, starts = {}, {}, {}, {}
local memory = { bad = {}, extra = {}, mode = "Easy", speed = "Normal" } -- what the game taught us: words it refused, words it took that weren't in the list
pcall(function()
	local saved = Http:JSONDecode(readfile(SAVE))
	for k in pairs(memory) do if type(saved[k]) == type(memory[k]) then memory[k] = saved[k] end end
end)
local function add(bucket, word)
	local first = word:sub(1, 1)
	bucket[first] = bucket[first] or {}
	table.insert(bucket[first], word)
	known[word] = true
end
do
	local lines, n = readfile(LIST):split("\n"), 0
	for i, bucket in ipairs({ common, rare }) do
		for word in (lines[i] or ""):gmatch("%l+") do
			add(bucket, word)
			if i == 1 then
				for len = 1, 2 do local s = word:sub(1, len) starts[s] = (starts[s] or 0) + 1 end
			end
			n = n + 1
			if n % 20000 == 0 then task.wait() end
		end
	end
	for word in pairs(memory.extra) do if not known[word] then add(common, word) end end
end

local dirty = false
local function learn(kind, word)
	if type(word) ~= "string" or not word:match("^%l%l+$") or #word > 15 then return end -- censored or not plain letters
	if kind == "bad" and known[word] and not memory.bad[word] then
		memory.bad[word] = true
		dirty = true
	elseif kind == "ok" then
		if memory.bad[word] then memory.bad[word] = nil dirty = true end
		if not known[word] then memory.extra[word] = true add(common, word) dirty = true end
	end
end
local function save() pcall(function() writefile(SAVE, Http:JSONEncode(memory)) end) dirty = false end

-- how hard the next player has it after this word: fewer words to choose from = harder
local ends = {}
local function escape(word)
	local tail = word:sub(-2)
	local n = ends[tail]
	if not n then n = (starts[tail:sub(-1)] or 0) + (starts[tail] or 0) ends[tail] = n end
	return n
end
local SCORE = { -- lowest first; equal scores keep the list's order (common words first)
	Short = function(word) return #word end,
	Long = function(word) return -#word end,
	Tricky = escape,
}
local function suggest(prefixes, used, mode)
	local out, seen, score = {}, {}, SCORE[mode]
	for _, bucket in ipairs({ common, rare }) do
		local best, scores, room = {}, {}, ROWS - #out -- keeps only the few best words instead of sorting thousands
		for _, prefix in ipairs(prefixes) do
			local size = #prefix
			for _, word in ipairs(bucket[prefix:sub(1, 1)] or {}) do
				if #best >= room and not score then break end
				local long = #word
				if long > size and (size == 1 or word:sub(1, size) == prefix) and (long > 2 or mode == "Short") and (long <= 8 or mode ~= "Tricky") then
					local value = score and score(word) or 0
					if (#best < room or value < scores[#best]) and not seen[word] and not used[word] and not memory.bad[word] then
						local at = #best + 1
						while at > 1 and value < scores[at - 1] do at = at - 1 end
						table.insert(best, at, word)
						table.insert(scores, at, value)
						if #best > room then seen[table.remove(best)] = nil table.remove(scores) end
						seen[word] = true
					end
				end
			end
		end
		for _, word in ipairs(best) do out[#out + 1] = word end
		if #out >= ROWS then break end
	end
	return out
end

---------------------------------------------------------------- the card
local function new(class, props, parent)
	local obj = Instance.new(class)
	if obj:IsA("GuiObject") then obj.BorderSizePixel = 0 end
	for k, v in pairs(props) do obj[k] = v end
	obj.Parent = parent
	return obj
end
local function round(obj, px) new("UICorner", { CornerRadius = UDim.new(0, px) }, obj) return obj end
local function edge(obj) new("UIStroke", { Color = Theme.Line, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, obj) return obj end
local offset, LEFT = UDim2.fromOffset, Enum.TextXAlignment.Left
local HEAD, BOLD, BODY = Enum.Font.MontserratBold, Enum.Font.BuilderSansBold, Enum.Font.BuilderSansMedium
local function text(parent, content, props)
	local base = { BackgroundTransparency = 1, Font = BODY, Text = content, TextColor3 = Theme.Text, TextSize = 16, TextTruncate = Enum.TextTruncate.AtEnd, TextXAlignment = LEFT }
	for k, v in pairs(props) do base[k] = v end
	return new("TextLabel", base, parent)
end

local W, TOP, ROW = 264, 132, 30
local screen = new("ScreenGui", { DisplayOrder = 40, Name = "Port0Words", ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling }, nil)
if not pcall(function() screen.Parent = gethui and gethui() or game:GetService("CoreGui") end) then screen.Parent = me:WaitForChild("PlayerGui") end
local card = edge(round(new("Frame", { Active = true, BackgroundColor3 = Theme.Back, Name = "Card", Position = offset(156, 190), Size = offset(W, TOP + ROWS * ROW + 80) }, screen), 16))
UI:Mark(card, 22, { Position = offset(16, 15) })
text(card, "Word helper", { Font = HEAD, Position = offset(46, 14), Size = offset(150, 24), TextSize = 16 })
local close = new("TextButton", { AnchorPoint = Vector2.new(1, 0), AutoButtonColor = false, BackgroundTransparency = 1, Position = UDim2.new(1, -8, 0, 10), Size = offset(32, 32), Text = "" }, card)
new("ImageLabel", { AnchorPoint = Vector2.new(0.5, 0.5), BackgroundTransparency = 1, Image = "rbxassetid://" .. UI.Icons.x, ImageColor3 = Theme.Dim, Position = UDim2.fromScale(0.5, 0.5), Size = offset(16, 16) }, close)
local big = text(card, "-", { Font = HEAD, Position = offset(16, 46), Size = offset(150, 34), TextSize = 28 })
local clock = text(card, "", { AnchorPoint = Vector2.new(1, 0), Font = HEAD, Position = UDim2.new(1, -16, 0, 46), Size = offset(70, 34), TextSize = 22, TextXAlignment = Enum.TextXAlignment.Right })
local tabs = {}
for i, mode in ipairs(MODES) do
	local b = round(new("TextButton", { AutoButtonColor = false, Font = BOLD, Position = offset(12 + (i - 1) * 60.5, 90), Size = offset(57, 28), Text = mode, TextSize = 14 }, card), 8)
	tabs[mode] = b
end
local rows = {}
for i = 1, ROWS do
	local row = round(new("TextButton", { AutoButtonColor = false, BackgroundColor3 = Theme.Row, Position = offset(12, TOP - 6 + (i - 1) * ROW), Size = offset(W - 24, ROW - 3), Text = "", Visible = false }, card), 7)
	rows[i] = {
		row = row,
		word = text(row, "", { Font = BOLD, Position = offset(10, 0), RichText = true, Size = UDim2.new(1, -44, 1, 0), TextSize = 17 }),
		len = text(row, "", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 0), Size = UDim2.new(0, 28, 1, 0), TextColor3 = Theme.Dim, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Right }),
	}
end
local empty = text(card, "", { Position = offset(16, TOP), Size = offset(W - 32, 90), TextColor3 = Theme.Dim, TextTruncate = Enum.TextTruncate.None, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top })
local autoButton = round(new("TextButton", { AutoButtonColor = false, Font = BOLD, Position = offset(12, TOP + ROWS * ROW), Size = offset(138, 32), TextSize = 15 }, card), 8)
local speedButton = round(new("TextButton", { AutoButtonColor = false, BackgroundColor3 = Theme.Row, Font = BOLD, Position = offset(156, TOP + ROWS * ROW), Size = offset(W - 168, 32), TextColor3 = Theme.Text, TextSize = 14 }, card), 8)
local foot = text(card, "", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 16, 1, -10), Size = offset(W - 32, 20), TextColor3 = Theme.Dim, TextSize = 14 })

---------------------------------------------------------------- the match
local matches, mine = {}, nil -- matches[table] = { letters, active, deadline }; mine = the table I sit at
local pick, typed = nil, ""
local auto, sent = false, nil -- sent = the last word the typer sent
local score = { words = 0, longest = "", missed = 0, games = 0 } -- since you opened it
local io = {} -- io.box = the game's text box, io.send() presses the game's Send button
local play
local function match(t)
	matches[t] = matches[t] or {}
	return matches[t]
end
local function hex(c) return "#" .. c:ToHex() end
local function draw()
	local m = mine and matches[mine]
	local myTurn = m and m.active == me.UserId and m.letters ~= nil
	for mode, b in pairs(tabs) do
		b.BackgroundColor3, b.TextColor3 = mode == memory.mode and Theme.Accent or Theme.Row, mode == memory.mode and Theme.Back or Theme.Dim
	end
	autoButton.Text = auto and "Auto type: on" or "Auto type: off"
	autoButton.BackgroundColor3, autoButton.TextColor3 = auto and Theme.Good or Theme.Row, auto and Theme.Back or Theme.Text
	speedButton.Text = memory.speed
	foot.Text = score.words + score.games == 0 and "RightShift hides this" or ("%d words   %d missed   longest %d"):format(score.words, score.missed, #score.longest)
	big.Text = myTurn and table.concat(m.letters, " / "):upper() or pick and pick.letter:upper() or "-"
	local words, start = {}, ""
	if myTurn then
		local prefixes = m.letters
		for _, p in ipairs(m.letters) do if #typed > #p and typed:sub(1, #p) == p then prefixes = { typed } end end
		words, start = suggest(prefixes, memo.of(mine), memory.mode), prefixes[1]
	end
	for i, r in ipairs(rows) do
		local word = words[i]
		r.row.Visible, r.pick = word ~= nil, word
		if word then
			local cut = word:sub(1, #start) == start and #start or 0
			r.word.Text = ('<font color="%s">%s</font>%s'):format(hex(Theme.Dim), word:sub(1, cut), word:sub(cut + 1))
			r.len.Text = #word
		end
	end
	if #words > 0 then empty.Text = ""
	elseif myTurn then empty.Text = "No word I know fits that. Delete a letter and look again."
	elseif pick then empty.Text = pick.note
	elseif m then empty.Text = "Wait for your turn. Your words show up here."
	else empty.Text = "Sit at a table. Your words show up here on your turn." end
end

---------------------------------------------------------------- typing
local run = 0
local function myTurn() local m = mine and matches[mine] return m and m.active == me.UserId and m.letters and m or nil end
local function typeWord(word)
	run = run + 1
	local mineRun = run
	local function live() return run == mineRun and myTurn() and io.box and io.box.Parent end
	task.spawn(function()
		local ice = myTurn() and myTurn().ice -- a pet froze you: the box takes no letters until then
		while ice and live() and workspace:GetServerTimeNow() < ice + 0.1 do task.wait(0.05) end
		if not live() then return end
		local at = 0 -- keep the letters that are already right
		local have = io.box.Text:lower()
		while at < #word and have:sub(at + 1, at + 1) == word:sub(at + 1, at + 1) do at = at + 1 end
		if at < #have then io.box.Text = word:sub(1, at) end
		while at < #word do
			task.wait(1 / (SPEEDS[memory.speed] or 9))
			if not live() then return end
			local now = io.box.Text:lower()
			if now == word:sub(1, at) then
				io.box.Text = word:sub(1, at + 1)
				at = at + 1
			else
				return -- you typed something yourself, so it lets you take over
			end
		end
		task.wait(0.15)
		if live() and io.box.Text:lower() == word then sent = word io.send() end
	end)
end
function play(wait)
	run = run + 1
	local mineRun = run
	task.delay(wait, function()
		local m = myTurn()
		if run ~= mineRun or not auto or not m then return end
		local word = suggest(m.letters, memo.of(mine), memory.mode)[1]
		if word then typeWord(word) end
	end)
end

local on = {}
function on.MatchStart(d)
	matches[d.t] = nil
	match(d.t)
	if mine == d.t then mine = nil end
	if table.find(d.players or {}, me.UserId) then mine = d.t end
end
function on.TurnStart(d)
	local m = match(d.t)
	m.active, m.deadline, m.ice = d.u, d.deadline, d.iceUntil
	m.letters = {}
	for i, l in ipairs(d.letters or {}) do m.letters[i] = tostring(l):lower() end
	if #m.letters == 0 then m.letters = nil end
	if d.u == me.UserId then mine = d.t end
	if mine == d.t then pick, typed, sent = nil, "", nil end
	if d.u == me.UserId then play(0.8) end
end
function on.WordOk(d)
	local m = match(d.t)
	local word = tostring(d.word):lower()
	if d.u == me.UserId then
		memo.keep(d.t, sent or typed) -- the game can censor my own word too
		local mineWord = sent or (not d.tagged and word) or typed
		score.words = score.words + 1
		if #mineWord > #score.longest then score.longest = mineWord end
	end
	if not d.tagged then learn("ok", word) end
	m.active, m.letters = nil, nil
end
function on.Strike(d)
	local word = tostring(d.word):lower()
	if d.reason == "notword" then learn("bad", word) end
	if d.u == me.UserId then
		score.missed = score.missed + 1
		if sent then memo.keep(d.t, sent) sent = nil end
		if (d.tries or 1) > 0 then play(0.8) end
	end
end
function on.ChooseStart(d)
	local m = match(d.t)
	m.active, m.letters, m.deadline = nil, nil, d.deadline
	if d.u ~= me.UserId then return end
	mine = d.t
	-- the first pick of a match is played by you, later ones by the next player
	local best, score
	for _, l in ipairs(d.options or {}) do
		local n = (starts[l] or 0) * (d.again and 1 or -1)
		if not score or n < score then best, score = l, n end
	end
	if best then
		pick = { letter = best, note = d.again and "Pick this letter. The next player has to use it, and it's the hardest one here." or "Pick this letter. You start with it, and it's the easiest one here." }
	end
end
function on.LetterChosen(d) if d.t == mine then pick = nil end end
function on.TimeUp(d) local m = d and d.t and matches[d.t] if m then m.active, m.letters = nil, nil end end
on.LifeLost = on.TimeUp
function on.MatchEnd(d)
	if mine == d.t then score.games = score.games + 1 end
	matches[d.t] = nil
	if mine == d.t then mine, pick = nil, nil end
end
function on.MatchExit() if mine then mine, pick = nil, nil end end
local function feed(name, data)
	pcall(memo.note, name, data)
	if not on[name] then return end
	local ok, err = pcall(on[name], data or {})
	if not ok then warn("[Port0] word helper, " .. name .. ": " .. tostring(err)) end
	draw()
end

---------------------------------------------------------------- wiring
local function listen(signal, fn) conns[#conns + 1] = signal:Connect(fn) end
listen(game:GetService("ReplicatedStorage"):WaitForChild("Remotes"):WaitForChild("Game").OnClientEvent, feed)
for mode, b in pairs(tabs) do listen(b.Activated, function() memory.mode = mode dirty = true draw() end) end
listen(autoButton.Activated, function() auto = not auto run = run + 1 if auto then play(0.2) end draw() end)
listen(speedButton.Activated, function() memory.speed = NEXT[memory.speed] or "Normal" dirty = true draw() end)
for _, r in ipairs(rows) do
	listen(r.row.Activated, function() if r.pick then typeWord(r.pick) end end)
	listen(r.row.MouseEnter, function() r.row.BackgroundColor3 = Theme.Hover end)
	listen(r.row.MouseLeave, function() r.row.BackgroundColor3 = Theme.Row end)
end
listen(UIS.InputBegan, function(input) if input.KeyCode == Enum.KeyCode.RightShift then screen.Enabled = not screen.Enabled end end)
local grab, from
listen(card.InputBegan, function(i)
	if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then grab, from = i.Position, card.Position end
end)
listen(UIS.InputChanged, function(i)
	if grab and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
		card.Position = from + offset(i.Position.X - grab.X, i.Position.Y - grab.Y)
	end
end)
listen(UIS.InputEnded, function(i) if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then grab = nil end end)

local nextSave = os.clock() + 20
listen(RunService.Heartbeat, function()
	local m = mine and matches[mine]
	local left = m and m.deadline and (m.active == me.UserId or pick) and m.deadline - workspace:GetServerTimeNow()
	local shown = left and left > 0 and ("%.1f"):format(left) or ""
	if clock.Text ~= shown then clock.Text = shown clock.TextColor3 = left and left < 4 and Theme.Bad or Theme.Text end
	if not (io.box and io.box.Parent) then
		local gui = me:FindFirstChildOfClass("PlayerGui")
		local input = gui and gui:FindFirstChild("MatchHUD") and gui.MatchHUD:FindFirstChild("Input")
		local send = input and input:FindFirstChild("Send") and input.Send:FindFirstChild("Button")
		io.box = input and input:FindFirstChild("BoxBack") and input.BoxBack:FindFirstChild("Word")
		io.send = function() if send then firesignal(send.Activated) end end
	end
	local now = io.box and m and m.active == me.UserId and io.box.Text:lower():gsub("[^%l]", "") or typed
	if now ~= typed then typed = now draw() end
	if dirty and os.clock() > nextSave then nextSave = os.clock() + 20 save() end
end)
local function stop()
	for _, c in ipairs(conns) do c:Disconnect() end
	table.clear(conns)
	run, auto = run + 1, false
	if dirty then save() end
	screen:Destroy()
	UI:Destroy()
	env.Port0Words = nil
end
listen(close.Activated, stop)
env.Port0Words = { stop = stop, feed = feed, suggest = suggest, matches = matches, memory = memory, score = score, io = io, auto = function(v) auto = v run = run + 1 if v then play(0) end draw() end, type = typeWord }
draw()
UI:Notify({ Title = "Word helper is ready", Text = "Click a word to type it, or switch on Auto type." })
