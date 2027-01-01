-- Port0 UI 1.0. UI:Window{Title,Subtitle,Key,OnClose} -> :Tab(name, icon, info) -> elements:
-- Card List Section Label Profile Stats Button Toggle Slider Dropdown Input Keybind Color Chat. Also UI:Notify, :Splash, :KeyScreen, :Popup3D, :Games, :Status.
-- Loops go inside a toggle: Callback = function(on, active) while active() do task.wait() end end
local TweenService, UIS, RunService = game:GetService("TweenService"), game:GetService("UserInputService"), game:GetService("RunService")
local Http, Players = game:GetService("HttpService"), game:GetService("Players")
local LocalPlayer = Players.LocalPlayer
local env = getgenv and getgenv() or _G
for _, name in ipairs({ "__Port0UI", "__Slate" }) do
	if env[name] then pcall(function() env[name]:Destroy() end) end
end

local rgb, offset, scale, V2 = Color3.fromRGB, UDim2.fromOffset, UDim2.fromScale, Vector2.new
local WHITE, CENTER, NONE = Color3.new(1, 1, 1), Vector2.new(0.5, 0.5), UDim2.new()
local BODY, HEAD = Enum.Font.BuilderSansMedium, Enum.Font.MontserratBold
local LEFT, MID, RIGHT = Enum.TextXAlignment.Left, Enum.TextXAlignment.Center, Enum.TextXAlignment.Right
local AUTO = Enum.AutomaticSize.Y
local UI = {
	Version = "1.0.0", Flags = {},
	Theme = {
		Back = rgb(11, 11, 14), Side = rgb(15, 15, 19), Row = rgb(20, 20, 25), Hover = rgb(31, 31, 38), Well = rgb(8, 8, 10), Line = rgb(38, 38, 46),
		Text = rgb(245, 245, 247), Dim = rgb(152, 152, 166), Accent = rgb(250, 250, 250), Good = rgb(74, 222, 128), Bad = rgb(248, 113, 113), Warn = rgb(250, 204, 21), Info = rgb(96, 165, 250),
	},
	Icons = {
		home = 10723407389, eye = 10723346959, users = 10747373426, palette = 10734910430, camera = 10709789686, gamepad = 10723395457,
		settings = 10734950309, key = 10723416652, x = 10747384394, minus = 10734896206, chevron = 10709790948, search = 10734943674,
		bot = 10709782230, send = 10734943902,
	},
}
env.__Port0UI = UI
local Theme = UI.Theme
---------------------------------------------------------------- seasons and themes
-- A season lasts three months and has 10 versions. Raise Version with every release; after 10 comes the next season.
UI.Release = { Season = 1, Version = 1, Of = 10, Name = "First Ride", News = {
	"Autopilot for One Armed Drivers: drives, refuels, repairs",
	"Auto play for Ragdoll Beasts and your base in Steal An Egg",
	"Progress screen for farming while you're away",
	"Themes that change with the time of year",
	"Choose a theme yourself in the Extras tab",
	"Free keys on get.port0.org",
} }
local LOOKS = { -- Accent, then the color behind everything, then what falls in the menu: { shape or letter, colors }
	Classic = { Accent = rgb(250, 250, 250) },
	["New Year"] = { Accent = rgb(255, 224, 138), Back = rgb(13, 11, 8), Fall = { "square", { rgb(255, 214, 102), rgb(255, 255, 255), rgb(190, 150, 255) } } },
	Winter = { Accent = rgb(196, 226, 255), Back = rgb(9, 12, 17), Fall = { "round", { rgb(255, 255, 255), rgb(200, 226, 255) } } },
	Valentine = { Accent = rgb(255, 190, 212), Back = rgb(17, 9, 13), Fall = { "♥", { rgb(255, 120, 160), rgb(255, 180, 205) } } },
	Spring = { Accent = rgb(196, 240, 190), Back = rgb(9, 14, 11), Fall = { "round", { rgb(255, 190, 215), rgb(255, 225, 235) } } },
	Easter = { Accent = rgb(226, 206, 255), Back = rgb(13, 11, 17), Fall = { "egg", { rgb(255, 205, 225), rgb(190, 225, 255), rgb(255, 240, 170), rgb(200, 240, 200) } } },
	Summer = { Accent = rgb(255, 236, 150), Back = rgb(8, 13, 16), Fall = { "round", { rgb(255, 226, 120), rgb(130, 220, 240) } } },
	Autumn = { Accent = rgb(255, 208, 160), Back = rgb(15, 11, 8), Fall = { "square", { rgb(232, 130, 52), rgb(196, 84, 40), rgb(238, 178, 70) } } },
	Halloween = { Accent = rgb(255, 184, 108), Back = rgb(13, 9, 17), Fall = { "round", { rgb(255, 130, 30), rgb(150, 90, 220) } } },
	Christmas = { Accent = rgb(255, 214, 214), Back = rgb(8, 14, 11), Fall = { "round", { rgb(255, 255, 255), rgb(236, 70, 70), rgb(90, 200, 120) } } },
}
UI.Looks = { "By date", "Classic", "New Year", "Winter", "Valentine", "Spring", "Easter", "Summer", "Autumn", "Halloween", "Christmas" }
local function easter(y) -- day of the year Easter Sunday falls on, as month and day
	local a, b, c = y % 19, y // 100, y % 100
	local h = (19 * a + b - b // 4 - (b - (b + 8) // 25 + 1) // 3 + 15) % 30
	local l = (32 + 2 * (b % 4) + 2 * (c // 4) - h - c % 4) % 7
	local m = (a + 11 * h + 22 * l) // 451
	return (h + l - 7 * m + 114) // 31, (h + l - 7 * m + 114) % 31 + 1
end
function UI.LookFor(y, m, d)
	local day = m * 100 + d
	local em, ed = easter(y)
	local gap = (os.time({ year = y, month = m, day = d, hour = 12 }) - os.time({ year = y, month = em, day = ed, hour = 12 })) / 86400
	if day >= 1230 or day <= 106 then return "New Year" end
	if day >= 1201 then return "Christmas" end
	if day >= 1015 and day <= 1031 or day >= 1101 and day <= 1102 then return "Halloween" end
	if day >= 207 and day <= 215 then return "Valentine" end
	if gap >= -10 and gap <= 1.5 then return "Easter" end
	return m <= 2 and "Winter" or m <= 5 and "Spring" or m <= 8 and "Summer" or "Autumn"
end
do
	local ok, saved = pcall(function() return isfile("Port0/theme.txt") and readfile("Port0/theme.txt") end)
	local now = os.date("*t")
	UI.LookPick = ok and saved and LOOKS[saved] and saved or "By date"
	UI.Look = UI.LookPick ~= "By date" and UI.LookPick or UI.LookFor(now.year, now.month, now.day)
	local look = LOOKS[UI.Look]
	Theme.Accent = look.Accent
	if look.Back then -- the whole menu leans a little toward the theme's color
		local base = Theme.Back
		for _, k in ipairs({ "Side", "Row", "Hover", "Line" }) do
			local c = Theme[k]
			Theme[k] = Color3.new(math.clamp(c.R + look.Back.R - base.R, 0, 1), math.clamp(c.G + look.Back.G - base.G, 0, 1), math.clamp(c.B + look.Back.B - base.B, 0, 1))
		end
		Theme.Back = look.Back
	end
end
local connections, windows, destroyed = {}, {}, false

local function new(class, props, parent)
	local obj = Instance.new(class)
	if obj:IsA("GuiObject") then obj.BorderSizePixel = 0 end
	for k, v in pairs(props) do obj[k] = v end
	obj.Parent = parent
	return obj
end
local function merge(base, extra) for k, v in pairs(extra or {}) do base[k] = v end return base end
local function round(obj, px) new("UICorner", { CornerRadius = px == 1 and UDim.new(1, 0) or UDim.new(0, px) }, obj) return obj end
local function edge(obj, color) return new("UIStroke", { Color = color or Theme.Line, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, obj) end
local function pad(obj, l, t, r, b)
	new("UIPadding", { PaddingLeft = UDim.new(0, l), PaddingTop = UDim.new(0, t), PaddingRight = UDim.new(0, r), PaddingBottom = UDim.new(0, b) }, obj)
end
local function stack(obj, gap, across)
	return new("UIListLayout", {
		FillDirection = across and Enum.FillDirection.Horizontal or Enum.FillDirection.Vertical, Padding = UDim.new(0, gap),
		SortOrder = Enum.SortOrder.LayoutOrder, VerticalAlignment = across and Enum.VerticalAlignment.Center or Enum.VerticalAlignment.Top,
	}, obj)
end
local function tween(obj, t, props, style)
	TweenService:Create(obj, TweenInfo.new(t, Enum.EasingStyle[style or "Quint"], Enum.EasingDirection.Out), props):Play()
end
local function on(signal, fn) local c = signal:Connect(fn) connections[#connections + 1] = c return c end
local function fire(fn, ...)
	if not fn then return end
	local args = table.pack(...)
	task.spawn(function()
		local ok, err = pcall(fn, table.unpack(args, 1, args.n))
		if not ok then warn("[Port0] callback error: " .. tostring(err)) end
	end)
end
local function frame(parent, props) return new("Frame", merge({ BackgroundTransparency = props.BackgroundColor3 and 0 or 1 }, props), parent) end
local function text(parent, content, props)
	return new("TextLabel", merge({
		BackgroundTransparency = 1, Font = BODY, Text = content, TextColor3 = Theme.Text, TextSize = 16, TextXAlignment = LEFT, TextTruncate = Enum.TextTruncate.AtEnd,
	}, props), parent)
end
local function soft(obj) -- a card that is a touch lighter at the top
	new("UIGradient", { Color = ColorSequence.new(WHITE, rgb(214, 214, 222)), Rotation = 90 }, obj)
	return obj
end
local function tone(name) return name == "good" and Theme.Good or name == "bad" and Theme.Bad or name == "warn" and Theme.Warn or name == "info" and Theme.Info or name == "dim" and Theme.Dim or nil end
local function wrapped(parent, content, props)
	return text(parent, content, merge({ AutomaticSize = AUTO, Size = UDim2.new(1, 0, 0, 0), TextTruncate = Enum.TextTruncate.None, TextWrapped = true }, props))
end
local function button(parent, props)
	return new("TextButton", merge({
		AutoButtonColor = false, BackgroundTransparency = props.BackgroundColor3 and 0 or 1, Font = BODY, Text = "", TextColor3 = Theme.Text, TextSize = 16,
	}, props), parent)
end
local function icon(parent, name, px, props)
	return new("ImageLabel", merge({ BackgroundTransparency = 1, Image = "rbxassetid://" .. (UI.Icons[name] or 0), ImageColor3 = Theme.Dim, Size = offset(px, px) }, props), parent)
end
local function field(parent, props)
	local box = round(new("TextBox", merge({
		BackgroundColor3 = Theme.Well, ClearTextOnFocus = false, ClipsDescendants = true, Font = BODY, PlaceholderColor3 = Theme.Dim, Text = "", TextColor3 = Theme.Text, TextSize = 15,
	}, props), parent), 9)
	local line = edge(box)
	box.Focused:Connect(function() tween(line, 0.2, { Color = Theme.Accent }) end)
	box.FocusLost:Connect(function() tween(line, 0.2, { Color = Theme.Line }) end)
	return box
end
local function avatar(parent, px, props)
	return round(new("ImageLabel", merge({
		BackgroundColor3 = Theme.Hover, Size = offset(px, px), Image = "rbxthumb://type=AvatarHeadShot&id=" .. LocalPlayer.UserId .. "&w=150&h=150",
	}, props), parent), 1)
end
local function isPress(input) return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch end
local function press(hit, area) -- shrink slightly while held
	local zoom = new("UIScale", {}, area)
	hit.InputBegan:Connect(function(i) if isPress(i) then tween(zoom, 0.12, { Scale = 0.97 }, "Quad") end end)
	hit.InputEnded:Connect(function(i) if isPress(i) then tween(zoom, 0.3, { Scale = 1 }, "Back") end end)
	hit.MouseLeave:Connect(function() tween(zoom, 0.3, { Scale = 1 }, "Back") end)
end
local dragMove, dragEnd
local function draggable(handle, onStart, onMove, onEnd)
	handle.InputBegan:Connect(function(input)
		if not isPress(input) then return end
		if onStart then onStart(input.Position) end
		dragMove, dragEnd = onMove, onEnd
		onMove(input.Position)
	end)
end
on(UIS.InputChanged, function(input)
	local t = input.UserInputType
	if dragMove and (t == Enum.UserInputType.MouseMovement or t == Enum.UserInputType.Touch) then dragMove(input.Position) end
end)
on(UIS.InputEnded, function(input)
	if not dragMove or not isPress(input) then return end
	local done = dragEnd
	dragMove, dragEnd = nil, nil
	if done then done() end
end)

local Screen = new("ScreenGui", { Name = "Port0", ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 50 }, nil)
if not pcall(function() Screen.Parent = gethui and gethui() or game:GetService("CoreGui") end) then Screen.Parent = LocalPlayer:WaitForChild("PlayerGui") end

---------------------------------------------------------------- logo
-- Two sizes of the P, white on see-through, made by make_mark.py. Falls back to drawing it from frames if the executor can't show files.
local MARKS = { small = "iVBORw0KGgoAAAANSUhEUgAAACcAAAAsCAQAAABMbWl9AAAD0ElEQVR42p2XTagWZRTHf8/M3Ost8yMoycpSwkVkBX2BkVGbgrZh9LWJwqhoIeQmqKhNmFgQuUiwNkJIkbgoCYVKW93IxFYZGWRfBKk3P67ed+b5tXjnnTsz78e9ds7unXl+c855/uc8z4u4zklnjM5tp/zW93zUpSKmBmk63u0pL9Z+8Q1XiZi0cd+rnXliooW5hapnfdfLxayJc15ptrHdAH52bROI0xb/A9hDTruhDsQP1Qt25vS8SnPWuoG8MgvEJe6/qKg6jVy6MW4UU5EgjPEka8kIDLOAXMkiVrAKgIK0eiYFGffzFSkF/doZ4Qu807ed0kbaufqTC00MiMGs5eMucKLlCxwroSvdWdWtVwB9Xcza3w+DtF55YlIW/Vk1r4DRwimvMWSNGqUUFMBqbudWrqo9kX/5jH0EchJS3mcRW6oaBgoW8wIv1+NKxIU+70EvDNnVd8q2Co6JO8u69STzg+ksLIiPebQq7yDt6cOlJBITl3nS2Ej4vllY5vayrPmQLulYuKenMDPxrVq/5+qbvTRTd5cLhltu9GA1RRKDdxirFYX6NeXXPlFnBvRl3c+rW6qGCuKEv1UajOofXdimPljeaqau/eW1ZZV7s+7zxng7jcHrnW7UK/aBooVn3edNjYGZih83p2WGbGKCvOpYCcBednOY04Dl7+c4DgQio8yVTjW2W0+4fmBPhNYoT8QvquiiOoUv1cQYzZ32XjEzM2l5G46X+md7K/YbK1xHfVUcn8d0SQ2uq82WQv0y4TYCSVm1jCm2kdBhbgvII1DVUuAbGqrX/f2H3ZDZEryuVfWOdyWtb/5axTo6shTZzmJiqYgCOMxk1nrxRCWM4ZYQ6LCZB2tDXgKfQjvZre2DuLGXwbR8+lpND12Zn3BZe3y2o0gaoo1lUmvYygON46cgYzN/k2UjYLHVAYHl3Mx6nmCiD/Yj20goshGw1TzHGpKq/Zazgsv6DsZI4AKPc4YEs6GwtexlSd+TSCRtwCTlKQ6RUkA2RKBj7GAJM7WFEAgkDRl1o3yGj8jIYTAuQW7hRiLjo2YHBRnneJEPerDBOIBLRiqvm2LGd2zg0CyMgR0QgSP8QyBvCC9SkJMjCSkn2cw9TdgwGafi0yMOoSNu9OpBl9nByRYk7OAMG7mhFIrAOX7nGIc5wCQRSPuUObR2kYRd7GJp7Zp2nunauu71gzbOIfe6SErkVEtCCQGJjXo1cKEGjC1V0fqUgyJqauwooXxJEiZrZ1f3t8Y9f07zIWfKEaMHHDe5qPto378eXO9xczvu8Yp5jvah/h97EIQHQLLjFgAAAABJRU5ErkJggg==", large = "iVBORw0KGgoAAAANSUhEUgAAAGsAAAB4CAQAAABf9MSyAAALLElEQVR42uWce7BVVR3HP2vtfQTuEE9REzBCQpmhkLxKXnPMx5imok4+QkdT8xXJ5IyWo05NZflH6dSUpEnlhFICjgLiYxyfNDxMATUNSxEFEnlj13uFe/be3/44+5z74N5z1j5nn8ettYaZO4d791nf/fut3/v3MwIAjxA4gxm0MJYDqO7ax26ybGAt61nDO2yNPzd4RESVf4FRHlQzP+M06rF2sJ7lvMRKNsXgLBGqFJZHyNXMJoOIsJgaQBEghMEWPmtnNU/yOK/H/FMJNHlC35IUKVB9VqRQ2cK3B1qhmRoihHwZUc42Mkzhb9hu760+S0QIH4BNzGM2mwGfMDnVjOBZTibEozGWiAAP2MUc7mZzQaAlgnUqT6O6U2p/cCE+sJO7uJfdWEgiIS2XYyqTOlVZBh8RMJI7eJUZRERJ+MlyHDQcrbpDO4w/8xgTCPFcpbRRBxkae4kIj93MYh5gXZjRNjyonO0RMJwHuY/Bbsxo1EYT/WHlaPYG57Ien6AUtdbHIrV/0GwyyzmeINZuRWA915CSsPflE3Iwz3J6KWCWOeytiRWYzvKIOIDFXFocmOVN5mFL8WoDLYvIMJfLigEzsoxkDWNK82sDrZwsOIOn+xIeFsN2LuBjfLL95o7lzIfFfJmgd3Gf97e+yINMAkJU5ZtmuvyrjGKWbRzL+70p6E7veAg3ch0H1fCdB4CtwHAL8VhNC9H+rotRnqwRMIpTaWE8A6tGKTGcJoYwjEFdbPVywQX4zOb6/W+YUedX2qReTdngmhjBKFqYxnEcXrAhygk3BPhcyMKeHplRT02eizFUW4rl1wCmcg5nMbnAVklNKtHGFN7DdHuyar+NjKysfHnxJ1ZnaJECSYGihJGQrKQnReFZOaqovtvIyo9/PkbPxkGa5MDO7w6s3rDy4Lz4UN/UZknZRDQLFWmzPiXbGadqDFh5VjRCh2ixpCgRsKykn4gC3RsKFoWDzVJHImaMFKpVE2RkGxNWjiHR19QqKUxErwc675epLNQd7yRKwcYmWrGVIUszixhN5KioBbQznm2xYVH2O/W7i9SE2ysRhs4ITVV7gjvW7X4lp5bBdgkTTGQSRzCMIxjm9NdZ/sUqnmFbyRiST8CZLMI4Wh/CsI3xtGGSy6o8hUbrCs3Tq8qWlUzYobs0oqcK7ZViN8R0cFmBpCtz9EoO6UBdpCX6qMvDssoqcN753Mg7Os4J2GPOMjFQpBVC1hWWib9+qv6gbV3ghIlNnbxA7pDUquNzhyjyKq0O1AcKHWVipECThazb9UboKD0Qs0NQhuXWO8vs1NhOXdOnHrvQmV5ZSbcKZVxsNjRW98eQsikA6nqIpSXolZOZLzoCC6QcG5a6Twh9I2a89LOVgVTyhnlCRzuzodShccXzWj4RB/Ewf2EUQZxKSzsALS4tEdfIufZPOTq5IRmai6WAfAKOYgVfJyykPtOPIBm+UjJKaTD80jGoI+DkvmH5BJzDMxxO4J5VKisKNZaDSmTYAuB53nFKAVng2L4e5xNwKYsYGac6q7kGMdghRB2y0CnNaoAJfNr2amgG3MRcwmSJzbLDYlkn1lrgdBqDGMrRthdKZbmKX1QQ5kq2trM1PnjxsM6bvOeU24mAFtsL+13A7whqUk0TIdayF6/EcYVPlmXgGPIbb3vwcMAXmOtsNVcu4A0LnAPXK52fO8J2kyIRh7CIgc7OW6W08tjIIxgHGghY46Q7LTDR9vhgHp/tKwtRhYISw3dpwzrcGAGbaHXMnA633RjwWk4mW5M8V0RIhjtY5Fj4I+A/fOyoC4d0dQEmqrVC2zxy2kFsNt/RNQTm5By96Rq28QsYQ+5iMGEZoiJXr2mdxYwHvMstLMBLlNwNnagVC/S8Fj+RM8sI7YcYZ/0mIGQrr/Eo82lNWHdmCdlSUsN1gyXg9sR0CrF4wPus5FXW8CEdDn+zhbYu1cHJ6kWHJaGWR8gpnJDIVFL820uYwwvuzBG/d0uYOJeWh2VcYQm4zZW8BTXq8Rw/4q/xmzfOAVCVVTttEAMZ7qy6ZYWOTOTMh5L26fpCPMrUJISNhmi75HTOvT6WiIvxnesyIiy7OI9lWCf7IL2s86GMcOSkPT4hA5jhXCoZYdnCabxBxsGhSNOPjpiEdZDVwvChRUxlgqMVKOATzqo5qNw61un+C3jXAtOdS+8iLFeypg6gImCas8DYavE407EGPsRjCQ/h1xyUJeJQpjldFQO8bBnJYU5vQVg+4ga3WtkqRKhOp8nJtLN0sMrSzFCnOqcQwz1sqAusCHGRM7Nu5G3LCT0KNfqilcc+5jj9bjUqCMdzolMTgoDXyVqmOL4FwyrerRusaxjgxIICXgTLEU4XUcCjdWkEMEQ0cYljw4gHrADLUEcfSaxMZDeSYnXuDxjjpFkjDO/zd7CMdJCDwrCLt5K1r6QEKmQiNzmaCxHiCfbhuzuAO2mvQ2m5Qfwa37Em1WJYCsj9rrTVofraJ2AmX3X02oVlCy8AkU3QfVr7WxVwJHcSOgqqEFhKO74rtQRxJUUtxXpIEwsY5GwJenTwq9z9t4lyUbUtCT+AJ/i8c9goxPAi/8hZQX6D1rlHwP2cmKDpwAA/jyuwGrLPzieiiflcnABUiGU1z+T9db8h25nGspBpidtDftp5VWyD9fuIgOksTwgqxOOprvF820BUsoQM5T4WMzZxzjrk5v2bUOotIHxESMQ5rOLqxDnrAI8/8nrXOLFfVwrlOiUiIgZyNt/mpLgPIWkLzXZu654l86vioBvH/v1caGg853IVk2JD2k/sOfvMZHv3mL6f8v0IE9j4Q5jACUynhYGx6eOV1WPyex7u2Tzjp6pCA2ACRxZ1dg5kMIMZw2cYxyGFw9myErshPuv4zv7ZFz9Fv2gQV3IJzYkatAMMtsxT5PJll9GxfwGEnxqo47m30Ncjx1JmU8H352Y0XM4rvWXK/JRAncsCMnGRilejXr0Mt/On3ps+/VRAnRQ3htVOXWTJcDc/7LuTNY22wLn4qIbzUbJkWMisvhO1NoW40I2MIaihvZIlwyNcXGy2kK2QVgFNXFFDSomADPdwPmGxgUmVwbLAlzi06r3KXStAfO5kZkHAFy1gqKQotTm2y6hBQaUHzOLu0qOtKpddY2s4SegDruHx0kNA0oBlakQnn+e4go0uoNLwt7ZUOdIbEeLRxvc4hY2uVVKVU2ttFceU5YdYLeIW3sK4F0zYCpkDlrOzKrH5iACDzzpmcB5v4SeZmWMrfJs+H/FQ6mUnISEWn138mGN4CJt4/opzi8uSXltcrIxGa3eC1pZShUf53rp/6maN7tJolWj7KZQR/5trmU9YkfbKBQFsXJu4jNkspT02zsJyIqiVM4zPAkby29jLtYknSubq3XLm1wYeZj6rC+OPymRuPxXPx+MedvAbDi6UuJaOOeXudV7r7WIFz/MKr9BemP4ZVBLvTktdLmQ5N3AB45zplaWVraxjHWtZxvYukd2oUhFkJMdjP8b0ooWouf9ropnJjCryrI/ZyV62kWUze9hTUA027mdWOtmJ9ISywdLOMpYl9NhMXBEapZl0SbsPwTp3xSmOHVGNXFL65g6NMt/qf27938My/QtWmGA0WD+CtcmhQEuIt/sTxSwvOfgxBpOgha8hYM0rmWYTlh08Xy0dUx1YT/ByiRsWYriXPfj9ZiwjRtDC8iIt7iEeG5hCW5VHxqVMLY8VfB+/D5sswOMTLqS1LpWfFc128IVujV3usNukq0jSTp1UnuNdz905auNsvdZLC+difa7/geocseMJDdB1Wqa2uN90qxbqtHJDJPXe/wVC7LckLoLWcAAAAABJRU5ErkJggg==" }
local markImage = {}
local function decode(data)
	local out, bits, count = {}, 0, 0
	local letters = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
	for c in data:gmatch("[%w+/]") do
		bits, count = bits * 64 + letters:find(c, 1, true) - 1, count + 6
		if count >= 8 then
			count = count - 8
			out[#out + 1] = string.char(math.floor(bits / 2 ^ count))
			bits = bits % 2 ^ count
		end
	end
	return table.concat(out)
end
for size, data in pairs(MARKS) do
	pcall(function()
		local path = "Port0/p-" .. size .. "-1.png"
		if not isfolder("Port0") then makefolder("Port0") end
		if not isfile(path) then writefile(path, decode(data)) end
		markImage[size] = getcustomasset(path)
	end)
end
function UI:Mark(parent, height, props) -- `height` is the P's height; it sits on Theme.Back
	local W, HT = 36.2, 40.5
	local box = frame(parent, merge({ Name = "Mark", Size = offset(math.floor(height * W / HT + 0.5), height) }, props))
	local image = markImage[height <= 28 and "small" or "large"]
	if image then
		new("ImageLabel", { BackgroundTransparency = 1, Image = image, Size = scale(1, 1) }, box)
		return box
	end
	local function part(holder, w, h, x, y, pw, ph, color, r)
		local f = new("Frame", { BackgroundColor3 = color, Position = scale(x / w, y / h), Size = scale(pw / w, ph / h) }, holder)
		return r and round(f, 1) or f
	end
	local function curve(x, y, w, h, outer, inner)
		local clip = new("Frame", { BackgroundTransparency = 1, ClipsDescendants = true, Position = scale(x / W, y / HT), Size = scale(w / W, h / HT) }, box)
		part(clip, w, h, outer[1], outer[2], outer[3], outer[3], WHITE, true)
		part(clip, w, h, inner[1], inner[2], inner[3], inner[3], Theme.Back, true)
	end
	local function bar(x, y, w, h) part(box, W, HT, x, y, w, h, WHITE, true) end
	curve(18.7, 0, 17.5, 34.9, { -17.45, 0, 34.9 }, { -10.95, 6.5, 21.9 })
	bar(0, 0, 22, 6.5)
	bar(11, 28.4, 11, 6.5)
	curve(0, 10.8, 13, 13, { 0, 0, 25.9 }, { 6.5, 6.5, 12.9 })
	bar(0, 20.5, 6.5, 20)
	bar(9.7, 10.8, 12.3, 6.5)
	return box
end
function UI:Wordmark(parent, height, props) -- the P is the first letter of Port0
	local size = math.floor(height * 1.74 + 0.5)
	local holder = frame(parent, merge({ Name = "Wordmark", Size = offset(height * 5, height) }, props))
	self:Mark(holder, height)
	text(holder, "ort0", { Font = HEAD, Position = offset(height * 0.98, -height * 0.38), Size = offset(height * 4, size), TextSize = size, TextTruncate = Enum.TextTruncate.None })
	return holder
end

-- a rounded, shadowed panel that fades and scales as one piece
local function panel(w, h, radius)
	local root = frame(Screen, { AnchorPoint = CENTER, Position = scale(0.5, 0.5), Size = offset(w, h), Visible = false })
	local shadow = new("ImageLabel", {
		AnchorPoint = CENTER, BackgroundTransparency = 1, Image = "rbxassetid://6014261993", ImageColor3 = Color3.new(), ImageTransparency = 1,
		Position = scale(0.5, 0.5), ScaleType = Enum.ScaleType.Slice, Size = UDim2.new(1, 70, 1, 70), SliceCenter = Rect.new(49, 49, 450, 450),
	}, root)
	local body = round(new("CanvasGroup", { Active = true, BackgroundColor3 = Theme.Back, GroupTransparency = 1, Size = scale(1, 1) }, root), radius)
	local line = edge(round(frame(root, { Size = scale(1, 1) }), radius))
	line.Transparency = 1
	local zoom = new("UIScale", { Scale = 0.92 }, root)
	local p = { root = root, body = body, token = 0 }
	function p.show(visible)
		p.token = p.token + 1
		local mine, view = p.token, Screen.AbsoluteSize
		local fit = view.X > 0 and math.min(1, view.X / (w + 24), view.Y / (h + 24)) or 1
		if visible then root.Visible = true end
		tween(zoom, visible and 0.45 or 0.2, { Scale = visible and fit or fit * 0.95 })
		tween(body, 0.25, { GroupTransparency = visible and 0 or 1 }, "Quad")
		tween(line, 0.25, { Transparency = visible and 0 or 1 }, "Quad")
		tween(shadow, 0.3, { ImageTransparency = visible and 0.35 or 1 }, "Quad")
		if not visible then task.delay(0.26, function() if p.token == mine then root.Visible = false end end) end
	end
	return p
end

function UI:Splash(note)
	local p = panel(260, 170, 18)
	self:Mark(p.body, 48, { AnchorPoint = V2(0.5, 0), Position = UDim2.new(0.5, 0, 0, 34) })
	text(p.body, note or "Loading", { Position = offset(0, 98), Size = UDim2.new(1, 0, 0, 20), TextColor3 = Theme.Dim, TextSize = 15, TextXAlignment = MID })
	local fill = round(frame(round(frame(p.body, { BackgroundColor3 = Theme.Hover, Position = offset(60, 132), Size = UDim2.new(1, -120, 0, 3) }), 2), { BackgroundColor3 = Theme.Accent, Size = scale(0, 1) }), 2)
	p.show(true)
	tween(fill, 0.9, { Size = scale(1, 1) }, "Quad")
	task.wait(1)
	p.show(false)
	task.wait(0.2)
	p.root:Destroy()
end

-- A card that floats in the 3D world in front of the camera and leans with the mouse. Yields; returns true for Yes, false for No.
-- opts: Title, Info, Text, Yes, No
function UI:Popup3D(opts)
	local W, H, PX = 4.4, 2.8, 200 -- studs, studs, pixels per stud (the layout below is drawn at 100 and doubled, so it stays sharp)
	local STEP = "Port0Popup"
	local sheets, holder = {}, new("Model", { Name = "Port0" }, workspace)
	local function sheet(w, h, place, z)
		local part = new("Part", {
			Anchored = true, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false, CFrame = CFrame.new(0, 1e4, 0), Size = Vector3.new(w, h, 0.05), Transparency = 1,
		}, holder)
		local gui = new("SurfaceGui", {
			Active = true, Adornee = part, AlwaysOnTop = true, Face = Enum.NormalId.Back, LightInfluence = 0, Name = "Port0Popup", PixelsPerStud = PX, ResetOnSpawn = false,
			SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, ZOffset = z,
		}, Screen.Parent)
		sheets[#sheets + 1] = { part = part, gui = gui, place = place }
		local area = frame(gui, { Size = offset(w * 100, h * 100) })
		new("UIScale", { Scale = PX / 100 }, area)
		return area
	end
	for i = 5, 1, -1 do -- the card's thickness
		round(frame(sheet(W, H, CFrame.new(0, 0, -i * 0.035), -i), { BackgroundColor3 = i == 5 and Theme.Line or Theme.Hover, Position = offset(2, 2), Size = UDim2.new(1, -4, 1, -4) }), 18)
	end
	local face = round(frame(sheet(W, H, CFrame.new(), 0), { BackgroundColor3 = Theme.Back, Position = offset(2, 2), Size = UDim2.new(1, -4, 1, -4) }), 18)
	edge(face)
	local tile = round(frame(sheet(1, 1, CFrame.new(-W / 2 + 0.78, H / 2 - 0.78, 0.3), 2), { BackgroundColor3 = Theme.Back, Position = offset(4, 4), Size = UDim2.new(1, -8, 1, -8) }), 22)
	edge(tile)
	self:Mark(tile, 54, { AnchorPoint = CENTER, Position = scale(0.5, 0.5) })

	text(face, opts.Title or "Port0", { Font = HEAD, Position = offset(148, 44), Size = UDim2.new(1, -172, 0, 34), TextSize = 28 })
	text(face, opts.Info or "", { Position = offset(148, 80), Size = UDim2.new(1, -172, 0, 22), TextColor3 = Theme.Dim, TextSize = 17 })
	text(face, opts.Text or "", { Position = offset(28, 144), Size = UDim2.new(1, -56, 0, 44), TextSize = 17, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top })
	local answer
	local function choice(label, x, main, value)
		local rest, hover = main and Theme.Accent or Theme.Row, main and rgb(214, 214, 218) or Theme.Hover
		local b = round(button(face, { BackgroundColor3 = rest, Position = UDim2.new(x, x == 0 and 26 or 6, 1, -76), Size = UDim2.new(0.5, -32, 0, 50) }), 12)
		if not main then edge(b) end
		text(b, label, { Font = Enum.Font.BuilderSansBold, Size = scale(1, 1), TextColor3 = main and Theme.Back or Theme.Text, TextSize = 18, TextXAlignment = MID })
		press(b, b)
		b.MouseEnter:Connect(function() tween(b, 0.2, { BackgroundColor3 = hover }) end)
		b.MouseLeave:Connect(function() tween(b, 0.2, { BackgroundColor3 = rest }) end)
		b.Activated:Connect(function() if answer == nil then answer = value end end)
	end
	choice(opts.Yes or "Load script", 0, true, true)
	choice(opts.No or "Not now", 0.5, false, false)

	-- everything below is relative to the camera, so walking around never shakes the card
	local at, turn, speed, born = Vector3.new(0, -2.6, -1), Vector3.new(-1.1, 0.5, 0), Vector3.zero, os.clock()
	RunService:BindToRenderStep(STEP, 2000, function(dt)
		local cam = workspace.CurrentCamera
		if not cam then return end
		dt = math.min(dt, 1 / 20)
		UIS.MouseBehavior, UIS.MouseIconEnabled = Enum.MouseBehavior.Default, true
		local view, mouse = cam.ViewportSize, UIS:GetMouseLocation()
		local aspect, lens = view.X / math.max(view.Y, 1), math.tan(math.rad(cam.FieldOfView) / 2)
		local away = math.max(W / (2 * (aspect >= 1.3 and 0.36 or 0.86) * lens * aspect), H / (2 * 0.62 * lens))
		local nx = math.clamp((mouse.X / math.max(view.X, 1) - 0.5) * 2, -1, 1)
		local ny = math.clamp((mouse.Y / math.max(view.Y, 1) - 0.5) * 2, -1, 1)
		local t = os.clock() - born
		local goal = answer == nil and Vector3.new(0, math.sin(t * 1.6) * 0.035, 0) or Vector3.new(0, -away * lens * 2.2, 0)
		local lean = answer == nil and Vector3.new(ny * 0.16, nx * 0.24, math.sin(t * 1.1) * 0.008) or Vector3.new(0.9, 0, 0.12)
		speed = speed + ((goal - at) * 90 - speed * 15) * dt
		at = at + speed * dt
		turn = turn:Lerp(lean, 1 - math.exp(-7 * dt))
		local base = cam.CFrame * CFrame.new(at.X, at.Y, at.Z - away) * CFrame.Angles(turn.X, turn.Y, turn.Z)
		for _, s in ipairs(sheets) do s.part.CFrame = base * s.place end
	end)
	repeat task.wait() until answer ~= nil or destroyed
	if not destroyed then task.wait(0.45) end
	RunService:UnbindFromRenderStep(STEP)
	holder:Destroy()
	for _, s in ipairs(sheets) do s.gui:Destroy() end
	return answer == true
end

-- Every game Port0 works in. Yields; returns "start" for the game you're in, or nil if closed.
-- list: { { Name, Info, PlaceId, GameId, Here } }, onJoin(game)
function UI:Games(list, onJoin)
	local ROW, shown = 72, math.min(#list, 5)
	local p = panel(420, 136 + shown * ROW, 20)
	local body, result, finished = p.body, nil, false
	self:Wordmark(body, 24, { Position = offset(28, 30) })
	local close = button(body, { AnchorPoint = V2(1, 0), Position = UDim2.new(1, -18, 0, 24), Size = offset(32, 32) })
	icon(close, "x", 17, { AnchorPoint = CENTER, Position = scale(0.5, 0.5) })
	text(body, #list .. " games", { Position = offset(28, 74), Size = UDim2.new(1, -56, 0, 20), TextColor3 = Theme.Dim })
	local scroll = new("ScrollingFrame", {
		AutomaticCanvasSize = AUTO, BackgroundTransparency = 1, CanvasSize = NONE, Position = offset(28, 106), ScrollBarImageColor3 = Theme.Line, ScrollBarThickness = #list > shown and 3 or 0, Size = UDim2.new(1, -56, 0, shown * ROW),
	}, body)
	stack(scroll, 8)
	for i, g in ipairs(list) do
		local card = round(frame(scroll, { BackgroundColor3 = Theme.Row, LayoutOrder = i, Size = UDim2.new(1, -2, 0, ROW - 8) }), 12)
		edge(card)
		round(new("ImageLabel", { BackgroundColor3 = Theme.Hover, Image = "rbxthumb://type=GameIcon&id=" .. g.GameId .. "&w=150&h=150", Position = offset(9, 9), Size = offset(46, 46) }, card), 9)
		text(card, g.Name, { Font = Enum.Font.BuilderSansBold, Position = offset(67, 12), Size = UDim2.new(1, -168, 0, 20), TextSize = 17 })
		text(card, g.Here and "You're here" or g.Info or "", { Position = offset(67, 33), Size = UDim2.new(1, -168, 0, 18), TextColor3 = g.Here and Theme.Good or Theme.Dim, TextSize = 14 })
		local go = round(button(card, { AnchorPoint = V2(1, 0.5), BackgroundColor3 = g.Here and Theme.Accent or Theme.Hover, Font = Enum.Font.BuilderSansBold, Position = UDim2.new(1, -10, 0.5, 0), Size = offset(80, 36), Text = g.Here and "Start" or "Join", TextColor3 = g.Here and Theme.Back or Theme.Text }), 9)
		go.Activated:Connect(function()
			if finished then return end
			if g.Here then result, finished = "start", true return end
			go.Text = "Joining"
			fire(onJoin, g)
			task.delay(6, function() if go.Parent then go.Text = "Join" end end)
		end)
	end
	close.Activated:Connect(function() finished = true end)
	p.show(true)
	repeat task.wait() until finished or destroyed
	if not destroyed then p.show(false) task.wait(0.27) end
	p.root:Destroy()
	return result
end

-- The loader screen. Yields; returns the key once Check(key) says yes, or nil if closed. Check returns ok, message.
-- opts: Game = { Name, Supported }, Supported = "names", File, OldFile, Link, Mouse, Check
function UI:KeyScreen(opts)
	local place = opts.Game
	local tall = place.Supported and 418 or 306
	local p = panel(400, tall, 20)
	local body = p.body
	local result, finished, busy = nil, false, false
	self:Wordmark(body, 24, { Position = offset(28, 30) })
	local close = button(body, { AnchorPoint = V2(1, 0), Position = UDim2.new(1, -18, 0, 24), Size = offset(32, 32) })
	icon(close, "x", 17, { AnchorPoint = CENTER, Position = scale(0.5, 0.5) })
	text(body, "Hi, " .. LocalPlayer.DisplayName, { Font = HEAD, Position = offset(28, 82), Size = UDim2.new(1, -110, 0, 28), TextSize = 22 })
	text(body, place.Supported and "Enter your key to start." or "This game isn't supported yet.", { Position = offset(28, 110), Size = UDim2.new(1, -110, 0, 20), TextColor3 = Theme.Dim })
	avatar(body, 44, { AnchorPoint = V2(1, 0), Position = UDim2.new(1, -28, 0, 84) })

	local card = round(frame(body, { BackgroundColor3 = Theme.Row, Position = offset(28, 150), Size = UDim2.new(1, -56, 0, 68) }), 12)
	edge(card)
	round(new("ImageLabel", { BackgroundColor3 = Theme.Hover, Image = "rbxthumb://type=GameIcon&id=" .. game.GameId .. "&w=150&h=150", Position = offset(10, 10), Size = offset(48, 48) }, card), 9)
	text(card, place.Name, { Font = Enum.Font.BuilderSansBold, Position = offset(70, 14), Size = UDim2.new(1, -84, 0, 20), TextSize = 17 })
	round(frame(card, { BackgroundColor3 = place.Supported and Theme.Good or Theme.Bad, Position = offset(70, 42), Size = offset(8, 8) }), 1)
	text(card, place.Supported and "Supported" or "Not supported", { Position = offset(84, 36), Size = UDim2.new(1, -98, 0, 20), TextColor3 = Theme.Dim, TextSize = 15 })

	local box = field(body, { PlaceholderText = "Paste your key", Position = offset(28, 234), Size = UDim2.new(1, -56, 0, 46), TextSize = 16, Visible = place.Supported })
	local go = round(button(body, { BackgroundColor3 = Theme.Accent, Position = offset(28, 292), Size = UDim2.new(1, -56, 0, 46), Visible = place.Supported }), 10)
	local goText = text(go, "Start Port0", { Font = Enum.Font.BuilderSansBold, Size = scale(1, 1), TextColor3 = Theme.Back, TextXAlignment = MID })
	press(go, go)
	local status = text(body, place.Supported and "Keys work on one device." or "Port0 works in: " .. (opts.Supported or "-"), {
		Position = offset(28, place.Supported and 348 or 232), Size = UDim2.new(1, -56, 0, 22), TextColor3 = Theme.Dim, TextSize = 15, TextWrapped = true, TextXAlignment = MID,
	})
	if opts.Link then
		local link = button(body, { Position = offset(28, tall - 44), Size = UDim2.new(1, -56, 0, 24), Text = opts.LinkText or "Copy website link", TextSize = 15 })
		link.Activated:Connect(function()
			local ok = pcall(function() setclipboard(opts.Link) end)
			link.Text = ok and (opts.LinkText and "Link copied. Open it in your browser" or "Copied") or opts.Link
			task.delay(opts.LinkText and 4 or 2, function() if link.Parent then link.Text = opts.LinkText or "Copy website link" end end)
		end)
	end
	local function finish(key)
		if finished then return end
		result, finished = key, true
		p.show(false)
	end
	local function say(message, color) status.Text = message tween(status, 0.2, { TextColor3 = color }) end
	local function try(key)
		key = tostring(key):gsub("%s+", "")
		if busy or finished then return end
		if key == "" then say("Enter a key first.", Theme.Bad) return end
		busy, goText.Text = true, "Checking"
		say("Checking your key.", Theme.Dim)
		local ran, ok, message = pcall(opts.Check, key)
		if finished then return end
		if ran and ok == true then
			goText.Text = "Unlocked"
			say(message or "Welcome back.", Theme.Good)
			if opts.File then pcall(function() if not isfolder("Port0") then makefolder("Port0") end writefile(opts.File, key) end) end
			task.wait(0.6)
			finish(key)
			return
		end
		goText.Text = "Start Port0"
		say(ran and tostring(message or "That key didn't work.") or "Couldn't check the key. Try again.", Theme.Bad)
		for i = 1, 6 do
			tween(p.root, 0.05, { Position = UDim2.new(0.5, i == 6 and 0 or (i % 2 == 0 and 7 or -7), 0.5, 0) }, "Linear")
			task.wait(0.05)
		end
		task.wait(0.6) -- slows down guessing
		busy = false
	end
	go.Activated:Connect(function() try(box.Text) end)
	box.FocusLost:Connect(function(enter) if enter then try(box.Text) end end)
	close.Activated:Connect(function() finish(nil) end)
	p.show(true)
	if place.Supported then
		task.spawn(function()
			for _, path in ipairs({ opts.File or "", opts.OldFile or "" }) do
				local ok, saved = pcall(function() return path ~= "" and isfile(path) and readfile(path) end)
				if ok and saved and saved ~= "" then box.Text = saved task.wait(0.5) try(saved) return end
			end
		end)
	end
	if opts.Mouse then
		RunService:BindToRenderStep("Port0Mouse", 2000, function() UIS.MouseBehavior, UIS.MouseIconEnabled = Enum.MouseBehavior.Default, true end)
	end
	repeat task.wait() until finished or destroyed
	pcall(function() RunService:UnbindFromRenderStep("Port0Mouse") end)
	task.wait(0.27)
	p.root:Destroy()
	return result
end

local toasts = frame(Screen, { AnchorPoint = V2(1, 1), Name = "Toasts", Position = UDim2.new(1, -16, 1, -16), Size = UDim2.new(0, 290, 1, -32) })
stack(toasts, 8).VerticalAlignment = Enum.VerticalAlignment.Bottom
local toastCount = 0
function UI:Notify(opts)
	if destroyed then return end
	toastCount = toastCount + 1
	local life = opts.Duration or 4
	local slot = frame(toasts, { AutomaticSize = AUTO, LayoutOrder = toastCount, Name = "Toast", Size = UDim2.new(1, 0, 0, 0) })
	local card = round(frame(slot, { AutomaticSize = AUTO, BackgroundColor3 = Theme.Back, Position = offset(330, 0), Size = UDim2.new(1, 0, 0, 0) }), 12)
	edge(card)
	pad(card, 14, 12, 14, 12)
	stack(card, 3)
	text(card, opts.Title or "Port0", { Font = Enum.Font.BuilderSansBold, LayoutOrder = 1, Size = UDim2.new(1, 0, 0, 19) })
	if opts.Text then wrapped(card, opts.Text, { LayoutOrder = 2, TextColor3 = Theme.Dim, TextSize = 15 }) end
	tween(card, 0.45, { Position = NONE })
	task.delay(life, function()
		tween(card, 0.35, { Position = offset(330, 0) })
		task.wait(0.35)
		slot:Destroy()
	end)
end

-- small bar at the top of the screen with FPS and ping
function UI:Status()
	local bar = round(frame(Screen, { AnchorPoint = V2(0.5, 0), AutomaticSize = Enum.AutomaticSize.X, BackgroundColor3 = Theme.Back, Name = "Status", Position = UDim2.new(0.5, 0, 0, 8), Size = offset(0, 32) }), 10)
	edge(bar)
	pad(bar, 12, 0, 14, 0)
	stack(bar, 10, true)
	self:Mark(bar, 15, { LayoutOrder = 1 })
	local label = text(bar, "", { AutomaticSize = Enum.AutomaticSize.X, LayoutOrder = 2, Size = offset(0, 32), TextSize = 15, TextTruncate = Enum.TextTruncate.None })
	local frames, since = 0, os.clock()
	on(RunService.Heartbeat, function()
		frames = frames + 1
		local now = os.clock()
		if now - since < 0.5 then return end
		local ok, ping = pcall(function() return game:GetService("Stats").Network.ServerStatsItem["Data Ping"]:GetValue() end)
		label.Text = math.floor(frames / (now - since) + 0.5) .. " FPS" .. (ok and "    " .. math.floor(ping + 0.5) .. " ms" or "")
		frames, since = 0, now
	end)
	return { SetVisible = function(_, v) bar.Visible = v end }
end

---------------------------------------------------------------- elements
local Tab = {}
Tab.__index = Tab
function Tab:_next() self._order = self._order + 1 return self._order end
function Tab:_group(name, info)
	local wrap = frame(self._page, { AutomaticSize = AUTO, LayoutOrder = self:_next(), Size = UDim2.new(1, 0, 0, 0) })
	stack(wrap, 7)
	if name then text(wrap, name, { Font = Enum.Font.BuilderSansBold, LayoutOrder = 1, Size = UDim2.new(1, 0, 0, 22), TextSize = 17, TextYAlignment = Enum.TextYAlignment.Bottom }) end
	if info then wrapped(wrap, info, { LayoutOrder = 2, TextColor3 = Theme.Dim, TextSize = 15 }) end
	local card = round(frame(wrap, { AutomaticSize = AUTO, BackgroundColor3 = Theme.Row, LayoutOrder = 3, Size = UDim2.new(1, 0, 0, 0) }), 14)
	soft(card)
	edge(card)
	stack(card, 0)
	self._card = { wrap = wrap, card = card, count = 0, rows = {} }
	return self._card
end
-- one line in the current card: returns row, label, head height
function Tab:_row(opts, right, height)
	local group = self._card or self:_group()
	group.count = group.count + 1
	local h = height or (opts.Info and 60 or 46)
	local row = frame(group.card, { ClipsDescendants = true, LayoutOrder = group.count, Size = UDim2.new(1, 0, 0, h) })
	if group.count > 1 then frame(row, { BackgroundColor3 = Theme.Line, Position = offset(16, 0), Size = UDim2.new(1, -32, 0, 1) }) end
	local glow = round(frame(row, { BackgroundColor3 = Theme.Hover, BackgroundTransparency = 1, Position = offset(4, 4), Size = UDim2.new(1, -8, 1, -8) }), 9)
	row.MouseEnter:Connect(function() tween(glow, 0.2, { BackgroundTransparency = 0 }) end)
	row.MouseLeave:Connect(function() tween(glow, 0.3, { BackgroundTransparency = 1 }) end)
	local label = text(row, opts.Name, { Position = offset(16, opts.Info and 10 or 0), Size = UDim2.new(1, -16 - right, 0, opts.Info and 21 or h) })
	if opts.Info then text(row, opts.Info, { Position = offset(16, 31), Size = UDim2.new(1, -16 - right, 0, 18), TextColor3 = Theme.Dim, TextSize = 14 }) end
	local entry = { tab = self, group = group, row = row, find = (opts.Name .. " " .. (opts.Info or "")):lower() }
	table.insert(self._window._rows, entry)
	return row, label, h
end
local function handle(row, label)
	local h = { Row = row }
	function h:SetText(v) label.Text = tostring(v) end
	function h:SetVisible(v) row.Visible = v end
	function h:Destroy()
		if self._off then self:_off() end
		self._dead = true
		if self._flag and UI.Flags[self._flag] == self then UI.Flags[self._flag] = nil end
		row:Destroy()
	end
	return h
end
local function valued(tab, h, opts, clean, render)
	h._flag = opts.Flag
	function h:Get() return self.Value end
	function h:Set(v, silent)
		if self._dead then return end
		self.Value = clean(v)
		render(self.Value)
		if not silent then self:_changed() end
	end
	function h:_changed() fire(opts.Callback, self.Value) end
	h.Value = clean(opts.Default)
	render(h.Value)
	if opts.Flag then UI.Flags[opts.Flag] = h tab._window._flags[opts.Flag] = h end
	return h
end

function Tab:Section(name, info) local g = self:_group(name, info) return { SetVisible = function(_, v) g.wrap.Visible = v end } end
function Tab:Label(content)
	self._card = nil
	local l = wrapped(self._page, content, { LayoutOrder = self:_next(), TextColor3 = Theme.Dim, TextSize = 15 })
	return handle(l, l)
end
function Tab:Profile(note)
	self._card = nil
	local row = round(frame(self._page, { BackgroundColor3 = Theme.Row, LayoutOrder = self:_next(), Size = UDim2.new(1, 0, 0, 92) }), 14)
	edge(row)
	edge(avatar(row, 60, { Position = offset(16, 16) }), Theme.Accent).Thickness = 2
	local hour = tonumber(os.date("%H")) or 12
	local greeting = hour < 5 and "Up late" or hour < 12 and "Good morning" or hour < 18 and "Good afternoon" or "Good evening"
	text(row, greeting .. ", " .. LocalPlayer.DisplayName, { Font = HEAD, Position = offset(92, 22), Size = UDim2.new(1, -106, 0, 26), TextSize = 20 })
	local sub = text(row, note or "@" .. LocalPlayer.Name, { Position = offset(92, 48), Size = UDim2.new(1, -106, 0, 20), TextColor3 = Theme.Dim })
	return handle(row, sub)
end
function Tab:Stats(names) -- h:Set(name, value) updates one
	self._card = nil
	local grid = frame(self._page, { LayoutOrder = self:_next(), Size = UDim2.new(1, 0, 0, math.ceil(#names / 2) * 78 - 8) })
	new("UIGridLayout", { CellPadding = offset(8, 8), CellSize = UDim2.new(0.5, -4, 0, 70), SortOrder = Enum.SortOrder.LayoutOrder }, grid)
	local values = {}
	for i, name in ipairs(names) do
		local tile = soft(round(frame(grid, { BackgroundColor3 = Theme.Row, LayoutOrder = i }), 14))
		edge(tile)
		text(tile, name, { Position = offset(16, 12), Size = UDim2.new(1, -32, 0, 17), TextColor3 = Theme.Dim, TextSize = 14 })
		values[name] = text(tile, "-", { Font = HEAD, Position = offset(16, 32), Size = UDim2.new(1, -32, 0, 26), TextSize = 20 })
	end
	local h = handle(grid, grid)
	function h:Set(name, v, color)
		v = tostring(v)
		if values[name].Text ~= v then values[name].Text = v end
		values[name].TextColor3 = tone(color) or Theme.Text
	end
	return h
end
-- A big card for the one thing that matters. h:Set{ Tag, Title, Text, Tone, Chips = { { "Name", "value", tone } }, Bar = 0-1, Action }
-- opts.OnAction runs when the button is pressed. The button only shows while Action (its text) is set.
function Tab:Card(opts)
	opts = opts or {}
	self._card = nil
	local card = soft(round(frame(self._page, { AutomaticSize = AUTO, BackgroundColor3 = Theme.Row, LayoutOrder = self:_next(), Size = UDim2.new(1, 0, 0, 0) }), 16))
	local line = edge(card)
	pad(card, 18, 16, 18, 16)
	stack(card, 8)
	local tag = text(card, "", { Font = Enum.Font.BuilderSansBold, LayoutOrder = 1, Size = UDim2.new(1, 0, 0, 16), TextSize = 13 })
	local title = wrapped(card, "", { Font = HEAD, LayoutOrder = 2, TextColor3 = Theme.Text, TextSize = 21 })
	local body = wrapped(card, "", { LayoutOrder = 3, TextColor3 = Theme.Dim, TextSize = 16 })
	local bar = round(frame(card, { BackgroundColor3 = Theme.Line, LayoutOrder = 4, Size = UDim2.new(1, 0, 0, 8), Visible = false }), 4)
	local fill = round(frame(bar, { BackgroundColor3 = Theme.Accent, Size = scale(0, 1) }), 4)
	local chips = frame(card, { LayoutOrder = 5, Size = UDim2.new(1, 0, 0, 52), Visible = false })
	local grid = new("UIGridLayout", { CellPadding = offset(8, 8), CellSize = UDim2.new(0.25, -6, 0, 52), SortOrder = Enum.SortOrder.LayoutOrder }, chips)
	local go = round(button(card, { BackgroundColor3 = Theme.Accent, LayoutOrder = 6, Size = UDim2.new(1, 0, 0, 40), Visible = false }), 10)
	local goText = text(go, "", { Font = Enum.Font.BuilderSansBold, Size = scale(1, 1), TextColor3 = Theme.Back, TextSize = 17, TextXAlignment = MID })
	press(go, goText)
	go.Activated:Connect(function() fire(opts.OnAction) end)
	local tiles, h = {}, handle(card, title)
	local function put(label, v) v = v and tostring(v) or "" label.Visible = v ~= "" if label.Text ~= v then label.Text = v end end
	function h:Set(d)
		if self._dead then return end
		local color = tone(d.Tone)
		put(tag, d.Tag and d.Tag:upper())
		put(title, d.Title)
		put(body, d.Text)
		tag.TextColor3, line.Color = color or Theme.Dim, color and Theme.Line:Lerp(color, 0.45) or Theme.Line
		bar.Visible = d.Bar ~= nil
		if d.Bar then fill.BackgroundColor3 = color or Theme.Accent tween(fill, 0.4, { Size = scale(math.clamp(d.Bar, 0, 1), 1) }) end
		local list = d.Chips or {}
		local across = math.clamp(#list, 1, 4)
		chips.Visible = #list > 0
		chips.Size = UDim2.new(1, 0, 0, math.ceil(#list / across) * 60 - 8)
		grid.CellSize = UDim2.new(1 / across, -math.ceil(8 * (across - 1) / across) - 1, 0, 52)
		for i = 1, math.max(#list, #tiles) do
			if not tiles[i] then
				local t = round(frame(chips, { BackgroundColor3 = Theme.Well, LayoutOrder = i }), 10)
				tiles[i] = {
					box = t, name = text(t, "", { Position = offset(12, 8), Size = UDim2.new(1, -20, 0, 15), TextColor3 = Theme.Dim, TextSize = 13 }),
					value = text(t, "", { Font = Enum.Font.BuilderSansBold, Position = offset(12, 24), Size = UDim2.new(1, -20, 0, 20), TextSize = 17 }),
				}
			end
			local c = list[i]
			tiles[i].box.Visible = c ~= nil
			if c then tiles[i].name.Text, tiles[i].value.Text, tiles[i].value.TextColor3 = c[1], tostring(c[2]), tone(c[3]) or Theme.Text end
		end
		go.Visible = d.Action ~= nil
		goText.Text = d.Action or ""
	end
	h:Set({ Title = opts.Title or "Loading", Text = opts.Text })
	return h
end
-- Rows for things that change. h:Set{ { Title, Text, Value, Note, Tone, Tag, TagTone, Badge, Image, Bar = 0-1, Key, On } }
-- opts: Empty = "text when there are none", OnClick = function(row). Rows are reused, so it's cheap to call every second.
function Tab:List(opts)
	opts = opts or {}
	local group = self._card or self:_group()
	local base = group.count
	local rows, shown = {}, {}
	local none = wrapped(group.card, opts.Empty or "Nothing here yet.", { LayoutOrder = base + 1, TextColor3 = Theme.Dim, TextSize = 15 })
	pad(none, 16, 14, 16, 14)
	local h = handle(group.card, none)
	local function make(i)
		local row = frame(group.card, { ClipsDescendants = true, LayoutOrder = base + 1 + i, Size = UDim2.new(1, 0, 0, 56) })
		local u = { row = row }
		u.split = frame(row, { BackgroundColor3 = Theme.Line, Position = offset(16, 0), Size = UDim2.new(1, -32, 0, 1), Visible = i > 1 })
		u.glow = round(frame(row, { BackgroundColor3 = Theme.Hover, BackgroundTransparency = 1, Position = offset(4, 4), Size = UDim2.new(1, -8, 1, -8) }), 10)
		u.badge = round(frame(row, { AnchorPoint = V2(0, 0.5), BackgroundColor3 = Theme.Well, Position = UDim2.new(0, 14, 0.5, 0), Size = offset(34, 34), Visible = false }), 10)
		u.badgeText = text(u.badge, "", { Font = HEAD, Size = scale(1, 1), TextSize = 15, TextXAlignment = MID })
		u.image = round(new("ImageLabel", { BackgroundTransparency = 1, Size = scale(1, 1) }, u.badge), 10)
		u.title = text(row, "", { Font = Enum.Font.BuilderSansBold, TextSize = 17 })
		u.text = text(row, "", { TextColor3 = Theme.Dim, TextSize = 14 })
		u.value = text(row, "", { AnchorPoint = V2(1, 0), Font = Enum.Font.BuilderSansBold, TextSize = 17, TextXAlignment = RIGHT })
		u.note = text(row, "", { AnchorPoint = V2(1, 0), TextColor3 = Theme.Dim, TextSize = 14, TextXAlignment = RIGHT })
		u.tag = round(text(row, "", { AnchorPoint = V2(1, 0.5), BackgroundTransparency = 0.84, Font = Enum.Font.BuilderSansBold, Size = offset(0, 22), AutomaticSize = Enum.AutomaticSize.X, TextSize = 13, TextTruncate = Enum.TextTruncate.None, TextXAlignment = MID }), 7)
		pad(u.tag, 8, 0, 8, 0)
		u.bar = round(frame(row, { BackgroundColor3 = Theme.Line, Visible = false }), 3)
		u.fill = round(frame(u.bar, { BackgroundColor3 = Theme.Accent, Size = scale(0, 1) }), 3)
		if opts.OnClick then
			local hit = button(row, { Size = scale(1, 1), ZIndex = 3 })
			hit.MouseEnter:Connect(function() if not u.on then tween(u.glow, 0.15, { BackgroundTransparency = 0.3 }) end end)
			hit.MouseLeave:Connect(function() if not u.on then tween(u.glow, 0.25, { BackgroundTransparency = 1 }) end end)
			hit.Activated:Connect(function() if shown[i] then fire(opts.OnClick, shown[i]) end end)
		end
		rows[i] = u
		return u
	end
	local function put(label, v) v = v ~= nil and tostring(v) or "" if label.Text ~= v then label.Text = v end end
	function h:Set(list)
		if self._dead then return end
		shown = list
		none.Visible = #list == 0
		for i = 1, math.max(#list, #rows) do
			local d, u = list[i], rows[i] or make(i)
			u.row.Visible = d ~= nil
			if d then
				local color = tone(d.Tone)
				local two, badge = d.Text ~= nil and d.Text ~= "", d.Badge ~= nil or d.Image ~= nil
				local left, right = badge and 60 or 16, (d.Value ~= nil or d.Note ~= nil) and 130 or 0
				local tall = (two and 56 or 44) + (d.Bar and 12 or 0)
				local tagged = d.Tag ~= nil and d.Tag ~= ""
				local room = right + (right > 0 and 24 or 16) + (tagged and 86 or 0)
				u.row.Size = UDim2.new(1, 0, 0, tall)
				u.badge.Visible, u.image.Visible = badge, d.Image ~= nil
				put(u.badgeText, d.Image == nil and d.Badge or "")
				if d.Image and u.image.Image ~= d.Image then u.image.Image = d.Image end
				u.badge.Position = UDim2.new(0, 14, 0, (two and 28 or 22))
				u.badgeText.TextColor3 = color or Theme.Text
				put(u.title, d.Title) put(u.text, d.Text) put(u.value, d.Value) put(u.note, d.Note)
				u.title.Position, u.title.Size = offset(left, two and 9 or 11), UDim2.new(1, -left - room, 0, 21)
				u.text.Position, u.text.Size = offset(left, 30), UDim2.new(1, -left - room, 0, 18)
				local pair = d.Note ~= nil and d.Note ~= ""
				u.value.Position, u.value.Size = UDim2.new(1, -16, 0, two and (pair and 9 or 18) or 11), offset(130, 21)
				u.note.Position, u.note.Size = UDim2.new(1, -16, 0, 30), offset(130, 18)
				u.value.TextColor3 = color or Theme.Text
				u.tag.Visible = tagged
				put(u.tag, d.Tag)
				u.tag.Position = UDim2.new(1, -(right + (right > 0 and 24 or 16)), 0, two and 28 or 22)
				local mark = tone(d.TagTone) or color or Theme.Dim
				u.tag.TextColor3, u.tag.BackgroundColor3 = mark, mark
				u.bar.Visible = d.Bar ~= nil
				if d.Bar then
					u.bar.Position, u.bar.Size = offset(left, tall - 15), UDim2.new(1, -left - 16, 0, 5)
					u.fill.BackgroundColor3 = color or Theme.Accent
					tween(u.fill, 0.4, { Size = scale(math.clamp(d.Bar, 0, 1), 1) })
				end
				u.on = d.On == true
				u.glow.BackgroundTransparency = u.on and 0 or u.glow.BackgroundTransparency == 0 and 1 or u.glow.BackgroundTransparency
			end
		end
	end
	h.SetText = function(self, v) none.Text = tostring(v) self:Set({}) end
	h:Set({})
	return h
end
function Tab:Button(opts)
	local row, label = self:_row(opts, 44)
	icon(row, "chevron", 17, { AnchorPoint = V2(1, 0.5), Position = UDim2.new(1, -16, 0.5, 0), Rotation = -90 })
	local hit = button(row, { Size = scale(1, 1) })
	press(hit, row)
	local h = handle(row, label)
	function h:Fire() fire(opts.Callback) end
	hit.Activated:Connect(function() h:Fire() end)
	return h
end
function Tab:Toggle(opts)
	local row, label = self:_row(opts, 74)
	local track = round(frame(row, { AnchorPoint = V2(1, 0.5), BackgroundColor3 = Theme.Line, Position = UDim2.new(1, -16, 0.5, 0), Size = offset(42, 24) }), 12)
	local knob = round(frame(track, { AnchorPoint = V2(0, 0.5), BackgroundColor3 = Theme.Dim, Position = UDim2.new(0, 3, 0.5, 0), Size = offset(18, 18) }), 9)
	local run, h = 0, handle(row, label)
	valued(self, h, opts, function(v) return v == true end, function(v)
		tween(track, 0.25, { BackgroundColor3 = v and Theme.Accent or Theme.Line })
		tween(knob, 0.35, { Position = UDim2.new(0, v and 21 or 3, 0.5, 0), BackgroundColor3 = v and Theme.Back or Theme.Dim }, "Back")
	end)
	function h:_changed()
		run = run + 1
		local mine = run
		fire(opts.Callback, self.Value, function() return run == mine and h.Value and not h._dead end)
	end
	function h:_off() if self.Value then self:Set(false) end end
	table.insert(self._window._toggles, h)
	button(row, { Size = scale(1, 1) }).Activated:Connect(function() h:Set(not h.Value) end)
	if h.Value then h:_changed() end
	return h
end
function Tab:Slider(opts)
	local min, max, step = opts.Min or 0, opts.Max or 100, opts.Step or 1
	local page = self._page
	local row, label, h = self:_row(opts, 250)
	local readout = round(text(row, "", { AnchorPoint = V2(1, 0.5), BackgroundColor3 = Theme.Well, BackgroundTransparency = 0, Position = UDim2.new(1, -16, 0.5, 0), Size = offset(74, 26), TextSize = 15, TextXAlignment = MID }), 7)
	local bar = round(frame(row, { AnchorPoint = V2(1, 0.5), BackgroundColor3 = Theme.Line, Position = UDim2.new(1, -104, 0.5, 0), Size = offset(136, 5) }), 3)
	local fill = round(frame(bar, { BackgroundColor3 = Theme.Accent, Size = scale(0, 1) }), 3)
	local knob = round(frame(bar, { AnchorPoint = CENTER, BackgroundColor3 = Theme.Accent, Position = scale(0, 0.5), Size = offset(14, 14) }), 1)
	h = valued(self, handle(row, label), opts, function(v)
		v = tonumber(v) or min
		return math.clamp(tonumber(string.format("%.4f", min + math.floor((v - min) / step + 0.5) * step)), min, max)
	end, function(v)
		local x = max > min and (v - min) / (max - min) or 0
		readout.Text = string.format("%g", v) .. (opts.Suffix or "")
		tween(fill, 0.15, { Size = scale(x, 1) })
		tween(knob, 0.15, { Position = scale(x, 0.5) })
	end)
	draggable(button(row, { AnchorPoint = V2(1, 0.5), Position = UDim2.new(1, -96, 0.5, 0), Size = offset(152, 34) }), function()
		page.ScrollingEnabled = false
		tween(knob, 0.2, { Size = offset(18, 18) })
	end, function(pos)
		local before = h.Value
		h:Set(min + math.clamp((pos.X - bar.AbsolutePosition.X) / bar.AbsoluteSize.X, 0, 1) * (max - min), true)
		if h.Value ~= before then h:_changed() end
	end, function()
		page.ScrollingEnabled = true
		tween(knob, 0.2, { Size = offset(14, 14) })
	end)
	return h
end
function Tab:Dropdown(opts)
	local options, open, items, h = opts.Options or {}, false, {}, nil
	local row, label, top = self:_row(opts, 200)
	local shown = text(row, "", { AnchorPoint = V2(1, 0), Position = UDim2.new(1, -42, 0, 0), Size = offset(150, top), TextColor3 = Theme.Dim, TextXAlignment = RIGHT })
	local arrow = icon(row, "chevron", 17, { AnchorPoint = V2(1, 0.5), Position = UDim2.new(1, -16, 0, top / 2) })
	local list = round(new("ScrollingFrame", {
		AutomaticCanvasSize = AUTO, BackgroundColor3 = Theme.Well, CanvasSize = NONE, Position = offset(14, top), ScrollBarImageColor3 = Theme.Line, ScrollBarThickness = 3, Size = UDim2.new(1, -28, 0, 0),
	}, row), 9)
	stack(list, 0)
	local function paint()
		for _, item in ipairs(items) do item.TextColor3 = h and item.Text == tostring(h.Value) and Theme.Text or Theme.Dim end
	end
	local function setOpen(v)
		open = v
		local height = math.min(math.max(#options, 1), 5) * 32
		list.Size = UDim2.new(1, -28, 0, height)
		tween(arrow, 0.3, { Rotation = v and 180 or 0 })
		tween(row, 0.3, { Size = UDim2.new(1, 0, 0, v and top + height + 14 or top) })
	end
	local function fillList()
		for _, item in ipairs(items) do item:Destroy() end
		table.clear(items)
		for i, option in ipairs(options) do
			local item = button(list, { LayoutOrder = i, Size = UDim2.new(1, 0, 0, 32), Text = tostring(option), TextXAlignment = LEFT })
			pad(item, 14, 0, 0, 0)
			item.Activated:Connect(function() h:Set(option) setOpen(false) end)
			items[i] = item
		end
		paint()
	end
	h = valued(self, handle(row, label), opts, function(v) return v ~= nil and table.find(options, v) and v or nil end, function(v)
		shown.Text = v ~= nil and tostring(v) or "None"
		paint()
	end)
	fillList()
	button(row, { Size = UDim2.new(1, 0, 0, top) }).Activated:Connect(function() setOpen(not open) end)
	function h:Refresh(newOptions) -- keeps the choice if it still exists
		if self._dead then return end
		local before = self.Value
		options = newOptions
		self:Set(before, true)
		fillList()
		if self.Value ~= before then self:_changed() end
		if open then setOpen(true) end
	end
	return h
end
function Tab:Input(opts)
	local row, label = self:_row(opts, 210)
	local box = field(row, { AnchorPoint = V2(1, 0.5), PlaceholderText = opts.Placeholder or "", Position = UDim2.new(1, -14, 0.5, 0), Size = offset(184, 30) })
	local h = valued(self, handle(row, label), opts, function(v) return v == nil and "" or tostring(v) end, function(v) box.Text = v end)
	box.FocusLost:Connect(function() if box.Text ~= h.Value then h:Set(box.Text) end end)
	return h
end
function Tab:Keybind(opts)
	local win = self._window
	local row, label = self:_row(opts, 130)
	local key = round(button(row, { AnchorPoint = V2(1, 0.5), AutomaticSize = Enum.AutomaticSize.X, BackgroundColor3 = Theme.Well, Position = UDim2.new(1, -16, 0.5, 0), Size = offset(34, 28), TextSize = 15 }), 7)
	pad(key, 11, 0, 11, 0)
	local line, listening = edge(key), false
	local h = valued(self, handle(row, label), opts, function(v)
		return typeof(v) == "EnumItem" and v ~= Enum.KeyCode.Unknown and v or nil
	end, function(v) key.Text = v and v.Name or "None" end)
	function h:_changed() fire(opts.Changed, self.Value) end
	key.Activated:Connect(function()
		listening, win._binding, key.Text = true, true, "Press a key"
		tween(line, 0.2, { Color = Theme.Accent })
	end)
	on(UIS.InputBegan, function(input, processed)
		if h._dead then return end
		if listening then
			if input.UserInputType ~= Enum.UserInputType.Keyboard then return end
			listening = false
			tween(line, 0.2, { Color = Theme.Line })
			task.defer(function() win._binding = false end)
			if input.KeyCode == Enum.KeyCode.Escape then h:Set(h.Value, true)
			elseif input.KeyCode == Enum.KeyCode.Backspace then h:Set(nil)
			else h:Set(input.KeyCode) end
		elseif not processed and not win._binding and h.Value and input.KeyCode == h.Value then
			fire(opts.Callback)
		end
	end)
	return h
end
function Tab:Color(opts)
	local open, picking, hue, sat, val = false, false, 0, 0, 1
	local page = self._page
	local row, label, top = self:_row(opts, 150)
	local hex = text(row, "", { AnchorPoint = V2(1, 0), Position = UDim2.new(1, -58, 0, 0), Size = offset(80, top), TextColor3 = Theme.Dim, TextSize = 15, TextXAlignment = RIGHT })
	local swatch = round(frame(row, { AnchorPoint = V2(1, 0.5), BackgroundColor3 = WHITE, Position = UDim2.new(1, -16, 0, top / 2), Size = offset(32, 22) }), 7)
	local square = round(button(row, { BackgroundColor3 = WHITE, Position = offset(16, top + 2), Size = UDim2.new(1, -66, 0, 116) }), 9)
	new("UIGradient", { Transparency = NumberSequence.new(0, 1) }, round(frame(square, { BackgroundColor3 = WHITE, Size = scale(1, 1) }), 9))
	new("UIGradient", { Rotation = 90, Transparency = NumberSequence.new(1, 0) }, round(frame(square, { BackgroundColor3 = Color3.new(), Size = scale(1, 1), ZIndex = 2 }), 9))
	local dot = round(frame(square, { AnchorPoint = CENTER, Size = offset(12, 12), ZIndex = 3 }), 1)
	edge(dot, WHITE).Thickness = 2
	local strip = round(button(row, { AnchorPoint = V2(1, 0), BackgroundColor3 = WHITE, Position = UDim2.new(1, -16, 0, top + 2), Size = offset(22, 116) }), 9)
	local stops = {}
	for i = 0, 6 do stops[i + 1] = ColorSequenceKeypoint.new(i / 6, Color3.fromHSV(i / 6 % 1, 1, 1)) end
	new("UIGradient", { Rotation = 90, Color = ColorSequence.new(stops) }, strip)
	local mark = round(frame(strip, { AnchorPoint = CENTER, BackgroundColor3 = WHITE, Size = UDim2.new(1, 6, 0, 4) }), 2)
	local h = valued(self, handle(row, label), opts, function(v)
		if type(v) == "string" then local ok, c = pcall(Color3.fromHex, v) v = ok and c or nil end
		return typeof(v) == "Color3" and v or WHITE
	end, function(v)
		if not picking then hue, sat, val = v:ToHSV() end
		swatch.BackgroundColor3, hex.Text, square.BackgroundColor3 = v, "#" .. v:ToHex():upper(), Color3.fromHSV(hue, 1, 1)
		dot.Position, mark.Position = scale(sat, 1 - val), scale(0.5, hue)
	end)
	square.Visible, strip.Visible = false, false
	local function pick() picking = true h:Set(Color3.fromHSV(hue, sat, val)) picking = false end
	local function lock() page.ScrollingEnabled = false end
	local function unlock() page.ScrollingEnabled = true end
	draggable(square, lock, function(pos)
		sat = math.clamp((pos.X - square.AbsolutePosition.X) / square.AbsoluteSize.X, 0, 1)
		val = 1 - math.clamp((pos.Y - square.AbsolutePosition.Y) / square.AbsoluteSize.Y, 0, 1)
		pick()
	end, unlock)
	draggable(strip, lock, function(pos)
		hue = math.clamp((pos.Y - strip.AbsolutePosition.Y) / strip.AbsoluteSize.Y, 0, 0.999)
		pick()
	end, unlock)
	button(row, { Size = UDim2.new(1, 0, 0, top) }).Activated:Connect(function()
		open = not open
		if open then square.Visible, strip.Visible = true, true end
		tween(row, 0.3, { Size = UDim2.new(1, 0, 0, open and top + 132 or top) })
		if not open then task.delay(0.3, function() if not open then square.Visible, strip.Visible = false, false end end) end
	end)
	return h
end
-- a chat box. opts: Hello, Placeholder, Ideas = { "..." }, Send = function(text) return reply end (may yield)
function Tab:Chat(opts)
	self._card = nil
	local wrap = round(frame(self._page, { BackgroundColor3 = Theme.Row, LayoutOrder = self:_next(), Size = UDim2.new(1, 0, 0, 382) }), 14)
	edge(wrap)
	local log = new("ScrollingFrame", { AutomaticCanvasSize = AUTO, BackgroundTransparency = 1, CanvasSize = NONE, Position = offset(14, 12), ScrollBarImageColor3 = Theme.Line, ScrollBarThickness = 3, Size = UDim2.new(1, -20, 1, -78) }, wrap)
	stack(log, 8)
	pad(log, 0, 0, 8, 4)
	local count, busy = 0, false
	local function bubble(message, mine, color)
		count = count + 1
		local line = frame(log, { AutomaticSize = AUTO, LayoutOrder = count, Size = UDim2.new(1, 0, 0, 0) })
		local b = round(text(line, message, {
			AnchorPoint = V2(mine and 1 or 0, 0), AutomaticSize = Enum.AutomaticSize.XY, BackgroundColor3 = mine and Theme.Accent or Theme.Hover, BackgroundTransparency = 0,
			Position = scale(mine and 1 or 0, 0), Size = NONE, TextColor3 = color or (mine and Theme.Back or Theme.Text), TextTruncate = Enum.TextTruncate.None, TextWrapped = true,
		}), 12)
		pad(b, 12, 8, 12, 8)
		new("UISizeConstraint", { MaxSize = V2(350, math.huge) }, b)
		task.defer(function() if log.Parent then tween(log, 0.3, { CanvasPosition = V2(0, math.max(0, log.AbsoluteCanvasSize.Y - log.AbsoluteWindowSize.Y)) }) end end)
		return b
	end
	bubble(opts.Hello or "Ask me anything.")
	local box = field(wrap, { AnchorPoint = V2(0, 1), PlaceholderText = opts.Placeholder or "Message", Position = UDim2.new(0, 14, 1, -14), Size = UDim2.new(1, -78, 0, 42), TextXAlignment = LEFT, TextSize = 16 })
	pad(box, 13, 0, 13, 0)
	local go = round(button(wrap, { AnchorPoint = V2(1, 1), BackgroundColor3 = Theme.Accent, Position = UDim2.new(1, -14, 1, -14), Size = offset(42, 42) }), 10)
	icon(go, "send", 18, { AnchorPoint = CENTER, ImageColor3 = Theme.Back, Position = scale(0.5, 0.5) })
	press(go, go)
	local h, ideas = handle(wrap, box), nil
	function h:Send(message)
		message = tostring(message):gsub("^%s+", ""):gsub("%s+$", ""):sub(1, 500)
		if busy or message == "" then return end
		busy = true
		if ideas then ideas:Destroy() ideas = nil end
		bubble(message, true)
		local wait = bubble("...")
		task.spawn(function()
			local n = 0
			while wait.Parent do n = n % 3 + 1 wait.Text = string.rep(".", n) task.wait(0.35) end
		end)
		task.spawn(function()
			local ok, reply, failed = pcall(opts.Send, message)
			if self._dead or not log.Parent then return end
			wait.Parent:Destroy()
			bubble(ok and tostring(reply) or "Something went wrong. Try again.", false, (not ok or failed) and Theme.Bad or nil)
			busy = false
		end)
	end
	if opts.Ideas then
		count = count + 1
		ideas = frame(log, { AutomaticSize = AUTO, LayoutOrder = count, Size = UDim2.new(1, 0, 0, 0) })
		stack(ideas, 6)
		for i, idea in ipairs(opts.Ideas) do
			local chip = round(button(ideas, { AutomaticSize = Enum.AutomaticSize.X, BackgroundColor3 = Theme.Row, LayoutOrder = i, Size = offset(0, 32), Text = idea, TextColor3 = Theme.Dim, TextSize = 15 }), 10)
			pad(chip, 12, 0, 12, 0)
			edge(chip)
			chip.Activated:Connect(function() h:Send(idea) end)
		end
	end
	local function submit() local t = box.Text box.Text = "" h:Send(t) end
	go.Activated:Connect(submit)
	box.FocusLost:Connect(function(enter) if enter then submit() end end)
	return h
end

---------------------------------------------------------------- window
local Window = {}
Window.__index = Window
local SIDE, TOP = 188, 72
function UI:Window(opts)
	opts = opts or {}
	local w, h = opts.Width or 720, opts.Height or 480
	local p = panel(w, h, 16)
	local win = setmetatable({ Title = opts.Title or "Port0", _p = p, _tabs = {}, _toggles = {}, _flags = {}, _rows = {}, _onClose = opts.OnClose, _open = false }, Window)
	p.root.Name = "Window"
	frame(p.body, { BackgroundColor3 = Theme.Line, Position = offset(SIDE, 0), Size = UDim2.new(0, 1, 1, 0) })
	local side = frame(p.body, { BackgroundColor3 = Theme.Side, Size = UDim2.new(0, SIDE, 1, 0) })
	self:Wordmark(side, 21, { Position = offset(22, 26) })
	win._list = new("ScrollingFrame", { BackgroundTransparency = 1, CanvasSize = NONE, Position = offset(12, TOP + 6), ScrollBarThickness = 0, Size = UDim2.new(1, -24, 1, -TOP - 82) }, side)
	win._pill = round(frame(win._list, { BackgroundColor3 = Theme.Hover, Size = UDim2.new(1, 0, 0, 38), Visible = false }), 10)
	round(frame(win._pill, { AnchorPoint = V2(0, 0.5), BackgroundColor3 = Theme.Accent, Position = UDim2.new(0, 0, 0.5, 0), Size = offset(3, 18) }), 2)
	local me = frame(side, { AnchorPoint = V2(0, 1), Position = UDim2.new(0, 12, 1, -12), Size = UDim2.new(1, -24, 0, 52) })
	avatar(me, 36, { Position = offset(8, 8) })
	edge(round(frame(me, { BackgroundColor3 = Theme.Good, Position = offset(34, 34), Size = offset(10, 10) }), 1), Theme.Back).Thickness = 2
	text(me, LocalPlayer.DisplayName, { Font = Enum.Font.BuilderSansBold, Position = offset(54, 8), Size = UDim2.new(1, -56, 0, 18), TextSize = 15 })
	text(me, "@" .. LocalPlayer.Name, { Position = offset(54, 26), Size = UDim2.new(1, -56, 0, 16), TextColor3 = Theme.Dim, TextSize = 14 })

	local top = frame(p.body, { Active = true, Size = UDim2.new(1, 0, 0, TOP) })
	win._heading = text(top, "", { Font = HEAD, Position = offset(SIDE + 22, 14), Size = UDim2.new(1, -SIDE - 300, 0, 26), TextSize = 22 })
	win._info = text(top, opts.Subtitle or "", { Position = offset(SIDE + 22, 40), Size = UDim2.new(1, -SIDE - 300, 0, 18), TextColor3 = Theme.Dim, TextSize = 15 })
	win._subtitle = opts.Subtitle or ""
	local from, start
	draggable(top, function(pos) from, start = pos, p.root.Position end, function(pos)
		local d = pos - from
		tween(p.root, 0.1, { Position = UDim2.new(start.X.Scale, start.X.Offset + d.X, start.Y.Scale, start.Y.Offset + d.Y) }, "Quad")
	end)
	local search = field(top, { AnchorPoint = V2(1, 0.5), PlaceholderText = "Search", Position = UDim2.new(1, -96, 0.5, 0), Size = offset(160, 34), TextXAlignment = LEFT })
	pad(search, 34, 0, 10, 0)
	icon(search, "search", 15, { AnchorPoint = V2(0, 0.5), Position = UDim2.new(0, -22, 0.5, 0) })
	search:GetPropertyChangedSignal("Text"):Connect(function() win:_search(search.Text) end)
	local function topButton(name, x, fn)
		local b = round(button(top, { AnchorPoint = V2(1, 0.5), BackgroundColor3 = Theme.Hover, BackgroundTransparency = 1, Name = name, Position = UDim2.new(1, x, 0.5, 0), Size = offset(34, 34) }), 9)
		local pic = icon(b, name, 17, { AnchorPoint = CENTER, Position = scale(0.5, 0.5) })
		b.MouseEnter:Connect(function() tween(b, 0.2, { BackgroundTransparency = 0 }) tween(pic, 0.2, { ImageColor3 = Theme.Text }) end)
		b.MouseLeave:Connect(function() tween(b, 0.2, { BackgroundTransparency = 1 }) tween(pic, 0.2, { ImageColor3 = Theme.Dim }) end)
		b.Activated:Connect(fn)
	end
	topButton("x", -14, function() win:Close() end)
	topButton("minus", -52, function() win:Minimize() end)
	win._content = new("CanvasGroup", { BackgroundTransparency = 1, Position = offset(SIDE + 20, TOP), Size = UDim2.new(1, -SIDE - 28, 1, -TOP - 8) }, p.body)

	-- the round P you get when you minimize: drag it anywhere, click it to open the menu again
	local spot = UI._iconSpot or V2(18, 150)
	local bubble = round(button(Screen, { BackgroundColor3 = Theme.Back, Name = "Reopen", Position = offset(spot.X, spot.Y), Size = offset(56, 56), Visible = false, ZIndex = 5 }), 28)
	win._reopen = bubble
	-- a few snowflakes, leaves, hearts or eggs, whatever the theme has, slowly falling behind the menu
	local fall = LOOKS[UI.Look].Fall
	if fall then
		local sky = frame(p.body, { Name = "Sky", Size = scale(1, 1), ZIndex = 0 })
		local bits = {}
		for i = 1, 16 do
			local size, color = math.random(4, 8), fall[2][i % #fall[2] + 1]
			local bit
			if fall[1] == "round" or fall[1] == "egg" or fall[1] == "square" then
				bit = round(frame(sky, { BackgroundColor3 = color, BackgroundTransparency = 0.55, Size = fall[1] == "egg" and offset(size + 3, size + 7) or offset(size, size), ZIndex = 0 }), fall[1] == "square" and 1 or 20)
			else bit = text(sky, fall[1], { Size = offset(18, 18), TextColor3 = color, TextSize = size + 9, TextTransparency = 0.45, TextXAlignment = MID, ZIndex = 0 }) end
			bits[i] = { o = bit, x = math.random(), y = math.random(), v = 0.02 + math.random() * 0.035, s = math.random() * 6 }
		end
		on(RunService.Heartbeat, function(dt)
			if not win._open then return end
			for _, b in ipairs(bits) do
				b.y = b.y + b.v * dt
				if b.y > 1.03 then b.y, b.x = -0.03, math.random() end
				b.o.Position = scale(b.x + math.sin(os.clock() * 0.6 + b.s) * 0.012, b.y)
				b.o.Rotation = fall[1] ~= "round" and math.sin(os.clock() * 0.8 + b.s) * 35 or 0
			end
		end)
	end
	soft(bubble)
	local ring = edge(bubble)
	ring.Thickness = 1.5
	win._bubbleZoom = new("UIScale", { Scale = 0 }, bubble)
	self:Mark(bubble, 28, { AnchorPoint = CENTER, Position = UDim2.new(0.5, 1, 0.5, 0), ZIndex = 6 })
	bubble.MouseEnter:Connect(function() tween(ring, 0.2, { Color = Theme.Accent }) end)
	bubble.MouseLeave:Connect(function() tween(ring, 0.3, { Color = Theme.Line }) end)
	local grab, base, moved
	draggable(bubble, function(pos) grab, base, moved = pos, spot, false end, function(pos)
		local d = pos - grab
		if not moved and V2(d.X, d.Y).Magnitude < 6 then return end -- a click with a shaky hand is still a click
		moved = true
		local view = Screen.AbsoluteSize
		spot = V2(math.clamp(base.X + d.X, 6, math.max(6, view.X - 62)), math.clamp(base.Y + d.Y, 6, math.max(6, view.Y - 62)))
		UI._iconSpot = spot
		bubble.Position = offset(spot.X, spot.Y)
	end, function() if not moved then win:Show(true) end end)
	local key = opts.Key or Enum.KeyCode.RightShift
	on(UIS.InputBegan, function(input, processed)
		if not win._closed and not processed and not win._binding and input.KeyCode == key then win:Show() end
	end)
	windows[#windows + 1] = win
	win:Show(true)
	return win
end
function Window:IsOpen() return self._open and not self._closed end
function Window:Minimize() self:Show(false, true) end
function Window:Show(visible, icon) -- icon: leave the round P behind. Phones always get it, they have no RightShift
	if self._closed then return end
	if visible == nil then visible = not self:IsOpen() end
	local bubble = not visible and (icon or UIS.TouchEnabled)
	if bubble then
		self._reopen.Visible = true
		tween(self._bubbleZoom, 0.4, { Scale = 1 }, "Back")
	else
		self._reopen.Visible, self._bubbleZoom.Scale = false, 0
	end
	if self._open == visible then return end
	self._open = visible
	self._p.show(visible)
end
function Window:Tab(name, iconName, info)
	local page = new("ScrollingFrame", {
		AutomaticCanvasSize = AUTO, BackgroundTransparency = 1, CanvasSize = NONE, Name = name, ScrollBarImageColor3 = Theme.Line, ScrollBarThickness = 3, Size = scale(1, 1), Visible = false,
	}, self._content)
	stack(page, 12)
	pad(page, 2, 2, 12, 12)
	local index = #self._tabs + 1
	local b = button(self._list, { Position = offset(0, (index - 1) * 42), Size = UDim2.new(1, 0, 0, 38), ZIndex = 2 })
	local pic = icon(b, iconName or "home", 18, { AnchorPoint = V2(0, 0.5), Position = UDim2.new(0, 12, 0.5, 0), ZIndex = 2 })
	local label = text(b, name, { Position = offset(40, 0), Size = UDim2.new(1, -44, 1, 0), TextColor3 = Theme.Dim, ZIndex = 2 })
	self._list.CanvasSize = offset(0, index * 42)
	local tab = setmetatable({ Name = name, _info = info, _window = self, _page = page, _icon = pic, _label = label, _order = 0, _y = (index - 1) * 42 }, Tab)
	self._tabs[index] = tab
	b.MouseEnter:Connect(function() tween(label, 0.2, { TextColor3 = Theme.Text }) end)
	b.MouseLeave:Connect(function() if self._current ~= tab then tween(label, 0.2, { TextColor3 = Theme.Dim }) end end)
	b.Activated:Connect(function() self:Select(tab) end)
	if index == 1 then self:Select(tab) end
	return tab
end
function Window:Select(tab)
	if self._current == tab then return end
	self._current = tab
	for _, other in ipairs(self._tabs) do
		local active = other == tab
		other._page.Visible = active
		tween(other._label, 0.25, { TextColor3 = active and Theme.Text or Theme.Dim })
		tween(other._icon, 0.25, { ImageColor3 = active and Theme.Text or Theme.Dim })
	end
	self._heading.Text = tab.Name
	self._info.Text = tab._info or self._subtitle
	self._pill.Visible = true
	tween(self._pill, 0.35, { Position = offset(0, tab._y) })
	tab._page.Position = offset(0, 16)
	tween(tab._page, 0.4, { Position = NONE })
	self._content.GroupTransparency = 1
	tween(self._content, 0.25, { GroupTransparency = 0 }, "Quad")
end
-- hides rows that don't match and jumps to the first tab that has one
function Window:_search(query)
	query = query:lower():gsub("^%s+", ""):gsub("%s+$", "")
	local hits, first, groups = {}, nil, {}
	for _, e in ipairs(self._rows) do
		if e.row.Parent then
			local match = query == "" or e.find:find(query, 1, true) ~= nil
			e.row.Visible = match
			groups[e.group] = groups[e.group] or match
			if match then hits[e.tab] = true end
		end
	end
	for group, any in pairs(groups) do group.wrap.Visible = any end
	for _, tab in ipairs(self._tabs) do first = first or (hits[tab] and tab) end
	if query ~= "" and first and not hits[self._current] then self:Select(first) end
end
function Window:Close(instant)
	if self._closed then return end
	for _, t in ipairs(self._toggles) do if not t._dead then t:_off() end end
	self._closed, self._open = true, false
	for flag, h in pairs(self._flags) do
		h._dead = true
		if UI.Flags[flag] == h then UI.Flags[flag] = nil end
	end
	fire(self._onClose)
	local function finish()
		self._p.root:Destroy()
		self._reopen:Destroy()
		for _, win in ipairs(windows) do if not win._closed then return end end
		UI:Destroy()
	end
	if instant then finish() else self._p.show(false) task.delay(0.28, finish) end
end

---------------------------------------------------------------- Extras: a tab with things that help in any game
-- It only changes what you see on your own screen, plus staying connected and rejoining.
function UI:Extras(win, opts) -- opts: NoBar, Resume = code that starts the script again after a rejoin
	opts = opts or {}
	local Lighting, CAS = game:GetService("Lighting"), game:GetService("ContextActionService")
	local tab = win:Tab("Extras", "gamepad", "Handy in every game. Only you see these")
	local info = tab:Stats({ "FPS", "Ping", "Players", "Time here" })
	local began, frames, since = os.clock(), 0, os.clock()
	on(RunService.Heartbeat, function()
		frames = frames + 1
		local now = os.clock()
		if win._closed or now - since < 1 then return end
		local ok, ping = pcall(function() return game:GetService("Stats").Network.ServerStatsItem["Data Ping"]:GetValue() end)
		local mins = math.floor((now - began) / 60)
		info:Set("FPS", math.floor(frames / (now - since) + 0.5))
		info:Set("Ping", ok and math.floor(ping + 0.5) .. " ms" or "?")
		info:Set("Players", #game:GetService("Players"):GetPlayers() .. " of " .. game:GetService("Players").MaxPlayers)
		info:Set("Time here", mins >= 60 and math.floor(mins / 60) .. "h " .. mins % 60 .. "m" or mins .. " min")
		frames, since = 0, now
	end)

	-- remembers what something was, changes it, and puts it back later
	local function changer()
		local old = {}
		return function(obj, prop, value)
			local ok, was = pcall(function() return obj[prop] end)
			if not ok or was == value then return end
			old[obj] = old[obj] or {}
			if old[obj][prop] == nil then old[obj][prop] = { was } end
			pcall(function() obj[prop] = value end)
		end, function()
			for obj, props in pairs(old) do for prop, was in pairs(props) do pcall(function() obj[prop] = was[1] end) end end
			old = {}
		end
	end
	local news = self.Release
	tab:Card({}):Set({ Tag = "Season " .. news.Season .. ", version " .. news.Version .. " of " .. news.Of, Tone = "info", Title = news.Name, Text = table.concat(news.News, "\n"), Bar = news.Version / news.Of })
	tab:Dropdown({ Name = "Theme", Info = "By date changes it for Christmas, Halloween, Easter and more", Options = self.Looks, Default = self.LookPick, Callback = function(v)
		if not v or v == self.LookPick then return end
		self.LookPick = v
		pcall(function() if not isfolder("Port0") then makefolder("Port0") end writefile("Port0/theme.txt", v) end)
		UI:Notify({ Title = "Theme: " .. v, Text = "You'll see it the next time you start the script." })
	end })
	tab:Section("See better")
	local bright, dark = changer()
	tab:Toggle({ Name = "Full bright", Info = "No more dark places", Flag = "XBright", Callback = function(v, active)
		if not v then return dark() end
		task.spawn(function()
			while active() do -- games with day and night keep changing it back
				bright(Lighting, "Ambient", rgb(178, 178, 178)) bright(Lighting, "OutdoorAmbient", rgb(178, 178, 178))
				bright(Lighting, "Brightness", 2) bright(Lighting, "GlobalShadows", false) bright(Lighting, "ExposureCompensation", 0.2)
				task.wait(0.5)
			end
		end)
	end })
	local clear, foggy = changer()
	tab:Toggle({ Name = "No fog", Flag = "XFog", Callback = function(v, active)
		if not v then return foggy() end
		task.spawn(function()
			while active() do
				clear(Lighting, "FogEnd", 1e6) clear(Lighting, "FogStart", 1e6)
				for _, a in ipairs(Lighting:GetChildren()) do if a:IsA("Atmosphere") then clear(a, "Density", 0) clear(a, "Haze", 0) end end
				task.wait(0.5)
			end
		end)
	end })
	local dot
	tab:Toggle({ Name = "Crosshair", Info = "A small dot in the middle", Flag = "XCross", Callback = function(v)
		if dot then dot:Destroy() dot = nil end
		if v then
			dot = round(frame(Screen, { AnchorPoint = CENTER, BackgroundColor3 = WHITE, Position = scale(0.5, 0.5), Size = offset(6, 6) }), 3)
			new("UIStroke", { Color = Color3.new(), Thickness = 1.5 }, dot)
		end
	end })
	if not opts.NoBar then
		local bar
		tab:Toggle({ Name = "FPS and ping bar", Flag = "XBar", Callback = function(v)
			if v and not bar then bar = UI:Status() end
			if bar then bar:SetVisible(v) end
		end })
	end
	local lite, full = changer()
	tab:Toggle({ Name = "FPS boost", Info = "Switches off shadows, smoke, sparks and blur", Flag = "XBoost", Callback = function(v, active)
		if not v then return full() end
		task.spawn(function()
			lite(Lighting, "GlobalShadows", false)
			for _, list in ipairs({ Lighting:GetDescendants(), workspace:GetDescendants() }) do
				for i, d in ipairs(list) do
					if not active() then return end
					if d:IsA("ParticleEmitter") or d:IsA("Trail") or d:IsA("Smoke") or d:IsA("Fire") or d:IsA("Sparkles") or d:IsA("PostEffect") then lite(d, "Enabled", false) end
					if i % 1500 == 0 then task.wait() end
				end
			end
		end)
	end })

	tab:Section("Free camera", "Look around without moving. WASD to fly, E and Q for up and down, Shift is faster, hold right mouse to look.")
	local speed = 60
	local KEYS = { W = Vector3.new(0, 0, -1), S = Vector3.new(0, 0, 1), A = Vector3.new(-1, 0, 0), D = Vector3.new(1, 0, 0), E = Vector3.new(0, 1, 0), Q = Vector3.new(0, -1, 0) }
	local before
	local function camOff()
		pcall(function() RunService:UnbindFromRenderStep("Port0Cam") end)
		CAS:UnbindAction("Port0Cam")
		local cam = workspace.CurrentCamera
		if before and cam then cam.CameraType, cam.CFrame = before[1], before[2] end
		if before then UIS.MouseBehavior = Enum.MouseBehavior.Default end
		before = nil
	end
	tab:Toggle({ Name = "Free camera", Callback = function(v)
		camOff()
		if not v then return end
		local cam = workspace.CurrentCamera
		before = { cam.CameraType, cam.CFrame }
		local spot, pitch, yaw = cam.CFrame.Position, cam.CFrame:ToOrientation()
		local codes = { Enum.KeyCode.Space, Enum.KeyCode.LeftShift }
		for name in pairs(KEYS) do codes[#codes + 1] = Enum.KeyCode[name] end
		CAS:BindActionAtPriority("Port0Cam", function() return Enum.ContextActionResult.Sink end, false, 10000, unpack(codes)) -- so your character stays put
		RunService:BindToRenderStep("Port0Cam", Enum.RenderPriority.Last.Value, function(dt)
			local c = workspace.CurrentCamera
			local looking = UIS:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
			UIS.MouseBehavior = looking and Enum.MouseBehavior.LockCurrentPosition or Enum.MouseBehavior.Default
			if looking then
				local d = UIS:GetMouseDelta()
				pitch, yaw = math.clamp(pitch - d.Y * 0.005, -1.5, 1.5), yaw - d.X * 0.005
			end
			local go = Vector3.zero
			if not UIS:GetFocusedTextBox() then for name, dir in pairs(KEYS) do if UIS:IsKeyDown(Enum.KeyCode[name]) then go = go + dir end end end
			local turn = CFrame.fromOrientation(pitch, yaw, 0)
			if go.Magnitude > 0 then spot = spot + turn:VectorToWorldSpace(go.Unit) * dt * speed * (UIS:IsKeyDown(Enum.KeyCode.LeftShift) and 4 or 1) end
			c.CameraType = Enum.CameraType.Scriptable
			c.CFrame = CFrame.new(spot) * turn
		end)
	end })
	tab:Slider({ Name = "Camera speed", Min = 10, Max = 300, Step = 10, Default = 60, Flag = "XCamSpeed", Callback = function(n) speed = n end })

	local mine, code = pcall(function() return isfile("Port0/admin.lua") and readfile("Port0/admin.lua") end)
	if mine and code then -- only on the owner's PC: the file isn't online anywhere, and it checks the account itself
	tab:Section("Owner")
	tab:Button({ Name = "Open admin commands", Info = "Only on your account. Press ; to type a command", Callback = function()
		task.spawn(function()
			local ok, why = pcall(function()
				assert(loadstring(code))()
				if not env.Port0Admin then error("This only works on the owner's account.", 0) end
			end)
			if not ok then UI:Notify({ Title = "Couldn't open the commands", Text = tostring(why) }) end
		end)
	end })
	end
	tab:Section("Connection")
	local afk
	tab:Toggle({ Name = "Stay connected", Info = "Roblox won't kick you for being idle", Flag = "XAfk", Callback = function(v)
		if afk then afk:Disconnect() afk = nil end
		if v then
			afk = LocalPlayer.Idled:Connect(function()
				local user = game:GetService("VirtualUser")
				pcall(function() user:CaptureController() user:ClickButton2(V2()) end)
			end)
		end
	end })
	local Teleport = game:GetService("TeleportService")
	local function leave(fn)
		local queue = queue_on_teleport or queueonteleport
		if queue and opts.Resume then pcall(queue, "repeat task.wait(1) until game:IsLoaded() and game:GetService('Players').LocalPlayer\ntask.wait(8)\n" .. opts.Resume) end
		return pcall(fn)
	end
	local back
	tab:Toggle({ Name = "Come back after a disconnect", Info = "Joins again by itself when you get kicked out", Flag = "XBack", Callback = function(v)
		if back then back:Disconnect() back = nil end
		if v then
			local going = false
			back = game:GetService("GuiService").ErrorMessageChanged:Connect(function(message)
				if going or message == "" then return end
				going = true
				for _ = 1, 20 do -- your internet may need a while too
					task.wait(8)
					leave(function() Teleport:Teleport(opts.Place or game.PlaceId, LocalPlayer) end)
					task.wait(22)
				end
				going = false
			end)
		end
	end })
	local hop = 0
	tab:Button({ Name = "Go to another server", Info = "Press twice", Callback = function()
		if os.clock() - hop > 5 then hop = os.clock() UI:Notify({ Title = "Press it again to switch server" }) return end
		local ok = leave(function() Teleport:Teleport(opts.Place or game.PlaceId, LocalPlayer) end)
		UI:Notify({ Title = ok and "Finding another server" or "Couldn't switch server" })
	end })
	local asked = 0
	tab:Button({ Name = "Rejoin this server", Info = "Press twice. Handy when the game bugs out", Callback = function()
		if os.clock() - asked > 5 then asked = os.clock() UI:Notify({ Title = "Press it again to rejoin" }) return end
		local ok = leave(function() Teleport:TeleportToPlaceInstance(game.PlaceId, game.JobId, LocalPlayer) end)
		UI:Notify({ Title = ok and "Rejoining" or "Couldn't rejoin" })
	end })
	return tab
end

---------------------------------------------------------------- progress screen for farming while you're away
-- h = UI:Away({ Title = "Build an AI" }). h:Show(true) covers the game and switches its 3D view off, so your PC stays cool.
-- h:Set({ Status, Tone, Big = { "text", "label" }, Stats = { { "Name", "value", tone } }, Bar = 0-1, Note })
function UI:Away(opts)
	opts = opts or {}
	-- its own layer, over everything: also under Roblox's top bar, where the game's own text would shine through
	local layer = new("ScreenGui", { Name = "Port0Away", ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 55, IgnoreGuiInset = true, Enabled = false }, Screen.Parent)
	pcall(function() layer.ScreenInsets = Enum.ScreenInsets.None layer.ClipToDeviceSafeArea = false end)
	Screen.Destroying:Connect(function() layer:Destroy() end)
	local cover = frame(layer, { Active = true, BackgroundColor3 = Theme.Back, Size = scale(1, 1) })
	local mid = frame(cover, { AnchorPoint = CENTER, AutomaticSize = AUTO, Position = scale(0.5, 0.48), Size = offset(560, 0) })
	local list = stack(mid, 0)
	list.HorizontalAlignment = Enum.HorizontalAlignment.Center
	local fit = new("UIScale", {}, mid)
	local function size() fit.Scale = math.clamp(math.min(layer.AbsoluteSize.X / 640, layer.AbsoluteSize.Y / 640), 0.4, 1.3) end
	on(layer:GetPropertyChangedSignal("AbsoluteSize"), size)
	size()
	local order = 0
	local function nextUp() order = order + 1 return order end
	local function gap(px) frame(mid, { LayoutOrder = nextUp(), Size = offset(1, px) }) end
	local function line(tall, props) return text(mid, "", merge({ LayoutOrder = nextUp(), Size = UDim2.new(1, 0, 0, tall), TextXAlignment = MID }, props)) end
	self:Mark(mid, 30, { LayoutOrder = nextUp() })
	gap(26)
	local big = line(66, { Font = HEAD, TextSize = 64 })
	gap(6)
	local bigName = line(22, { TextColor3 = Theme.Dim, TextSize = 17 })
	gap(18)
	local status = line(24, { Font = Enum.Font.BuilderSansBold, TextSize = 18 })
	gap(34)
	local meter = frame(mid, { LayoutOrder = nextUp(), Size = UDim2.new(1, 0, 0, 58), Visible = false })
	local meterName = text(meter, "", { Size = UDim2.new(0.7, 0, 0, 18), TextColor3 = Theme.Dim, TextSize = 15 })
	local meterValue = text(meter, "", { AnchorPoint = V2(1, 0), Font = Enum.Font.BuilderSansBold, Position = scale(1, 0), Size = UDim2.new(0.3, 0, 0, 18), TextSize = 15, TextXAlignment = Enum.TextXAlignment.Right })
	local bar = round(frame(meter, { BackgroundColor3 = Theme.Line, Position = offset(0, 27), Size = UDim2.new(1, 0, 0, 5) }), 3)
	local fill = round(frame(bar, { BackgroundColor3 = Theme.Accent, Size = scale(0, 1) }), 3)
	local grid = frame(mid, { LayoutOrder = nextUp(), Size = UDim2.new(1, 0, 0, 0) })
	local back = round(button(cover, { AnchorPoint = V2(0.5, 1), BackgroundTransparency = 1, Font = Enum.Font.BuilderSansMedium, Position = UDim2.new(0.5, 0, 1, -34), Size = offset(170, 38), Text = "Show the game", TextColor3 = Theme.Dim, TextSize = 16 }), 10)
	edge(back)
	on(back.MouseEnter, function() tween(back, 0.15, { TextColor3 = Theme.Text }) end)
	on(back.MouseLeave, function() tween(back, 0.15, { TextColor3 = Theme.Dim }) end)
	local tiles, h, shown = {}, {}, false
	local function put(label, v) v = v and tostring(v) or "" if label.Text ~= v then label.Text = v end end
	function h:Set(d) -- Big = { number, what it is }, Status, Tone, Bar = 0..1, BarName, Stats = up to six { name, value, tone }
		if not shown then return end
		put(big, d.Big and d.Big[1]) put(bigName, d.Big and d.Big[2]) put(status, d.Status)
		status.TextColor3 = tone(d.Tone) or Theme.Text
		meter.Visible = d.Bar ~= nil
		if d.Bar then
			local share = math.clamp(d.Bar, 0, 1)
			put(meterName, d.BarName) put(meterValue, math.floor(share * 100 + 0.5) .. "%")
			tween(fill, 0.4, { Size = scale(share, 1) })
		end
		local stats = d.Stats or {}
		grid.Size = UDim2.new(1, 0, 0, math.ceil(#stats / 3) * 74)
		for i = 1, math.max(#stats, #tiles) do
			if not tiles[i] then -- two quiet rows of three, a thin line above each row
				local col, row = (i - 1) % 3, math.floor((i - 1) / 3)
				local t = frame(grid, { Position = UDim2.new(col / 3, 0, 0, row * 74), Size = UDim2.new(1 / 3, 0, 0, 74) })
				frame(t, { BackgroundColor3 = Theme.Line, Size = UDim2.new(1, 0, 0, 1) })
				tiles[i] = { box = t, name = text(t, "", { Position = offset(0, 15), Size = UDim2.new(1, -12, 0, 16), TextColor3 = Theme.Dim, TextSize = 14 }), value = text(t, "", { Font = Enum.Font.BuilderSansBold, Position = offset(0, 34), Size = UDim2.new(1, -12, 0, 24), TextSize = 21 }) }
			end
			local c = stats[i]
			tiles[i].box.Visible = c ~= nil
			if c then put(tiles[i].name, c[1]) put(tiles[i].value, c[2]) tiles[i].value.TextColor3 = tone(c[3]) or Theme.Text end
		end
	end
	function h:IsShown() return shown end
	function h:Show(v)
		v = v == true
		if shown == v then return end
		shown, layer.Enabled = v, v
		pcall(function() RunService:Set3dRenderingEnabled(not v) end)
	end
	back.Activated:Connect(function() if opts.OnHide then opts.OnHide() else h:Show(false) end end)
	self._away = h
	return h
end

---------------------------------------------------------------- the owner's AI
-- Keys are never in this code. They're read from Port0/ai-keys.txt in the executor's own folder (one key a line), so only
-- a PC with that file has the AI tab. If the first AI fails, the next one answers.
local function openAI(name, start, model, base, pick, extra) -- most of them speak the same language
	return { Name = name, Fits = function(key) return key:sub(1, #start) == start end, Model = model, List = base .. "/models",
		Head = function(key) return { ["Authorization"] = "Bearer " .. key } end,
		Ask = function(use, rules, talk)
			local all = { { role = "system", content = rules } }
			for _, m in ipairs(talk) do all[#all + 1] = m end
			local body = { model = use, messages = all }
			for k, v in pairs(extra or {}) do body[k] = v end
			return base .. "/chat/completions", body
		end,
		Read = function(d) return d.choices[1].message.content end,
		Pick = function(d) for _, m in ipairs(d.data) do if pick(m.id) then return m.id end end end }
end
local AIS = {
	openAI("Groq", "gsk_", "openai/gpt-oss-120b", "https://api.groq.com/openai/v1", function(id) return id:find("gpt%-oss") or id:find("qwen") or id:find("llama") end, { max_completion_tokens = 2000, response_format = { type = "json_object" } }),
	{ Name = "Gemini", Fits = function(key) return key:sub(1, 3) == "AQ." or key:sub(1, 4) == "AIza" end, Model = "gemini-3.6-flash", List = "https://generativelanguage.googleapis.com/v1beta/models?pageSize=200",
		Head = function(key) return { ["x-goog-api-key"] = key } end,
		Ask = function(model, rules, talk)
			local all = {}
			for _, m in ipairs(talk) do all[#all + 1] = { role = m.role == "assistant" and "model" or "user", parts = { { text = m.content } } } end
			return "https://generativelanguage.googleapis.com/v1beta/models/" .. model .. ":generateContent", { systemInstruction = { parts = { { text = rules } } }, contents = all, generationConfig = { maxOutputTokens = 4000, responseMimeType = "application/json" } }
		end,
		Read = function(d) local t = "" for _, part in ipairs(d.candidates[1].content.parts) do if part.text and not part.thought then t = t .. part.text end end return t end,
		Pick = function(d) for _, m in ipairs(d.models) do if m.name:find("flash") and not m.name:find("image") and not m.name:find("live") and not m.name:find("tts") and table.find(m.supportedGenerationMethods or {}, "generateContent") then return (m.name:gsub("^models/", "")) end end end },
	openAI("Cerebras", "csk-", "gpt-oss-120b", "https://api.cerebras.ai/v1", function(id) return id:find("gpt%-oss") or id:find("qwen") or id:find("llama") end, { max_completion_tokens = 2000 }),
	openAI("OpenRouter", "sk-or-", "openai/gpt-oss-120b:free", "https://openrouter.ai/api/v1", function(id) return id:sub(-5) == ":free" end, { max_tokens = 2000 }),
}
local function aiKeys()
	local list = {}
	local ok, file = pcall(function() return isfile("Port0/ai-keys.txt") and readfile("Port0/ai-keys.txt") or "" end)
	for _, ai in ipairs(ok and AIS or {}) do -- always Groq first, whatever order the lines are in
		for line in file:gmatch("[^\r\n]+") do
			local key = line:gsub("%s+", "")
			if ai.Fits(key) then list[#list + 1] = { ai = ai, key = key } end
		end
	end
	return list
end
function UI:HasAI() return #aiKeys() > 0 end
function UI:AskAI(rules, talk) -- returns the answer and which AI gave it, or nil and why not
	local ask, why = request or http_request, "There's no key in Port0/ai-keys.txt."
	local function web(ai, key, url, body)
		local head = ai.Head(key)
		head["Content-Type"] = "application/json"
		local ok, r = pcall(ask, { Url = url, Method = body and "POST" or "GET", Headers = head, Body = body and Http:JSONEncode(body) or nil })
		if not ok or type(r) ~= "table" then return nil, 0 end
		local good, data = pcall(Http.JSONDecode, Http, r.Body)
		return good and data or nil, r.StatusCode
	end
	for _, k in ipairs(aiKeys()) do
		local ai = k.ai
		for _ = 1, 2 do
			local url, body = ai.Ask(ai.Model, rules, talk)
			local data, code = web(ai, k.key, url, body)
			local ok, answer = pcall(ai.Read, data)
			if code == 200 and ok and type(answer) == "string" and answer ~= "" then return answer, ai.Name end
			why = ai.Name .. ((code == 401 or code == 403) and " refused the key" or code == 429 and " is out of free messages for now" or code == 0 and " can't be reached" or " gave error " .. tostring(code))
			if code ~= 404 and code ~= 400 then break end -- a refused key or a full one: on to the next AI
			local list = web(ai, k.key, ai.List) -- that model is gone: take one it does have
			local found, model = pcall(ai.Pick, list)
			if not found or not model or model == ai.Model then break end
			ai.Model = model
		end
	end
	return nil, why
end
UI._AIS = AIS -- for tests
-- a chat tab that knows the game and can change this menu's settings. Does nothing without the key file.
function UI:AI(win, opts)
	if not self:HasAI() then return end
	local tab = win:Tab("AI", "bot", "Only you have this. If one AI is down, the other answers")
	local talk = {}
	local function settings()
		local list = {}
		for flag, h in pairs(win._flags) do
			local v = h:Get()
			if type(v) == "boolean" or type(v) == "number" or type(v) == "string" then list[flag] = v elseif typeof(v) == "Color3" then list[flag] = "#" .. v:ToHex() end
		end
		return list
	end
	return tab:Chat({
		Hello = "Hi " .. LocalPlayer.DisplayName .. ". Ask me about the game, or tell me what to change.", Placeholder = "Ask Port0", Ideas = opts.Ideas,
		Send = function(question)
			local good, facts = pcall(opts.Facts or function() return "" end)
			local rules = "You are the assistant inside Port0, a menu for a Roblox game. " .. (opts.Rules or "") .. [[
 Answer in one to four short, plain sentences without markdown. Use the facts you're given and say so if you don't know something.
Reply with only a JSON object: {"reply": "your answer", "changes": [{"setting": "Name", "value": "true"}]}. Only add changes when the player asks for one, and only use setting names from the list.]]
			table.insert(talk, { role = "user", content = question .. "\n\n[Facts right now: " .. (good and tostring(facts) or "") .. "]\n[Settings: " .. Http:JSONEncode(settings()) .. "]" })
			local raw, who = self:AskAI(rules, talk)
			if not raw then table.remove(talk) return "No answer: " .. who, true end
			table.insert(talk, { role = "assistant", content = raw })
			while #talk > 10 do table.remove(talk, 1) table.remove(talk, 1) end
			local ok, data = pcall(Http.JSONDecode, Http, raw:match("{.*}") or "")
			if not ok or type(data) ~= "table" or type(data.reply) ~= "string" then return raw end
			for _, c in ipairs(type(data.changes) == "table" and data.changes or {}) do
				local h, v = type(c) == "table" and win._flags[tostring(c.setting)], type(c) == "table" and tostring(c.value)
				if h then
					local was = h:Get()
					if type(was) == "boolean" then if v == "true" or v == "false" then h:Set(v == "true") end
					elseif type(was) == "number" then if tonumber(v) then h:Set(tonumber(v)) end
					elseif typeof(was) == "Color3" then if v:match("^#?%x%x%x%x%x%x$") then h:Set((v:gsub("#", ""))) end
					else h:Set(v) end
				end
			end
			return data.reply
		end,
	})
end

local function safe(s) return (tostring(s):gsub("[^%w _%-]", "_")) end
function Window:Save(name) -- returns ok, err
	return pcall(function()
		local folder = "Port0/" .. safe(self.Title)
		if not isfolder("Port0") then makefolder("Port0") end
		if not isfolder(folder) then makefolder(folder) end
		local data = {}
		for flag, h in pairs(self._flags) do
			local v = h.Value
			local kind = typeof(v)
			if not h._dead then data[flag] = kind == "Color3" and { t = "color", v = v:ToHex() } or kind == "EnumItem" and { t = "key", v = v.Name } or { t = "raw", v = v } end
		end
		writefile(folder .. "/" .. safe(name or "default") .. ".json", Http:JSONEncode(data))
	end)
end
function Window:Load(name) -- returns ok, err. Also finds settings saved by the older Slate menu.
	return pcall(function()
		local tail = safe(self.Title) .. "/" .. safe(name or "default") .. ".json"
		local path = isfile("Port0/" .. tail) and "Port0/" .. tail or isfile("Slate/" .. tail) and "Slate/" .. tail
		if not path then error("no saved settings", 0) end
		for flag, e in pairs(Http:JSONDecode(readfile(path))) do
			local h = self._flags[flag]
			if h and not h._dead then h:Set(e.t == "color" and Color3.fromHex(e.v) or e.t == "key" and Enum.KeyCode[e.v] or e.v) end
		end
	end)
end
function UI:Destroy()
	if self._away then self._away:Show(false) end -- never leave the game's 3D view off
	if destroyed then return end
	destroyed = true
	for _, win in ipairs(windows) do win:Close(true) end
	for _, c in ipairs(connections) do c:Disconnect() end
	table.clear(connections)
	Screen:Destroy()
	if env.__Port0UI == UI then env.__Port0UI = nil end
end
return UI
