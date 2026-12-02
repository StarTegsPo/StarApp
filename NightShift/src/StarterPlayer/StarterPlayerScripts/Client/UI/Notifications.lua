--!strict
-- Notifications: the ONE place every temporary message of the game goes
-- through (server "Notify", HUD toasts, shop / task / team messages...).
-- Rules live in Shared/Util/NotificationQueue (unit-tested): every message
-- disappears by itself, duplicates refresh instead of stacking, max 3 on
-- screen, the rest wait by priority, Notifications.clear() empties it.
--
-- Own ScreenGui above menus / HUD (so lobby, shop and match messages all
-- look the same), top-centre, under the safe area: never over the mobile
-- buttons (bottom / right).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local UIConfig = require(Shared.Config.UIConfig)
local AudioPlayer = require(Shared.Util.AudioPlayer)
local NotificationQueue = require(Shared.Util.NotificationQueue)
local Components = require(script.Parent.Components)

local C = UIConfig.Colors
local F = UIConfig.Fonts
local create = Components.create

local Notifications = {}

local queue = NotificationQueue.new()
-- phones: at most 2 toasts at once (the screen is small; the rest queue up)
do
	local camera = workspace.CurrentCamera
	local short = if camera then math.min(camera.ViewportSize.X, camera.ViewportSize.Y) else 1000
	if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled and short < 600 then
		(queue :: any).maxVisible = 2
	end
end
local holder: Frame? = nil
local cards: { [number]: Frame } = {}

local KIND_STYLE = {
	info = { C.White, "" },
	system = { C.TextDim, "" },
	success = { C.Green, "✓" },
	purchase = { C.Green, "✓" },
	reward = { Color3.fromRGB(255, 205, 90), "+" },
	task = { C.Amber, "◆" },
	event = { C.Amber, "!" },
	team = { Color3.fromRGB(120, 190, 255), "»" },
	warning = { C.Amber, "!" },
	error = { C.RedBright, "×" },
	danger = { C.RedBright, "!" },
}

local function render(events: { { any } })
	if not holder then
		return
	end
	for _, e in events do
		local action, note = e[1], e[2]
		if action == "show" then
			local style = KIND_STYLE[note.kind] or KIND_STYLE.info
			local card = create("Frame", {
				Name = "Note" .. note.id,
				Size = UDim2.fromOffset(0, 38),
				AutomaticSize = Enum.AutomaticSize.X,
				BackgroundColor3 = C.Panel,
				BackgroundTransparency = 1,
				BorderSizePixel = 0,
				LayoutOrder = note.id,
				Parent = holder,
			})
			Components.corner(6).Parent = card
			local stroke = Components.stroke(style[1], 1, 1)
			stroke.Parent = card
			Components.padding(0, 16).Parent = card
			-- glyph and text are separate labels: the text stays a clean string
			-- the LocaleController can translate
			local row = Components.list(8, Enum.FillDirection.Horizontal, Enum.HorizontalAlignment.Left)
			row.VerticalAlignment = Enum.VerticalAlignment.Center
			row.SortOrder = Enum.SortOrder.LayoutOrder
			row.Parent = card
			create("Frame", { Name = "Bar", Size = UDim2.fromOffset(3, 24), BackgroundColor3 = style[1], BorderSizePixel = 0, LayoutOrder = 1, Parent = card })
			if style[2] ~= "" then
				Components.label({ Name = "Glyph", Text = style[2], Font = F.Heading, TextSize = 15, TextColor3 = style[1], Size = UDim2.fromOffset(14, 38), TextTransparency = 1, LayoutOrder = 2, Parent = card })
			end
			local label = Components.label({
				Name = "Text",
				Text = note.text,
				Font = F.Bold,
				TextSize = 15,
				TextColor3 = style[1],
				AutomaticSize = Enum.AutomaticSize.X,
				Size = UDim2.fromOffset(0, 38),
				TextWrapped = false,
				TextTransparency = 1,
				LayoutOrder = 3,
				Parent = card,
			})
			local glyph = card:FindFirstChild("Glyph")
			if glyph then
				Components.tween(glyph, UIConfig.Tween.Normal, { TextTransparency = 0 })
			end
			local scale = create("UIScale", { Scale = 0.92, Parent = card })
			Components.tween(card, UIConfig.Tween.Normal, { BackgroundTransparency = 0.1 })
			Components.tween(label, UIConfig.Tween.Normal, { TextTransparency = 0 })
			Components.tween(stroke, UIConfig.Tween.Normal, { Transparency = 0.5 })
			Components.tween(scale, UIConfig.Tween.Normal, { Scale = 1 })
			cards[note.id] = card
			if note.kind == "danger" or note.kind == "error" then
				AudioPlayer.play("UIError", nil, 0.6, AudioPlayer.Groups.UI)
			end
		elseif action == "refresh" then
			local card = cards[note.id]
			local scale = card and card:FindFirstChildOfClass("UIScale")
			if scale then
				scale.Scale = 1.06
				Components.tween(scale, UIConfig.Tween.Fast, { Scale = 1 })
			end
		elseif action == "hide" then
			local card = cards[note.id]
			cards[note.id] = nil
			if card then
				for _, d in card:GetDescendants() do
					if d:IsA("TextLabel") then
						Components.tween(d, UIConfig.Tween.Normal, { TextTransparency = 1 })
					elseif d:IsA("UIStroke") then
						Components.tween(d, UIConfig.Tween.Normal, { Transparency = 1 })
					elseif d:IsA("Frame") then
						Components.tween(d, UIConfig.Tween.Normal, { BackgroundTransparency = 1 })
					end
				end
				Components.tween(card, UIConfig.Tween.Normal, { BackgroundTransparency = 1 })
				task.delay(0.3, function()
					card:Destroy()
				end)
			end
		end
	end
end

function Notifications.build(playerGui: PlayerGui, uiScale: () -> number)
	local gui = Components.screen("Notifications", 60, playerGui)
	local root = Components.responsiveRoot(gui, uiScale)
	local touch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
	holder = create("Frame", {
		Name = "Stack",
		Size = UDim2.fromOffset(620, 160),
		Position = UDim2.new(0.5, 0, 0, if touch then 92 else 74),
		AnchorPoint = Vector2.new(0.5, 0),
		BackgroundTransparency = 1,
		Parent = root,
	})
	local layout = Components.list(6, Enum.FillDirection.Vertical, Enum.HorizontalAlignment.Center)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = holder
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc >= 0.1 then
			acc = 0
			render(queue:update(os.clock()))
		end
	end)
	local _ = Players
end

-- every temporary message of the game
function Notifications.push(text: any, kind: any, duration: any)
	if type(text) ~= "string" then
		return
	end
	render(queue:push(text, kind, duration, os.clock()))
end

-- end of a shift / screen change: everything goes at once
function Notifications.clear()
	render(queue:clear())
end

function Notifications.visibleCount(): number
	return #queue.visible
end

return Notifications
