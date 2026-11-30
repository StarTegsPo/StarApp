--!strict
-- ShopUI: the shop and the INVENTORY.
--   SHOP       everything that can be bought with Night Tokens
--   INVENTORY  everything you own - equip classes, flashlight beams, badges
-- Classes get large cards with readable text and a DETAILS view that lists
-- exactly what the class does.

local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local UIConfig = require(Shared.Config.UIConfig)
local ShopConfig = require(Shared.Config.ShopConfig)
local ClassConfig = require(Shared.Config.ClassConfig)
local Net = require(Shared.Util.Net)
local Components = require(script.Parent.Parent.Components)

local C = UIConfig.Colors
local F = UIConfig.Fonts
local create = Components.create

local ShopUI = {}

local panel: Frame
local grid: ScrollingFrame
local gridLayout: UIGridLayout
local balance: TextLabel
local levelLabel: TextLabel
local xpFill: Frame
local status: TextLabel
local details: Frame
local detailsBody: Frame
local profile: any = nil
local tab = "Class"
local mode = "Shop" -- Shop | Inventory
local modeButtons: { [string]: TextButton } = {}
local tabButtons: { [string]: TextButton } = {}

local TABS = { { "Class", "CLASSES" }, { "Flashlight", "FLASHLIGHT BEAMS" }, { "Badge", "BADGES" } }

local function owns(item: ShopConfig.Item): boolean
	local inventory = profile and profile.inventory or {}
	return inventory[item.id] == true or ShopConfig.Free[item.id] == true
end

local function isEquipped(item: ShopConfig.Item): boolean
	local equipped = profile and profile.equipped or {}
	local current = equipped[item.kind] or ShopConfig.Defaults[item.kind]
	if item.kind == "Class" then
		local classNow = Players.LocalPlayer:GetAttribute("Class")
		if type(classNow) == "string" then
			return item.classId == classNow
		end
	end
	return current == item.id
end

local function act(item: ShopConfig.Item)
	local result = Net.invoke("ShopAction", if owns(item) then "Equip" else "Buy", item.id)
	if type(result) == "table" then
		status.Text = result.message
		status.TextColor3 = if result.ok then C.Green else C.RedBright
	end
end

local function actionText(item: ShopConfig.Item): string
	if isEquipped(item) then
		return "EQUIPPED"
	elseif owns(item) then
		return "EQUIP"
	elseif item.price < 0 then
		return "PROMO ONLY"
	end
	return string.format("BUY · %d", item.price)
end

local function actionButton(item: ShopConfig.Item, size: UDim2, position: UDim2, anchor: Vector2?, parent: Instance, textSize: number?)
	local owned = owns(item)
	local equipped = isEquipped(item)
	local button = Components.button({ text = actionText(item), size = size, position = position, anchor = anchor, style = if owned and not equipped then "secondary" elseif not owned and item.price >= 0 then "primary" else "ghost", textSize = textSize or 13, parent = parent, onClick = function()
		act(item)
	end })
	Components.setDisabled(button, equipped or (not owned and item.price < 0))
	return button
end

local function showDetails(item: ShopConfig.Item)
	local def = ClassConfig.get(item.classId)
	for _, child in detailsBody:GetChildren() do
		if not child:IsA("UIListLayout") then
			child:Destroy()
		end
	end
	Components.label({ Text = def.name, Font = F.Title, TextSize = 40, TextColor3 = def.color, Size = UDim2.new(1, 0, 0, 48), LayoutOrder = 1, Parent = detailsBody })
	Components.label({ Text = def.role, Font = F.Bold, TextSize = 20, Size = UDim2.new(1, 0, 0, 28), LayoutOrder = 2, Parent = detailsBody })
	Components.label({ Text = def.passive, Font = F.Body, TextSize = 17, TextColor3 = C.White, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 3, Parent = detailsBody })
	Components.label({ Text = "WHAT IT DOES", Font = F.Heading, TextSize = 14, TextColor3 = C.RedBright, Size = UDim2.new(1, 0, 0, 30), LayoutOrder = 4, Parent = detailsBody })
	for i, line in def.details do
		Components.label({ Text = "+  " .. line, Font = F.Bold, TextSize = 18, TextColor3 = Color3.fromRGB(140, 220, 150), Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 4 + i, Parent = detailsBody })
	end
	Components.label({ Text = if def.price > 0 then string.format("PRICE: %d NIGHT TOKENS  ·  no drawbacks", def.price) else "FREE  ·  no drawbacks", Font = F.Mono, TextSize = 15, TextColor3 = C.Amber, Size = UDim2.new(1, 0, 0, 34), LayoutOrder = 50, Parent = detailsBody })
	local holder = create("Frame", { Size = UDim2.new(1, 0, 0, 50), BackgroundTransparency = 1, LayoutOrder = 51, Parent = detailsBody })
	actionButton(item, UDim2.fromOffset(240, 46), UDim2.fromOffset(0, 0), nil, holder, 16)
	details.Visible = true
	Components.show(details, 20)
