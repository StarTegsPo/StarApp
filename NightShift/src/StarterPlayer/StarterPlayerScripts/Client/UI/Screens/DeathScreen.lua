--!strict
-- DeathScreen: shown after the death cinematic. Cause of death, stats and the
-- choice to watch the surviving crew or go back to the parking lot.

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local UIConfig = require(Shared.Config.UIConfig)
local Components = require(script.Parent.Parent.Components)

local C = UIConfig.Colors
local F = UIConfig.Fonts
local create = Components.create

local DeathScreen = {}

export type Callbacks = { onSpectate: () -> (), onLobby: () -> () }

local root: Frame
local panel: Frame
local causeLabel: TextLabel
local statsLabel: TextLabel
local spectateButton: TextButton

function DeathScreen.build(parent: Frame, callbacks: Callbacks)
	root = create("Frame", { Name = "DeathScreen", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false, ZIndex = 9, Parent = parent })
	Components.backdrop(root, 0.2)
	create("TextButton", { Name = "ModalUnlock", Modal = true, BackgroundTransparency = 1, Text = "", Size = UDim2.fromOffset(1, 1), Parent = root })
	panel = create("Frame", { Size = UDim2.fromOffset(620, 340), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundTransparency = 1, Parent = root })
	Components.label({ Text = "YOU DIED", Font = F.Title, TextSize = 76, TextColor3 = C.RedBright, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, 0, 0, 90), Parent = panel })
	causeLabel = Components.label({ Text = "", Font = F.Bold, TextSize = 18, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, 0, 0, 26), Position = UDim2.fromOffset(0, 96), Parent = panel })
	statsLabel = Components.label({ Text = "", Font = F.Body, TextSize = 15, TextColor3 = C.TextDim, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, 0, 0, 60), Position = UDim2.fromOffset(0, 130), Parent = panel })
	local row = create("Frame", { Size = UDim2.new(1, 0, 0, 52), Position = UDim2.fromOffset(0, 220), BackgroundTransparency = 1, Parent = panel })
	Components.list(14, Enum.FillDirection.Horizontal, Enum.HorizontalAlignment.Center).Parent = row
	spectateButton = Components.button({ text = "WATCH YOUR CREW", style = "primary", size = UDim2.fromOffset(240, 52), layoutOrder = 1, parent = row, onClick = function()
		DeathScreen.hide()
		callbacks.onSpectate()
	end })
	Components.button({ text = "RETURN TO LOBBY", style = "ghost", size = UDim2.fromOffset(240, 52), layoutOrder = 2, parent = row, onClick = function()
		DeathScreen.hide()
		callbacks.onLobby()
	end })
end

function DeathScreen.show(info: any, survivors: number)
	info = if type(info) == "table" then info else {}
	causeLabel.Text = string.upper(tostring(info.cause or "Caught by The Stocker"))
	statsLabel.Text = string.format("Night %d  ·  products you picked up: %d\nThe creature found you by sound. Survivors still on shift: %d", info.day or 1, info.products or 0, survivors)
	spectateButton.Visible = survivors > 0
	root.Visible = true
	Components.show(panel, 30)
end

function DeathScreen.hide()
	if root then
		root.Visible = false
	end
end

function DeathScreen.isVisible(): boolean
	return root ~= nil and root.Visible
end

return DeathScreen
