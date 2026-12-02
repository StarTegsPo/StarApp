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
local Notifications = require(script.Parent.Parent.Notifications)
local ItemConfig = require(Shared.Config.ItemConfig)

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

local TABS = { { "Class", "CLASSES" }, { "Tools", "SHIFT TOOLS" }, { "Flashlight", "BEAMS" }, { "CartSkin", "CARTS" }, { "Badge", "BADGES" } }
local DEFAULT_STATUS = "Classes give advantages only. Cosmetics never change gameplay. Tools cost SHAPLIKI."
local statusToken = 0

-- the status line is a temporary message too: it goes back to the hint
local function setStatus(text: string, ok: boolean)
	status.Text = text
	status.TextColor3 = if ok then C.Green else C.RedBright
	statusToken += 1
	local my = statusToken
	task.delay(4, function()
		if my == statusToken and status then
			status.Text = DEFAULT_STATUS
			status.TextColor3 = C.TextDim
		end
	end)
end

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
		setStatus(tostring(result.message), result.ok == true)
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

----------------------------------------------------------------------
-- SHIFT TOOLS (shapliki): purchase with a confirmation step
----------------------------------------------------------------------
local busy = false
local render: () -> ()

local function confirmBuy(def: ItemConfig.Item)
	for _, child in detailsBody:GetChildren() do
		if not child:IsA("UIListLayout") then
			child:Destroy()
		end
	end
	local have = profile and profile.shapliki or 0
	local owned = (profile and profile.items and profile.items[def.id]) or 0
	Components.label({ Text = "BUY " .. def.name .. "?", Font = F.Title, TextSize = 34, TextColor3 = def.color, Size = UDim2.new(1, 0, 0, 44), LayoutOrder = 1, Parent = detailsBody })
	Components.label({ Text = def.description, Font = F.Body, TextSize = 16, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 2, Parent = detailsBody })
	Components.label({ Text = string.format("Use: %d per shift  ·  %d s between uses  ·  you can carry %d", def.perShift, def.cooldown, def.maxOwned), Font = F.Bold, TextSize = 14, TextColor3 = C.TextDim, Size = UDim2.new(1, 0, 0, 24), LayoutOrder = 3, Parent = detailsBody })
	Components.label({ Text = string.format("PRICE %d SHAPLIKI  ·  balance %d → %d  ·  owned %d → %d", def.cost, have, have - def.cost, owned, owned + 1), Font = F.Mono, TextSize = 15, TextColor3 = C.Amber, Size = UDim2.new(1, 0, 0, 30), LayoutOrder = 4, Parent = detailsBody })
	local holder = create("Frame", { Size = UDim2.new(1, 0, 0, 50), BackgroundTransparency = 1, LayoutOrder = 5, Parent = detailsBody })
	local confirm = Components.button({ text = "CONFIRM", style = "primary", size = UDim2.fromOffset(200, 46), position = UDim2.fromOffset(0, 0), parent = holder, onClick = function()
		if busy then
			return
		end
		busy = true -- no double purchase from a double tap
		local result = Net.invoke("ItemShop", "Buy", def.id)
		busy = false
		if type(result) == "table" then
			setStatus(tostring(result.message), result.ok == true)
			if result.ok then
				Notifications.push(tostring(result.message), "purchase", 3)
			end
		end
		Components.hide(details)
		render()
	end })
	Components.setDisabled(confirm, have < def.cost or owned >= def.maxOwned)
	Components.button({ text = "CANCEL", style = "ghost", size = UDim2.fromOffset(160, 46), position = UDim2.fromOffset(214, 0), parent = holder, onClick = function()
		Components.hide(details)
	end })
	details.Visible = true
	Components.show(details, 20)
end

