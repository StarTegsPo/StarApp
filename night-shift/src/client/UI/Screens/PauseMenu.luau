--!strict
-- PauseMenu: Resume · Settings · Leave Game.
-- The world does NOT stop (it's multiplayer) - the menu warns about that.

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local UIConfig = require(Shared.Config.UIConfig)
local Components = require(script.Parent.Parent.Components)

local C = UIConfig.Colors
local F = UIConfig.Fonts
local create = Components.create

local PauseMenu = {}

export type Callbacks = { onResume: () -> (), onSettings: () -> (), onLeave: () -> () }

local root: Frame
local panel: Frame
local confirm: Frame

function PauseMenu.build(parent: Frame, callbacks: Callbacks)
	root = create("Frame", { Name = "PauseMenu", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false, ZIndex = 4, Parent = parent })
	Components.backdrop(root, 0.3)
	panel = Components.panel({ Size = UDim2.fromOffset(400, 380), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5), Parent = root })
	Components.label({ Text = "PAUSED", Font = F.Title, TextSize = 40, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, 0, 0, 50), Position = UDim2.fromOffset(0, 22), Parent = panel })
	Components.label({ Text = "The night goes on without you. It can still hear you.", Font = F.Body, TextSize = 13, TextColor3 = C.TextDim, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, -40, 0, 20), Position = UDim2.fromOffset(20, 72), Parent = panel })
	local buttons = create("Frame", { Size = UDim2.new(1, 0, 0, 200), Position = UDim2.fromOffset(0, 120), BackgroundTransparency = 1, Parent = panel })
	Components.list(12, Enum.FillDirection.Vertical, Enum.HorizontalAlignment.Center).Parent = buttons
	Components.button({ text = "RESUME", style = "primary", size = UDim2.fromOffset(280, 50), layoutOrder = 1, parent = buttons, onClick = callbacks.onResume })
	Components.button({ text = "SETTINGS", size = UDim2.fromOffset(280, 46), layoutOrder = 2, parent = buttons, onClick = callbacks.onSettings })
	Components.button({ text = "LEAVE GAME", style = "danger", size = UDim2.fromOffset(280, 46), layoutOrder = 3, parent = buttons, onClick = function()
		confirm.Visible = true
		Components.show(confirm)
	end })

	confirm = Components.panel({ Size = UDim2.fromOffset(380, 190), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5), Visible = false, ZIndex = 6, Parent = root })
	Components.label({ Text = "Leave the shift? Your crew will continue without you.", Font = F.Body, TextSize = 16, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, -40, 0, 60), Position = UDim2.fromOffset(20, 24), Parent = confirm })
	Components.button({ text = "STAY", size = UDim2.fromOffset(150, 46), position = UDim2.new(0.5, -8, 1, -24), anchor = Vector2.new(1, 1), parent = confirm, onClick = function()
		Components.hide(confirm)
	end })
	Components.button({ text = "LEAVE", style = "danger", size = UDim2.fromOffset(150, 46), position = UDim2.new(0.5, 8, 1, -24), anchor = Vector2.new(0, 1), parent = confirm, onClick = function()
		Components.hide(confirm, true)
		callbacks.onLeave()
	end })
end

function PauseMenu.show()
	root.Visible = true
	confirm.Visible = false
	Components.show(panel)
end

function PauseMenu.hide()
	Components.hide(panel)
	task.delay(0.15, function()
		if not panel:GetAttribute("Showing") then
			root.Visible = false
		end
	end)
end

function PauseMenu.isVisible(): boolean
	return root ~= nil and root.Visible
end

return PauseMenu
