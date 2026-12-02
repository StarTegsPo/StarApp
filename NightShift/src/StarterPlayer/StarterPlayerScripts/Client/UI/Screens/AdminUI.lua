--!strict
-- AdminUI: admin panel - give / take Night Tokens from players in this server.
-- Only shown to admins (server sets the IsAdmin attribute); every request is
-- checked again on the server (AdminService).

local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local UIConfig = require(Shared.Config.UIConfig)
local Net = require(Shared.Util.Net)
local Components = require(script.Parent.Parent.Components)

local C = UIConfig.Colors
local F = UIConfig.Fonts
local create = Components.create

local AdminUI = {}

local panel: Frame
local list: ScrollingFrame
local amountBox: TextBox
local selectedLabel: TextLabel
local status: TextLabel
local selected: { userId: number, name: string }? = nil

local statusToken = 0
-- temporary message: clears itself after a few seconds
local function setStatus(text: string, ok: boolean)
	status.Text = text
	status.TextColor3 = if ok then C.Green else C.RedBright
	statusToken += 1
	local my = statusToken
	task.delay(5, function()
		if my == statusToken then
			status.Text = ""
		end
	end)
end

local function render(players: { any })
	for _, child in list:GetChildren() do
		if child:IsA("TextButton") then
			child:Destroy()
		end
	end
	for i, entry in players do
		local isSelected = selected ~= nil and selected.userId == entry.userId
		local row = Components.button({ text = string.format("%s  (@%s)  ·  %s tokens", entry.displayName, entry.name, if entry.tokens then tostring(entry.tokens) else "?"), size = UDim2.new(1, -8, 0, 36), textSize = 14, layoutOrder = i, style = if isSelected then "primary" else "secondary", parent = list, onClick = function()
			selected = { userId = entry.userId, name = entry.name }
			selectedLabel.Text = "Selected: " .. entry.name
			render(players)
		end })
		local _ = row
	end
end

local function refresh()
	local result = Net.invoke("AdminAction", "List")
	if type(result) == "table" and result.ok and result.players then
		render(result.players)
	elseif type(result) == "table" then
		setStatus(result.message, false)
	end
end

local function send(action: string)
	if not selected then
		setStatus("Pick a player first.", false)
		return
	end
	local amount = tonumber(amountBox.Text)
	if not amount or amount <= 0 then
		setStatus("Enter an amount.", false)
		return
	end
	local result = Net.invoke("AdminAction", action, selected.userId, math.floor(amount))
	if type(result) == "table" then
		setStatus(result.message, result.ok)
		if result.players then
			render(result.players)
		end
	end
end

function AdminUI.build(parent: Frame)
	panel = Components.panel({ Name = "AdminPanel", Size = UDim2.fromOffset(560, 540), Position = UDim2.new(0.5, 80, 0.5, 0), AnchorPoint = Vector2.new(0, 0.5), Visible = false, Parent = parent })
	Components.label({ Text = "ADMIN PANEL", Font = F.Title, TextSize = 30, Size = UDim2.new(1, -40, 0, 40), Position = UDim2.fromOffset(24, 14), Parent = panel })
	Components.label({ Text = "Give or take Night Tokens. Players in this server.", Font = F.Body, TextSize = 13, TextColor3 = C.TextDim, Size = UDim2.new(1, -48, 0, 18), Position = UDim2.fromOffset(24, 54), Parent = panel })
	list = create("ScrollingFrame", { Size = UDim2.new(1, -48, 0, 250), Position = UDim2.fromOffset(24, 80), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 4, ScrollBarImageColor3 = C.Red, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, Parent = panel })
	Components.list(6).Parent = list
	selectedLabel = Components.label({ Text = "Selected: -", Font = F.Bold, TextSize = 15, Size = UDim2.new(1, -48, 0, 22), Position = UDim2.fromOffset(24, 340), Parent = panel })
	Components.label({ Text = "AMOUNT", Font = F.Heading, TextSize = 12, TextColor3 = C.TextDim, Size = UDim2.fromOffset(100, 16), Position = UDim2.fromOffset(24, 372), Parent = panel })
	amountBox = create("TextBox", { Name = "Amount", Size = UDim2.fromOffset(180, 40), Position = UDim2.fromOffset(24, 392), BackgroundColor3 = C.Background, TextColor3 = C.White, PlaceholderText = "100", Text = "", Font = F.Mono, TextSize = 18, ClearTextOnFocus = false, Parent = panel })
	Components.corner(6).Parent = amountBox
	Components.button({ text = "GIVE", style = "primary", size = UDim2.fromOffset(140, 40), position = UDim2.fromOffset(216, 392), parent = panel, onClick = function()
		send("Give")
	end })
	Components.button({ text = "TAKE", style = "danger", size = UDim2.fromOffset(140, 40), position = UDim2.fromOffset(366, 392), parent = panel, onClick = function()
		send("Take")
	end })
	status = Components.label({ Text = "", Font = F.Body, TextSize = 14, TextColor3 = C.TextDim, Size = UDim2.new(1, -48, 0, 20), Position = UDim2.fromOffset(24, 444), Parent = panel })
	Components.button({ text = "REFRESH", size = UDim2.fromOffset(140, 40), position = UDim2.new(0, 24, 1, -18), anchor = Vector2.new(0, 1), style = "ghost", parent = panel, onClick = refresh })
	Components.button({ text = "BACK", size = UDim2.fromOffset(140, 40), position = UDim2.new(1, -24, 1, -18), anchor = Vector2.new(1, 1), style = "ghost", parent = panel, onClick = function()
		Components.hide(panel)
	end })
end

function AdminUI.isAdmin(): boolean
	return Players.LocalPlayer:GetAttribute("IsAdmin") == true
end

function AdminUI.show()
	if not AdminUI.isAdmin() then
		return
	end
	status.Text = ""
	Components.show(panel)
	refresh()
end

function AdminUI.hide()
	if panel then
		Components.hide(panel, true)
	end
end

return AdminUI
