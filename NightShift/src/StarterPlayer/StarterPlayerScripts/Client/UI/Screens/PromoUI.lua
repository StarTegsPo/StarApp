--!strict
-- PromoUI: enter a promo code. The server validates everything.

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local UIConfig = require(Shared.Config.UIConfig)
local Net = require(Shared.Util.Net)
local Components = require(script.Parent.Parent.Components)

local C = UIConfig.Colors
local F = UIConfig.Fonts
local create = Components.create

local PromoUI = {}

local panel: Frame
local box: TextBox
local result: TextLabel
local redeemButton: TextButton
local busy = false

local function redeem()
	if busy or #box.Text < 3 then
		return
	end
	busy = true
	Components.setDisabled(redeemButton, true)
	result.Text = "Checking..."
	result.TextColor3 = C.TextDim
	local response = Net.invoke("RedeemCode", box.Text)
	if type(response) == "table" then
		result.Text = tostring(response.message)
		result.TextColor3 = if response.ok then C.Green else C.RedBright
		if response.ok then
			box.Text = ""
		end
	else
		result.Text = "No answer from the server. Try again."
		result.TextColor3 = C.RedBright
	end
	task.wait(1.5) -- matches the server rate limit; prevents spam
	busy = false
	Components.setDisabled(redeemButton, false)
	-- the answer is a temporary message: it fades after a few seconds
	local shown = result.Text
	task.delay(4, function()
		if result.Text == shown then
			result.Text = ""
		end
	end)
end

function PromoUI.build(parent: Frame)
	panel = Components.panel({ Name = "Codes", Size = UDim2.fromOffset(520, 280), Position = UDim2.new(0.5, 120, 0.5, 0), AnchorPoint = Vector2.new(0, 0.5), Visible = false, Parent = parent })
	Components.label({ Text = "PROMO CODES", Font = F.Title, TextSize = 32, Size = UDim2.new(1, -40, 0, 44), Position = UDim2.fromOffset(24, 14), Parent = panel })
	Components.label({ Text = "Codes are case-insensitive. Each code works once per player.", Font = F.Body, TextSize = 13, TextColor3 = C.TextDim, Size = UDim2.new(1, -48, 0, 18), Position = UDim2.fromOffset(24, 60), Parent = panel })
	local holder = create("Frame", { Size = UDim2.new(1, -220, 0, 48), Position = UDim2.fromOffset(24, 96), BackgroundColor3 = C.Background, BorderSizePixel = 0, Parent = panel })
	Components.corner(6).Parent = holder
	Components.stroke(C.Stroke, 1, 0.2).Parent = holder
	box = create("TextBox", { Size = UDim2.new(1, -20, 1, 0), Position = UDim2.fromOffset(10, 0), BackgroundTransparency = 1, PlaceholderText = "ENTER CODE", PlaceholderColor3 = C.TextFaint, Text = "", Font = F.Mono, TextSize = 20, TextColor3 = C.White, ClearTextOnFocus = false, Parent = holder })
	box:GetPropertyChangedSignal("Text"):Connect(function()
		local clean = string.upper((string.gsub(box.Text, "[^%w_]", "")))
		clean = string.sub(clean, 1, 24)
		if clean ~= box.Text then
			box.Text = clean
		end
	end)
	box.FocusLost:Connect(function(enter)
		if enter then
			task.spawn(redeem)
		end
	end)
	redeemButton = Components.button({ text = "REDEEM", style = "primary", size = UDim2.fromOffset(170, 48), position = UDim2.new(1, -24, 0, 96), anchor = Vector2.new(1, 0), parent = panel, onClick = redeem })
	result = Components.label({ Text = "", Font = F.Bold, TextSize = 14, Size = UDim2.new(1, -48, 0, 40), Position = UDim2.fromOffset(24, 156), Parent = panel })
	Components.button({ text = "BACK", size = UDim2.fromOffset(160, 42), position = UDim2.new(1, -24, 1, -18), anchor = Vector2.new(1, 1), style = "ghost", parent = panel, onClick = function()
		Components.hide(panel)
	end })
end

function PromoUI.show()
	result.Text = ""
	Components.show(panel)
end

function PromoUI.hide()
	Components.hide(panel, true)
end

return PromoUI