----------------------------------------------------------------------
-- CART CRATE: odds shown up front, the server rolls, the client only plays
-- a short reveal that always lands on the server's result
----------------------------------------------------------------------
local function showCrate()
	local crate = ShopConfig.CartCrate
	for _, child in detailsBody:GetChildren() do
		if not child:IsA("UIListLayout") then
			child:Destroy()
		end
	end
	Components.label({ Text = string.upper(crate.name), Font = F.Title, TextSize = 36, Size = UDim2.new(1, 0, 0, 46), LayoutOrder = 1, Parent = detailsBody })
	Components.label({ Text = string.format("One random cart skin for %d Night Tokens. Already own it? You get %d tokens back. Looks only.", crate.price, crate.duplicateRefund), Font = F.Body, TextSize = 15, TextColor3 = C.TextDim, TextWrapped = true, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 2, Parent = detailsBody })
	Components.label({ Text = "ODDS", Font = F.Heading, TextSize = 14, TextColor3 = C.RedBright, Size = UDim2.new(1, 0, 0, 26), LayoutOrder = 3, Parent = detailsBody })
	for i, entry in ShopConfig.crateOdds() do
		local item = ShopConfig.ById[entry.itemId]
		local row = create("Frame", { Size = UDim2.new(1, 0, 0, 24), BackgroundTransparency = 1, LayoutOrder = 3 + i, Parent = detailsBody })
		local swatch = create("Frame", { Size = UDim2.fromOffset(16, 16), Position = UDim2.fromOffset(0, 4), BackgroundColor3 = item.color or C.White, BorderSizePixel = 0, Parent = row })
		Components.corner(8).Parent = swatch
		Components.label({ Text = item.name .. (if owns(item) then "  (owned)" else ""), Font = F.Bold, TextSize = 15, Size = UDim2.new(1, -110, 1, 0), Position = UDim2.fromOffset(26, 0), Parent = row })
		Components.label({ Text = string.format("%.0f%%", entry.chance * 100), Font = F.Mono, TextSize = 15, TextColor3 = C.Amber, TextXAlignment = Enum.TextXAlignment.Right, Size = UDim2.fromOffset(80, 24), Position = UDim2.new(1, -80, 0, 0), Parent = row })
	end
	local reveal = Components.label({ Text = "", Font = F.Title, TextSize = 26, Size = UDim2.new(1, 0, 0, 40), LayoutOrder = 40, Parent = detailsBody })
	local holder = create("Frame", { Size = UDim2.new(1, 0, 0, 50), BackgroundTransparency = 1, LayoutOrder = 41, Parent = detailsBody })
	local openButton
	openButton = Components.button({ text = string.format("OPEN · %d", crate.price), style = "primary", size = UDim2.fromOffset(200, 46), position = UDim2.fromOffset(0, 0), parent = holder, onClick = function()
		if busy then
			return
		end
		busy = true
		Components.setDisabled(openButton, true)
		local result = Net.invoke("ShopAction", "OpenCrate", crate.id)
		if type(result) == "table" and result.ok and type(result.itemId) == "string" then
			-- reveal: names cycle and slow down, then stop on the server's result
			local odds = ShopConfig.crateOdds()
			for step = 1, 14 do
				local e = odds[(step % #odds) + 1]
				local item = ShopConfig.ById[e.itemId]
				reveal.Text = item.name
				reveal.TextColor3 = item.color or C.White
				task.wait(0.04 + step * 0.012)
			end
			local won = ShopConfig.ById[result.itemId]
			reveal.Text = (if result.duplicate then "DUPLICATE · " else "NEW · ") .. won.name
			reveal.TextColor3 = won.color or C.White
			Notifications.push(tostring(result.message), if result.duplicate then "info" else "purchase", 4)
		end
		if type(result) == "table" then
			setStatus(tostring(result.message), result.ok == true)
		end
		busy = false
		Components.setDisabled(openButton, (profile and profile.tokens or 0) < crate.price)
	end })
	Components.setDisabled(openButton, (profile and profile.tokens or 0) < crate.price)
	Components.button({ text = "CLOSE", style = "ghost", size = UDim2.fromOffset(160, 46), position = UDim2.fromOffset(214, 0), parent = holder, onClick = function()
		Components.hide(details)
		render()
	end })
	details.Visible = true
	Components.show(details, 20)
end

local function crateCard(order: number)
	local crate = ShopConfig.CartCrate
	local cell = create("Frame", { Size = UDim2.new(0.5, -6, 0, 100), BackgroundColor3 = C.Background, BorderSizePixel = 0, LayoutOrder = order, Parent = grid })
	Components.corner(6).Parent = cell
	Components.stroke(C.Amber, 1, 0.2).Parent = cell
	Components.label({ Text = string.upper(crate.name), Font = F.Bold, TextSize = 16, TextColor3 = C.Amber, Size = UDim2.new(1, -24, 0, 22), Position = UDim2.fromOffset(12, 14), Parent = cell })
	Components.label({ Text = "Random skin · odds shown", Font = F.Body, TextSize = 13, TextColor3 = C.TextDim, Size = UDim2.new(1, -24, 0, 20), Position = UDim2.fromOffset(12, 42), Parent = cell })
	Components.button({ text = string.format("VIEW · %d", crate.price), style = "primary", size = UDim2.new(1, -24, 0, 28), position = UDim2.new(0, 12, 1, -34), textSize = 13, parent = cell, onClick = showCrate })
end

local function toolCard(def: ItemConfig.Item, order: number)
	local owned = (profile and profile.items and profile.items[def.id]) or 0
	local have = profile and profile.shapliki or 0
	local cell = create("Frame", { Size = UDim2.new(1, 0, 0, 132), BackgroundColor3 = C.Background, BorderSizePixel = 0, LayoutOrder = order, Parent = grid })
	Components.corner(6).Parent = cell
	Components.stroke(C.Stroke, 1, 0.4).Parent = cell
	-- the icon: drawn, no image asset
	local icon = create("Frame", { Size = UDim2.fromOffset(72, 72), Position = UDim2.fromOffset(14, 14), BackgroundColor3 = C.PanelLight, BorderSizePixel = 0, Parent = cell })
	Components.corner(36).Parent = icon
	Components.stroke(def.color, 2, 0).Parent = icon
	Components.label({ Text = def.glyph, Font = F.Heading, TextSize = 18, TextColor3 = def.color, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1), Parent = icon })
	Components.label({ Text = def.name, Font = F.Title, TextSize = 22, TextColor3 = def.color, Size = UDim2.new(1, -310, 0, 26), Position = UDim2.fromOffset(100, 12), Parent = cell })
	Components.label({ Text = def.description, Font = F.Body, TextSize = 13, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Size = UDim2.new(1, -310, 0, 80), Position = UDim2.fromOffset(100, 42), Parent = cell })
	Components.label({ Text = string.format("OWNED %d / %d", owned, def.maxOwned), Font = F.Mono, TextSize = 13, TextColor3 = C.TextDim, TextXAlignment = Enum.TextXAlignment.Right, Size = UDim2.fromOffset(180, 18), Position = UDim2.new(1, -194, 0, 64), Parent = cell })
	if mode == "Shop" then
		local b = Components.button({ text = string.format("BUY · %d SHAPLIKI", def.cost), style = "primary", size = UDim2.fromOffset(180, 40), position = UDim2.new(1, -14, 0, 16), anchor = Vector2.new(1, 0), textSize = 13, parent = cell, onClick = function()
			confirmBuy(def)
		end })
		Components.setDisabled(b, owned >= def.maxOwned or have < def.cost)
	end
	Components.label({ Text = "In a shift: [G] / ITEM button", Font = F.Body, TextSize = 12, TextColor3 = C.TextFaint, TextXAlignment = Enum.TextXAlignment.Right, Size = UDim2.fromOffset(180, 16), Position = UDim2.new(1, -194, 1, -30), Parent = cell })
end

function render()
	for _, child in grid:GetChildren() do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
	balance.Text = string.format("%d NIGHT TOKENS  ·  %d SHAPLIKI", profile and profile.tokens or 0, profile and profile.shapliki or 0)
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
	gridLayout.CellSize = if tab == "Class" or tab == "Tools" then UDim2.new(1, 0, 0, 132) else UDim2.new(0.5, -6, 0, 100)
	local shown = 0
	if tab == "Tools" then
		for i, id in ItemConfig.Order do
			local def = ItemConfig.Items[id]
			local owned = (profile and profile.items and profile.items[id]) or 0
			if mode == "Shop" or owned > 0 then
				shown += 1
				toolCard(def, i)
			end
		end
	end
	if tab == "CartSkin" and mode == "Shop" then
		shown += 1
		crateCard(0)
	end
	for i, item in ShopConfig.Items do
		if tab == "Tools" or item.kind ~= tab or (mode == "Inventory" and not owns(item)) then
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
		tabButtons[entry[1]] = Components.button({ text = entry[2], size = UDim2.new(1 / #TABS, -7, 0, 32), textSize = 13, layoutOrder = i, parent = tabs, onClick = function()
			tab = entry[1]
			render()
		end })
	end
	grid = create("ScrollingFrame", { Size = UDim2.new(1, -48, 1, -262), Position = UDim2.fromOffset(24, 182), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 4, ScrollBarImageColor3 = C.Red, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, Parent = panel })
	gridLayout = create("UIGridLayout", { CellSize = UDim2.new(1, 0, 0, 132), CellPadding = UDim2.fromOffset(10, 10), SortOrder = Enum.SortOrder.LayoutOrder, Parent = grid })
	status = Components.label({ Text = DEFAULT_STATUS, Font = F.Body, TextSize = 13, TextColor3 = C.TextDim, Size = UDim2.new(1, -230, 0, 20), Position = UDim2.new(0, 24, 1, -48), Parent = panel })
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
