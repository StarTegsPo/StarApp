--!strict
-- Transition: full-screen fades with a typewriter title card.
-- Used for lobby -> store, day intros, deaths and returning to the lobby.

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local UIConfig = require(Shared.Config.UIConfig)
local AudioPlayer = require(Shared.Util.AudioPlayer)
local Components = require(script.Parent.Parent.Components)

local C = UIConfig.Colors
local F = UIConfig.Fonts
local create = Components.create

local Transition = {}

local gui: ScreenGui
local cover: Frame
local title: TextLabel
local subtitle: TextLabel
local line: Frame
local token = 0

function Transition.build(playerGui: PlayerGui)
	gui = Components.screen("Transition", 100, playerGui)
	cover = create("Frame", { Name = "Cover", Size = UDim2.fromScale(1, 1), BackgroundColor3 = C.Black, BackgroundTransparency = 1, BorderSizePixel = 0, Visible = false, Parent = gui })
	-- the card scales with the screen (phones) and the red line always sits
	-- BELOW the title - it can never cross the text
	local card = create("Frame", { Name = "Card", Size = UDim2.new(1, 0, 0, 170), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundTransparency = 1, Parent = cover })
	create("UIAspectRatioConstraint", { AspectRatio = 1366 / 170, DominantAxis = Enum.DominantAxis.Width, Parent = card })
	title = Components.label({ Name = "Title", Text = "", Font = F.Title, TextScaled = true, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 0.52), Position = UDim2.fromScale(0, 0), TextTransparency = 1, Parent = card })
	create("UITextSizeConstraint", { MaxTextSize = 72, Parent = title })
	line = create("Frame", { Size = UDim2.fromOffset(0, 2), Position = UDim2.fromScale(0.5, 0.6), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = C.Red, BorderSizePixel = 0, Parent = card })
	subtitle = Components.label({ Name = "Subtitle", Text = "", Font = F.Body, TextScaled = true, TextColor3 = C.TextDim, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 0.2), Position = UDim2.fromScale(0, 0.7), TextTransparency = 1, Parent = card })
	create("UITextSizeConstraint", { MaxTextSize = 22, Parent = subtitle })
end

local function typewriter(label: TextLabel, text: string, myToken: number)
	label.Text = ""
	label.TextTransparency = 0
	for i = 1, #text do
		if token ~= myToken then
			return
		end
		label.Text = string.sub(text, 1, i)
		if string.sub(text, i, i) ~= " " then
			AudioPlayer.play("UIHover", nil, 0.6, AudioPlayer.Groups.UI)
		end
		task.wait(0.055)
	end
end

-- Fade to black and show a title card for `duration` seconds, then fade out.
function Transition.play(titleText: string, subtitleText: string?, duration: number?)
	token += 1
	local myToken = token
	if duration == 0 or (titleText == "" and (subtitleText or "") == "") then
		Transition.clear()
		return
	end
	local total = duration or 4
	cover.Visible = true
	Components.tween(cover, TweenInfo.new(0.6, Enum.EasingStyle.Sine), { BackgroundTransparency = 0 })
	title.TextTransparency = 1
	subtitle.TextTransparency = 1
	line.Size = UDim2.fromOffset(0, 2)
	task.spawn(function()
		task.wait(0.6)
		if token ~= myToken then
			return
		end
		AudioPlayer.play("CountdownGo", nil, 0.6, AudioPlayer.Groups.UI)
		Components.tween(line, TweenInfo.new(0.8, Enum.EasingStyle.Quint), { Size = UDim2.new(0.3, 0, 0, 2) })
		typewriter(title, titleText, myToken)
		if token ~= myToken then
			return
		end
		subtitle.Text = subtitleText or ""
		Components.tween(subtitle, UIConfig.Tween.Slow, { TextTransparency = 0 })
		task.wait(math.max(0.5, total - 0.6 - #titleText * 0.055 - 0.9))
		if token ~= myToken then
			return
		end
		Transition.fadeOut(myToken)
	end)
end

function Transition.fadeOut(myToken: number?)
	local current = myToken or token
	Components.tween(title, UIConfig.Tween.Slow, { TextTransparency = 1 })
	Components.tween(subtitle, UIConfig.Tween.Slow, { TextTransparency = 1 })
	Components.tween(line, UIConfig.Tween.Slow, { Size = UDim2.fromOffset(0, 2) })
	Components.tween(cover, TweenInfo.new(0.9, Enum.EasingStyle.Sine), { BackgroundTransparency = 1 })
	task.delay(0.95, function()
		if token == current then
			cover.Visible = false
		end
	end)
end

function Transition.clear()
	token += 1
	Transition.fadeOut(token)
end

-- quick black flash (e.g. getting hit, hiding)
function Transition.blink(seconds: number)
	cover.Visible = true
	cover.BackgroundTransparency = 0
	title.TextTransparency = 1
	subtitle.TextTransparency = 1
	token += 1
	local myToken = token
	task.delay(seconds, function()
		if token == myToken then
			Transition.fadeOut(myToken)
		end
	end)
end

return Transition