end

local function classCard(item: ShopConfig.Item, order: number)
	local def = ClassConfig.get(item.classId)
	local cell = create("Frame", { Size = UDim2.new(1, 0, 0, 132), BackgroundColor3 = C.Background, BorderSizePixel = 0, LayoutOrder = order, Parent = grid })
	Components.corner(6).Parent = cell
	Components.stroke(if isEquipped(item) then def.color else C.Stroke, if isEquipped(item) then 2 else 1, if isEquipped(item) then 0 else 0.4).Parent = cell
	create("Frame", { Size = UDim2.new(0, 6, 1, -16), Position = UDim2.fromOffset(8, 8), BackgroundColor3 = def.color, BorderSizePixel = 0, Parent = cell })
	Components.label({ Text = def.name, Font = F.Title, TextSize = 24, TextColor3 = def.color, Size = UDim2.new(1, -230, 0, 28), Position = UDim2.fromOffset(24, 10), Parent = cell })
	Components.label({ Text = def.role, Font = F.Bold, TextSize = 15, Size = UDim2.new(1, -230, 0, 20), Position = UDim2.fromOffset(24, 40), Parent = cell })
	Components.label({ Text = def.passive, Font = F.Body, TextSize = 14, TextColor3 = C.White, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Size = UDim2.new(1, -230, 0, 62), Position = UDim2.fromOffset(24, 64), Parent = cell })
	actionButton(item, UDim2.fromOffset(180, 40), UDim2.new(1, -14, 0, 16), Vector2.new(1, 0), cell, 14)
	Components.button({ text = "DETAILS", size = UDim2.fromOffset(180, 36), position = UDim2.new(1, -14, 1, -14), anchor = Vector2.new(1, 1), style = "ghost", textSize = 13, parent = cell, onClick = function()
		showDetails(item)
	end })
end

local function itemCard(item: ShopConfig.Item, order: number)
	local equipped = isEquipped(item)
	local cell = create("Frame", { Size = UDim2.new(0.5, -6, 0, 100), BackgroundColor3 = C.Background, BorderSizePixel = 0, LayoutOrder = order, Parent = grid })
	Components.corner(6).Parent = cell
	Components.stroke(if equipped then C.RedBright else C.Stroke, 1, if equipped then 0 else 0.4).Parent = cell
	if item.color then
		local swatch = create("Frame", { Size = UDim2.fromOffset(26, 26), Position = UDim2.fromOffset(12, 12), BackgroundColor3 = item.color, BorderSizePixel = 0, Parent = cell })
		Components.corner(13).Parent = swatch
	end
	Components.label({ Text = item.name, Font = F.Bold, TextSize = 16, Size = UDim2.new(1, -60, 0, 22), Position = UDim2.fromOffset(if item.color then 46 else 12, 14), Parent = cell })
	Components.label({ Text = item.description, Font = F.Body, TextSize = 13, TextColor3 = C.TextDim, Size = UDim2.new(1, -24, 0, 20), Position = UDim2.fromOffset(12, 42), TextTruncate = Enum.TextTruncate.AtEnd, Parent = cell })
	actionButton(item, UDim2.new(1, -24, 0, 28), UDim2.new(0, 12, 1, -34), nil, cell)
end

local function render()
	for _, child in grid:GetChildren() do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
	balance.Text = string.format("%d NIGHT TOKENS", profile and profile.tokens or 0)
	local xp = profile and profile.xp or 0
	local level = ShopConfig.levelFor(xp)
	levelLabel.Text = string.format("LEVEL %d  ·  %d XP", level, xp)
	local lo, hi = ShopConfig.xpForLevel(level), ShopConfig.xpForLevel(level + 1)
	xpFill.Size = UDim2.fromScale(math.clamp((xp - lo) / math.max(1, hi - lo), 0, 1), 1)
	for id, b in modeButtons do
		local stroke = b:FindFirstChildOfClass("UIStroke")
		if stroke then
			stroke.Color = if id == mode then C.RedBright else C.Stroke
		end
	end
	for id, b in tabButtons do
		local stroke = b:FindFirstChildOfClass("UIStroke")
		if stroke then
			stroke.Color = if id == tab then C.RedBright else C.Stroke
		end
	end
	-- class cards are full width, cosmetics two per row
	gridLayout.CellSize = if tab == "Class" then UDim2.new(1, 0, 0, 132) else UDim2.new(0.5, -6, 0, 100)
	local shown = 0
	for i, item in ShopConfig.Items do
		if item.kind ~= tab or (mode == "Inventory" and not owns(item)) then
			continue
		end
		shown += 1
		if item.kind == "Class" then
			classCard(item, i)
		else
			itemCard(item, i)
		end
	end
	if shown == 0 then
		local empty = create("Frame", { Size = UDim2.new(1, 0, 0, 60), BackgroundTransparency = 1, LayoutOrder = 0, Parent = grid })
		Components.label({ Text = "Nothing here yet - buy it in the SHOP.", Font = F.Body, TextSize = 15, TextColor3 = C.TextDim, Size = UDim2.fromScale(1, 1), Parent = empty })
	end
