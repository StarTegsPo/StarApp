--!strict
-- ShopUI: cosmetics shop + inventory (owned items can be equipped), level / XP.

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local UIConfig = require(Shared.Config.UIConfig)
local ShopConfig = require(Shared.Config.ShopConfig)
local Net = require(Shared.Util.Net)
local Components = require(script.Parent.Parent.Components)

local C = UIConfig.Colors
local F = UIConfig.Fonts
local create = Components.create

local ShopUI = {}

local panel: Frame
local grid: ScrollingFrame
local balance: TextLabel
local levelLabel: TextLabel
local xpFill: Frame
local status: TextLabel
local profile: any = nil
local tab = "Flashlight"

local function render()
	for _, child in grid:GetChildren() do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
	local inventory = profile and profile.inventory or {}
	local equipped = profile and profile.equipped or {}
	balance.Text = string.format("%d NIGHT TOKENS", profile and profile.tokens or 0)
	local xp = profile and profile.xp or 0
	local level = ShopConfig.levelFor(xp)
	levelLabel.Text = string.format("LEVEL %d  ·  %d XP", level, xp)
	local lo, hi = ShopConfig.xpForLevel(level), ShopConfig.xpForLevel(level + 1)
	xpFill.Size = UDim2.fromScale(math.clamp((xp - lo) / math.max(1, hi - lo), 0, 1), 1)
	for i, item in ShopConfig.Items do
		if item.kind ~= tab then
			continue
		end
		local owned = inventory[item.id] == true
		local isEquipped = equipped[item.kind] == item.id
		local cell = create("Frame", { Size = UDim2.new(0.5, -6, 0, 92), BackgroundColor3 = C.Background, BorderSizePixel = 0, LayoutOrder = i, Parent = grid })
		Components.corner(6).Parent = cell
		Components.stroke(if isEquipped then C.RedBright else C.Stroke, 1, if isEquipped then 0 else 0.4).Parent = cell
		if item.color then
			local swatch = create("Frame", { Size = UDim2.fromOffset(26, 26), Position = UDim2.fromOffset(12, 12), BackgroundColor3 = item.color, BorderSizePixel = 0, Parent = cell })
			Components.corner(13).Parent = swatch
		end
		Components.label({ Text = item.name, Font = F.Bold, TextSize = 15, Size = UDim2.new(1, -60, 0, 20), Position = UDim2.fromOffset(if item.color then 46 else 12, 14), TextWrapped = false, Parent = cell })
		Components.label({ Text = item.description, Font = F.Body, TextSize = 12, TextColor3 = C.TextDim, Size = UDim2.new(1, -24, 0, 18), Position = UDim2.fromOffset(12, 40), TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd, Parent = cell })
		local label = if isEquipped then "EQUIPPED" elseif owned then "EQUIP" elseif item.price < 0 then "PROMO ONLY" else string.format("BUY · %d", item.price)
		local button = Components.button({ text = label, size = UDim2.new(1, -24, 0, 26), position = UDim2.new(0, 12, 1, -32), style = if owned and not isEquipped then "secondary" elseif not owned and item.price >= 0 then "primary" else "ghost", textSize = 13, parent = cell, onClick = function()
			local result = Net.invoke("ShopAction", if owned then "Equip" else "Buy", item.id)
			if type(result) == "table" then
				status.Text = result.message
				status.TextColor3 = if result.ok then C.Green else C.RedBright
			end
		end })
		Components.setDisabled(button, isEquipped or (not owned and item.price < 0))
	end
end

function ShopUI.build(parent: Frame)
	panel = Components.panel({ Name = "Shop", Size = UDim2.fromOffset(620, 580), Position = UDim2.new(0.5, 120, 0.5, 0), AnchorPoint = Vector2.new(0, 0.5), Visible = false, Parent = parent })
	Components.label({ Text = "SHOP & INVENTORY", Font = F.Title, TextSize = 32, Size = UDim2.new(1, -40, 0, 44), Position = UDim2.fromOffset(24, 14), Parent = panel })
	balance = Components.label({ Text = "", Font = F.Mono, TextSize = 15, TextColor3 = C.Amber, TextXAlignment = Enum.TextXAlignment.Right, Size = UDim2.new(1, -48, 0, 20), Position = UDim2.fromOffset(24, 24), Parent = panel })
	levelLabel = Components.label({ Text = "", Font = F.Bold, TextSize = 13, TextColor3 = C.TextDim, Size = UDim2.new(1, -48, 0, 16), Position = UDim2.fromOffset(24, 62), Parent = panel })
	local track = create("Frame", { Size = UDim2.new(1, -48, 0, 4), Position = UDim2.fromOffset(24, 82), BackgroundColor3 = C.PanelLight, BorderSizePixel = 0, Parent = panel })
	xpFill = create("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = C.RedBright, BorderSizePixel = 0, Parent = track })
	local tabs = create("Frame", { Size = UDim2.new(1, -48, 0, 36), Position = UDim2.fromOffset(24, 96), BackgroundTransparency = 1, Parent = panel })
	Components.list(8, Enum.FillDirection.Horizontal).Parent = tabs
	for i, kind in { "Flashlight", "Badge" } do
		Components.button({ text = if kind == "Flashlight" then "FLASHLIGHT BEAMS" else "BADGES", size = UDim2.fromOffset(180, 34), textSize = 13, layoutOrder = i, parent = tabs, onClick = function()
			tab = kind
			render()
		end })
	end
	grid = create("ScrollingFrame", { Size = UDim2.new(1, -48, 1, -230), Position = UDim2.fromOffset(24, 142), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 4, ScrollBarImageColor3 = C.Red, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, Parent = panel })
	local layout = create("UIGridLayout", { CellSize = UDim2.new(0.5, -6, 0, 92), CellPadding = UDim2.fromOffset(10, 10), SortOrder = Enum.SortOrder.LayoutOrder, Parent = grid })
	local _ = layout
	status = Components.label({ Text = "Cosmetics never change gameplay.", Font = F.Body, TextSize = 13, TextColor3 = C.TextDim, Size = UDim2.new(1, -230, 0, 20), Position = UDim2.new(0, 24, 1, -48), Parent = panel })
	Components.button({ text = "BACK", size = UDim2.fromOffset(160, 42), position = UDim2.new(1, -24, 1, -18), anchor = Vector2.new(1, 1), style = "ghost", parent = panel, onClick = function()
		Components.hide(panel)
	end })
end

function ShopUI.setProfile(newProfile: any)
	profile = newProfile
	if panel and panel.Visible then
		render()
	end
end

function ShopUI.show(currentProfile: any)
	profile = currentProfile
	render()
	Components.show(panel)
end

function ShopUI.hide()
	Components.hide(panel, true)
end

return ShopUI
