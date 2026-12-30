-- Port0 loader: finds the game you're in, asks for a key, then starts the right script.
-- scriptnow's server checks the key. To support another game, add its GameId and script id to GAMES.
local GAMES = {
	[10769829894] = { Name = "Ragdoll Beasts", Script = "5xe7vjrgo32wk0mg" },
}
local UI = (function()
	for _, url in ipairs({ "https://port0-loader.onrender.com/ui.lua", "https://loader.port0.org/ui.lua" }) do
		local ok, ui = pcall(function() return loadstring(game:HttpGet(url))() end)
		if ok and ui then return ui end
	end
	error("Port0 couldn't load its menu. Try again in a minute.", 0)
end)()
local place = GAMES[game.GameId]
local names = {}
for _, g in pairs(GAMES) do names[#names + 1] = g.Name end
table.sort(names)
local title = place and place.Name
if not title then
	local ok, info = pcall(function() return game:GetService("MarketplaceService"):GetProductInfo(game.PlaceId) end)
	title = ok and info.Name or "This game"
end
local api = loadstring(game:HttpGet("https://scriptnow.net/s/sdk"))()
api.script_id = place and place.Script or ""
local key = UI:KeyScreen({
	Game = { Name = title, Supported = place ~= nil },
	Supported = table.concat(names, ", "),
	File = "Port0/key.txt",
	OldFile = "Slate/ragdoll-beasts.key",
	Link = "https://get.port0.org",
	Mouse = true,
	Check = function(key)
		local r = api.check_key(key)
		if r.code == "KEY_VALID" then return true, "Key accepted. Time left: " .. api.time_text() end
		return false, r.message
	end,
})
if not key then UI:Destroy() return end
script_key = key
if getgenv then getgenv().script_key = key end
api.load_script()