end

function ShopUI.build(parent: Frame)
	panel = Components.panel({ Name = "Shop", Size = UDim2.fromOffset(700, 620), Position = UDim2.new(0.5, 80, 0.5, 0), AnchorPoint = Vector2.new(0, 0.5), Visible = false, Parent = parent })
	Components.label({ Text = "SHOP & INVENTORY", Font = F.Title, TextSize = 32, Size = UDim2.new(1, -40, 0, 44), Position = UDim2.fromOffset(24, 14), Parent = panel })
	balance = Components.label({ Text = "", Font = F.Mono, TextSize = 15, TextColor3 = C.Amber, TextXAlignment = Enum.TextXAlignment.Right, Size = UDim2.new(1, -48, 0, 20), Position = UDim2.fromOffset(24, 24), Parent = panel })
	levelLabel = Components.label({ Text = "", Font = F.Bold, TextSize = 13, TextColor3 = C.TextDim, Size = UDim2.new(1, -48, 0, 16), Position = UDim2.fromOffset(24, 62), Parent = panel })
	local track = create("Frame", { Size = UDim2.new(1, -48, 0, 4), Position = UDim2.fromOffset(24, 82), BackgroundColor3 = C.PanelLight, BorderSizePixel = 0, Parent = panel })
	xpFill = create("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = C.RedBright, BorderSizePixel = 0, Parent = track })
	-- SHOP / INVENTORY
	local modes = create("Frame", { Size = UDim2.new(1, -48, 0, 36), Position = UDim2.fromOffset(24, 96), BackgroundTransparency = 1, Parent = panel })
	Components.list(8, Enum.FillDirection.Horizontal).Parent = modes
	for i, entry in { { "Shop", "SHOP" }, { "Inventory", "INVENTORY" } } do
		modeButtons[entry[1]] = Components.button({ text = entry[2], size = UDim2.fromOffset(160, 34), textSize = 14, layoutOrder = i, style = if i == 1 then "primary" else "secondary", parent = modes, onClick = function()
			mode = entry[1]
			render()
		end })
	end
	-- categories
	local tabs = create("Frame", { Size = UDim2.new(1, -48, 0, 34), Position = UDim2.fromOffset(24, 138), BackgroundTransparency = 1, Parent = panel })
	Components.list(8, Enum.FillDirection.Horizontal).Parent = tabs
	for i, entry in TABS do
		tabButtons[entry[1]] = Components.button({ text = entry[2], size = UDim2.fromOffset(190, 32), textSize = 13, layoutOrder = i, parent = tabs, onClick = function()
			tab = entry[1]
			render()
		end })
	end
	grid = create("ScrollingFrame", { Size = UDim2.new(1, -48, 1, -262), Position = UDim2.fromOffset(24, 182), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 4, ScrollBarImageColor3 = C.Red, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, Parent = panel })
	gridLayout = create("UIGridLayout", { CellSize = UDim2.new(1, 0, 0, 132), CellPadding = UDim2.fromOffset(10, 10), SortOrder = Enum.SortOrder.LayoutOrder, Parent = grid })
	status = Components.label({ Text = "Classes give advantages only. Cosmetics never change gameplay.", Font = F.Body, TextSize = 13, TextColor3 = C.TextDim, Size = UDim2.new(1, -230, 0, 20), Position = UDim2.new(0, 24, 1, -48), Parent = panel })
	Components.button({ text = "BACK", size = UDim2.fromOffset(160, 42), position = UDim2.new(1, -24, 1, -18), anchor = Vector2.new(1, 1), style = "ghost", parent = panel, onClick = function()
		Components.hide(details, true)
		Components.hide(panel)
	end })
	-- class details (big, readable)
	details = Components.panel({ Name = "ClassDetails", Size = UDim2.fromOffset(600, 520), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5), Visible = false, ZIndex = 6, Parent = parent })
	detailsBody = create("Frame", { Size = UDim2.new(1, -60, 1, -90), Position = UDim2.fromOffset(30, 24), BackgroundTransparency = 1, Parent = details })
	Components.list(8).Parent = detailsBody
	Components.button({ text = "CLOSE", size = UDim2.fromOffset(160, 42), position = UDim2.new(1, -24, 1, -18), anchor = Vector2.new(1, 1), style = "ghost", parent = details, onClick = function()
		Components.hide(details)
	end })	Players.LocalPlayer:GetAttributeChangedSignal("Class"):Connect(function()
		if panel.Visible then
			render()
		end
	end)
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

function ShopUI.isVisible(): boolean
	return panel ~= nil and panel.Visible
end

function ShopUI.hide()
	Components.hide(details, true)
	Components.hide(panel, true)
end

return ShopUI
