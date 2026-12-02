--!strict
-- GameHUD: everything on screen during a shift.
--   top-left     day + timer (FRENZY when it runs out)
--   top-right    shopping list (have / need / carried) + quota counter
--   bottom-mid   NOISE METER (5 levels, smooth, pulses when critical) + hands
--   bottom-left  lives (hearts), stamina, flashlight battery
--   bottom-right contextual key hints
--   top-center   toasts + event banner;  spectator bar when dead

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local HttpService = game:GetService("HttpService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local UIConfig = require(Shared.Config.UIConfig)
local NoiseConfig = require(Shared.Config.NoiseConfig)
local ProductConfig = require(Shared.Config.ProductConfig)
local GameConfig = require(Shared.Config.GameConfig)
local Format = require(Shared.Util.Format)
local AudioPlayer = require(Shared.Util.AudioPlayer)
local Components = require(script.Parent.Parent.Components)
local Notifications = require(script.Parent.Parent.Notifications)
local ClientState = require(script.Parent.Parent.Parent.ClientState)

local C = UIConfig.Colors
local F = UIConfig.Fonts
local create = Components.create
local player = Players.LocalPlayer

local GameHUD = {}

local root: Frame
local dayLabel: TextLabel
local timerLabel: TextLabel
local listFrame: Frame
local listHeader: TextLabel
local listRows: Frame
local listStatus: TextLabel
local noiseFill: Frame
local noiseLevelLabel: TextLabel
local noiseValueLabel: TextLabel
local noiseHolder: Frame
local noiseGlow: UIStroke
local segments: { Frame } = {}
local livesFrame: Frame
local pips: { Frame } = {}
local staminaFill: Frame
local boostLabel: TextLabel
local cartCountLabel: TextLabel? = nil
local boostTicking = false
local batteryFill: Frame
local batteryLabel: TextLabel
local handSlots: { Frame } = {}
local hintsLabel: TextLabel
local banner: TextLabel
local bannerSub: TextLabel
local spectateBar: Frame
local spectateLabel: TextLabel
local statusLabel: TextLabel
local objectiveLabel: TextLabel
local intelLabel: TextLabel
local evacCard: Frame
local evacLabel: TextLabel
local evacFill: Frame
local classBadge: TextLabel
local compactList = false
local listExpandToken = 0
local powerChip: TextLabel
local dangerChip: TextLabel
local objectiveCard: Frame
local listBar: Frame
local breathCard: Frame
local breathFill: Frame
local breathHint: TextLabel
local captionHolder: Frame
local previousHave: { [string]: number } = {}
GameHUD.MobileContainer = nil :: Frame?
GameHUD.PauseButton = nil :: TextButton?

local sideTaskList: Frame
local itemChip: Frame
local itemLabel: TextLabel
local markerFolder: Folder? = nil
local taskMarkers: { [number]: Instance } = {}
local displayedNoise = 0
local lastLives = -1

----------------------------------------------------------------------
-- build helpers
----------------------------------------------------------------------
local function card(props: { [string]: any }): Frame
	local frame = create("Frame", {
		BackgroundColor3 = C.Background,
		BackgroundTransparency = 0.25,
		BorderSizePixel = 0,
	})
	for k, v in props do
		(frame :: any)[k] = v
	end
	Components.corner(6).Parent = frame
	Components.stroke(C.Stroke, 1, 0.5).Parent = frame
	return frame
end

local function bar(parent: Instance, position: UDim2, size: UDim2, color: Color3): Frame
	local track = create("Frame", { Size = size, Position = position, BackgroundColor3 = C.PanelLight, BorderSizePixel = 0, Parent = parent })
	Components.corner(3).Parent = track
	local fill = create("Frame", { Name = "Fill", Size = UDim2.fromScale(1, 1), BackgroundColor3 = color, BorderSizePixel = 0, Parent = track })
	Components.corner(3).Parent = fill
	return fill
end

-- a HEART drawn from three shapes (two round lobes + a square turned 45°):
-- no image asset needed, scales cleanly on every screen
local function makeHeart(parent: Instance, i: number): Frame
	local heart = create("Frame", { Name = "Heart" .. i, Size = UDim2.fromOffset(24, 22), Position = UDim2.fromOffset(24 + (i - 1) * 34, 38), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundTransparency = 1, Parent = parent })
	create("UIScale", { Parent = heart })
	local body = create("Frame", { Name = "Body", Size = UDim2.fromOffset(14, 14), Position = UDim2.new(0.5, 0, 0, 13), AnchorPoint = Vector2.new(0.5, 0.5), Rotation = 45, BackgroundColor3 = C.RedBright, BorderSizePixel = 0, Parent = heart })
	Components.corner(2).Parent = body
	for _, side in { -1, 1 } do
		local lobe = create("Frame", { Name = "Lobe", Size = UDim2.fromOffset(12, 12), Position = UDim2.new(0.5, side * 5, 0, 7), AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = C.RedBright, BorderSizePixel = 0, Parent = heart })
		create("UICorner", { CornerRadius = UDim.new(0.5, 0), Parent = lobe })
	end
	return heart
end

-- colour + fill of a heart (full = red, lost = dim outline-grey)
local function paintHeart(heart: Frame, color: Color3, transparency: number)
	for _, part in heart:GetChildren() do
		if part:IsA("Frame") then
			part.BackgroundColor3 = color
			part.BackgroundTransparency = transparency
		end
	end
end
GameHUD.paintHeart = paintHeart

function GameHUD.build(parent: Frame)
	root = create("Frame", { Name = "GameHUD", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false, Parent = parent })

	-- DAY + TIMER ---------------------------------------------------------
	-- one card: shift + timer + class (top row), power + danger (status row)
	local dayCard = card({ Name = "ShiftCard", Size = UDim2.fromOffset(250, 108), Position = UDim2.fromOffset(24, 68), Parent = root })
	dayLabel = Components.label({ Text = "DAY 1 / 5", Font = F.Title, TextSize = 26, TextScaled = true, Size = UDim2.new(1, -120, 0, 30), Position = UDim2.fromOffset(14, 8), Parent = dayCard })
	create("UITextSizeConstraint", { MaxTextSize = 26, Parent = dayLabel })
	timerLabel = Components.label({ Text = "00:00", Font = F.Mono, TextSize = 26, TextColor3 = C.White, Size = UDim2.new(1, -24, 0, 30), Position = UDim2.fromOffset(14, 40), Parent = dayCard })
	statusLabel = Components.label({ Text = "", Font = F.Bold, TextSize = 12, TextColor3 = C.Amber, TextXAlignment = Enum.TextXAlignment.Right, Size = UDim2.new(1, -24, 0, 30), Position = UDim2.fromOffset(10, 42), Parent = dayCard })

	-- OBJECTIVE (always tells the crew what to do next) -------------------
	objectiveCard = card({ Size = UDim2.fromOffset(0, 34), AutomaticSize = Enum.AutomaticSize.X, Position = UDim2.fromOffset(24, 184), Parent = root })
	Components.padding(0, 12).Parent = objectiveCard
	create("Frame", { Size = UDim2.new(0, 3, 1, -12), Position = UDim2.new(0, -8, 0, 6), BackgroundColor3 = C.RedBright, BorderSizePixel = 0, Parent = objectiveCard })
	objectiveLabel = Components.label({ Text = "", Font = F.Bold, TextSize = 14, AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 34), TextWrapped = false, Parent = objectiveCard })
	-- OPTIONAL TASKS (SideTaskService) under the objective -----------------
	sideTaskList = create("Frame", { Name = "SideTasks", Size = UDim2.fromOffset(320, 0), AutomaticSize = Enum.AutomaticSize.Y, Position = UDim2.fromOffset(24, 252), BackgroundTransparency = 1, Parent = root })
	local stl = Components.list(4, Enum.FillDirection.Vertical, Enum.HorizontalAlignment.Left)
	stl.SortOrder = Enum.SortOrder.LayoutOrder
	stl.Parent = sideTaskList
	-- SHIFT TOOL (shapliki item) chip, bottom centre above the cart counter
	itemChip = card({ Name = "ItemChip", Size = UDim2.fromOffset(0, 30), AutomaticSize = Enum.AutomaticSize.X, Position = UDim2.new(0.5, 0, 1, -152), AnchorPoint = Vector2.new(0.5, 1), Visible = false, Parent = root })
	Components.padding(0, 12).Parent = itemChip
	itemLabel = Components.label({ Text = "", Font = F.Bold, TextSize = 13, TextColor3 = C.Amber, AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 30), TextWrapped = false, Parent = itemChip })
	-- class badge + Observer intel
	classBadge = Components.label({ Text = "", Font = F.Heading, TextSize = 11, TextScaled = true, TextXAlignment = Enum.TextXAlignment.Center, BackgroundColor3 = C.PanelLight, BackgroundTransparency = 0.2, Size = UDim2.fromOffset(96, 20), Position = UDim2.new(1, -106, 0, 12), Parent = dayCard })
	create("UITextSizeConstraint", { MaxTextSize = 11, Parent = classBadge })
	Components.corner(4).Parent = classBadge
	-- status row: electricity + danger (always visible, compact)
	local function chip(name: string, x: number): TextLabel
		local c = Components.label({ Name = name, Text = "", Font = F.Heading, TextSize = 11, TextScaled = true, TextXAlignment = Enum.TextXAlignment.Center, BackgroundColor3 = C.Background, BackgroundTransparency = 0.1, Size = UDim2.new(0.5, -17, 0, 22), Position = UDim2.new(x, if x == 0 then 14 else 3, 1, -30), Parent = dayCard })
		create("UITextSizeConstraint", { MaxTextSize = 12, Parent = c })
		Components.corner(4).Parent = c
		Components.stroke(C.Stroke, 1, 0.4).Parent = c
		return c
	end
	powerChip = chip("PowerChip", 0)
	dangerChip = chip("DangerChip", 0.5)
	intelLabel = Components.label({ Text = "", Font = F.Bold, TextSize = 13, TextColor3 = Color3.fromRGB(220, 150, 230), AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 20), Position = UDim2.fromOffset(28, 226), TextWrapped = false, Parent = root })

	-- SHOPPING LIST -------------------------------------------------------
	listFrame = card({ Name = "ShoppingList", Size = UDim2.fromOffset(290, 60), AutomaticSize = Enum.AutomaticSize.Y, Position = UDim2.new(1, -24, 0, 68), AnchorPoint = Vector2.new(1, 0), Parent = root })
	Components.padding(12).Parent = listFrame
	Components.list(6).Parent = listFrame
	listHeader = Components.label({ Text = "SHOPPING LIST", Font = F.Heading, TextSize = 15, Size = UDim2.new(1, 0, 0, 20), LayoutOrder = 1, Parent = listFrame })
	local barTrack = create("Frame", { Size = UDim2.new(1, 0, 0, 4), BackgroundColor3 = C.PanelLight, BorderSizePixel = 0, LayoutOrder = 1, Parent = listFrame })
	Components.corner(2).Parent = barTrack
	listBar = create("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = C.Green, BorderSizePixel = 0, Parent = barTrack })
	Components.corner(2).Parent = listBar
	listRows = create("Frame", { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = 2, Parent = listFrame })
	Components.list(4).Parent = listRows
	listStatus = Components.label({ Text = "", Font = F.Bold, TextSize = 13, TextColor3 = C.Green, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 3, Parent = listFrame })
	-- phones: the list is collapsed to its header + progress so it never runs
	-- into the touch buttons; tap it to see the items for a few seconds
	-- (the tap target sits on the HEADER label: a child of the list frame
	-- itself would be laid out by its UIListLayout and blow the card up)
	local listToggle = create("TextButton", { Name = "ListToggle", Text = "", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 1, 10), ZIndex = 5, Parent = listHeader })
	listToggle.Activated:Connect(function()
		if compactList then
			listExpandToken += 1
			local token = listExpandToken
			listRows.Visible = true
			task.delay(6, function()
				if token == listExpandToken and compactList then
					listRows.Visible = false
				end
			end)
		end
	end)
	GameHUD.setCompactList(UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled)

	-- NOISE METER ---------------------------------------------------------
	noiseHolder = card({ Name = "NoiseMeter", Size = UDim2.fromOffset(420, 64), Position = UDim2.new(0.5, 0, 1, -24), AnchorPoint = Vector2.new(0.5, 1), Parent = root })
	noiseGlow = noiseHolder:FindFirstChildOfClass("UIStroke") :: UIStroke
	Components.label({ Text = "NOISE", Font = F.Heading, TextSize = 13, TextColor3 = C.TextDim, Size = UDim2.fromOffset(80, 16), Position = UDim2.fromOffset(14, 8), Parent = noiseHolder })
	noiseLevelLabel = Components.label({ Text = "SILENT", Font = F.Heading, TextSize = 13, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, -28, 0, 16), Position = UDim2.fromOffset(14, 8), Parent = noiseHolder })
	noiseValueLabel = Components.label({ Text = "0%", Font = F.Mono, TextSize = 14, TextXAlignment = Enum.TextXAlignment.Right, Size = UDim2.new(1, -28, 0, 16), Position = UDim2.fromOffset(14, 8), Parent = noiseHolder })
	local track = create("Frame", { Size = UDim2.new(1, -28, 0, 18), Position = UDim2.fromOffset(14, 32), BackgroundColor3 = C.Black, BorderSizePixel = 0, ClipsDescendants = true, Parent = noiseHolder })
	Components.corner(4).Parent = track
	noiseFill = create("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = NoiseConfig.Levels[1].color, BorderSizePixel = 0, Parent = track })
	create("UIGradient", { Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 0) }), Parent = noiseFill })
	for i = 1, 4 do
		create("Frame", { Size = UDim2.new(0, 2, 1, 0), Position = UDim2.fromScale(i * 0.2, 0), BackgroundColor3 = C.Background, BorderSizePixel = 0, ZIndex = 2, Parent = track })
	end
	for i, level in NoiseConfig.Levels do
		local seg = create("Frame", { Size = UDim2.new(0.2, -2, 0, 3), Position = UDim2.new((i - 1) * 0.2, 1, 1, 4), BackgroundColor3 = level.color, BackgroundTransparency = 0.7, BorderSizePixel = 0, Parent = track.Parent })
		seg.Position = UDim2.new(0, 14 + (i - 1) * (392 / 5), 0, 54)
		seg.Size = UDim2.fromOffset(392 / 5 - 3, 3)
		segments[i] = seg
	end

	-- CART (no hand inventory: what is in YOUR cart, 5 slots) -------------
	local hands = create("Frame", { Name = "CartSlots", Size = UDim2.fromOffset(GameConfig.CartCapacity * 52, 46), Position = UDim2.new(0.5, 0, 1, -98), AnchorPoint = Vector2.new(0.5, 1), BackgroundTransparency = 1, Parent = root })
	hands.Size = UDim2.fromOffset(150, 26)
	cartCountLabel = Components.label({ Name = "CartCount", Text = "CART 0 / 5", Font = F.Bold, TextSize = 14, TextColor3 = C.TextDim, TextXAlignment = Enum.TextXAlignment.Center, BackgroundColor3 = C.Background, BackgroundTransparency = 0.35, Size = UDim2.fromScale(1, 1), Parent = hands })
	Components.corner(6).Parent = cartCountLabel :: any
	-- (no inventory squares: only the cart counter text)

	-- LIVES / STAMINA / BATTERY ------------------------------------------
	livesFrame = card({ Name = "LivesCard", Size = UDim2.fromOffset(250, 104), Position = UDim2.new(0, 24, 1, -24), AnchorPoint = Vector2.new(0, 1), Parent = root })
	Components.label({ Text = "LIVES", Font = F.Heading, TextSize = 12, TextColor3 = C.TextDim, Size = UDim2.fromOffset(80, 14), Position = UDim2.fromOffset(14, 8), Parent = livesFrame })
	for i = 1, 5 do
		pips[i] = makeHeart(livesFrame, i)
	end
	Components.label({ Text = "STAMINA", Font = F.Bold, TextSize = 10, TextColor3 = C.TextDim, Size = UDim2.fromOffset(80, 12), Position = UDim2.fromOffset(14, 58), Parent = livesFrame })
	staminaFill = bar(livesFrame, UDim2.fromOffset(80, 61), UDim2.new(1, -96, 0, 6), C.White)
	-- spicy chips boost timer (above the lives card)
	boostLabel = Components.label({ Name = "Boost", Text = "", Font = F.Bold, TextSize = 13, TextColor3 = Color3.fromRGB(255, 140, 60), Size = UDim2.new(1, 0, 0, 18), Position = UDim2.new(0, 2, 0, -22), Visible = false, Parent = livesFrame })
	batteryLabel = Components.label({ Text = "LIGHT 100%", Font = F.Bold, TextSize = 10, TextColor3 = C.TextDim, Size = UDim2.fromOffset(80, 12), Position = UDim2.fromOffset(14, 78), Parent = livesFrame })
	batteryFill = bar(livesFrame, UDim2.fromOffset(80, 81), UDim2.new(1, -96, 0, 6), C.Amber)

	-- HINTS ---------------------------------------------------------------
	hintsLabel = Components.label({ Text = "", Font = F.Body, TextSize = 13, TextColor3 = C.TextDim, TextXAlignment = Enum.TextXAlignment.Right, Size = UDim2.fromOffset(420, 90), Position = UDim2.new(1, -24, 1, -24), AnchorPoint = Vector2.new(1, 1), TextYAlignment = Enum.TextYAlignment.Bottom, Parent = root })

	-- TOASTS + BANNER -----------------------------------------------------
	banner = Components.label({ Text = "", Font = F.Title, TextSize = 46, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = C.RedBright, Size = UDim2.new(1, 0, 0, 60), Position = UDim2.fromScale(0, 0.24), TextTransparency = 1, Parent = root })
	bannerSub = Components.label({ Text = "", Font = F.Body, TextSize = 18, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = C.White, Size = UDim2.new(1, 0, 0, 26), Position = UDim2.new(0, 0, 0.24, 62), TextTransparency = 1, Parent = root })

	-- BREATH (hidden) ------------------------------------------------------
	breathCard = card({ Size = UDim2.fromOffset(300, 62), Position = UDim2.new(0.5, 0, 1, -170), AnchorPoint = Vector2.new(0.5, 1), Visible = false, Parent = root })
	Components.label({ Text = "BREATH", Font = F.Heading, TextSize = 12, TextColor3 = C.TextDim, Size = UDim2.fromOffset(80, 14), Position = UDim2.fromOffset(14, 8), Parent = breathCard })
	breathFill = bar(breathCard, UDim2.fromOffset(14, 28), UDim2.new(1, -28, 0, 8), C.White)
	breathHint = Components.label({ Text = "", Font = F.Bold, TextSize = 12, TextColor3 = C.Amber, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, 0, 0, 16), Position = UDim2.fromOffset(0, 42), Parent = breathCard })

	-- EVACUATION (team must gather at the exit) ----------------------------
	evacCard = card({ Size = UDim2.fromOffset(420, 70), Position = UDim2.new(0.5, 0, 0, 118), AnchorPoint = Vector2.new(0.5, 0), Visible = false, Parent = root })
	evacLabel = Components.label({ Text = "", Font = F.Heading, TextSize = 15, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, -24, 0, 34), Position = UDim2.fromOffset(12, 6), Parent = evacCard })
	evacFill = bar(evacCard, UDim2.fromOffset(16, 48), UDim2.new(1, -32, 0, 8), C.Green)

	-- CAPTIONS (accessibility) ---------------------------------------------
	captionHolder = create("Frame", { Size = UDim2.fromOffset(520, 120), Position = UDim2.new(0.5, 0, 1, -240), AnchorPoint = Vector2.new(0.5, 1), BackgroundTransparency = 1, Parent = parent })
	local captionList = Components.list(4, Enum.FillDirection.Vertical, Enum.HorizontalAlignment.Center)
	captionList.VerticalAlignment = Enum.VerticalAlignment.Bottom
	captionList.Parent = captionHolder

	-- SPECTATOR -----------------------------------------------------------
	spectateBar = card({ Size = UDim2.fromOffset(460, 70), Position = UDim2.new(0.5, 0, 1, -24), AnchorPoint = Vector2.new(0.5, 1), Visible = false, Parent = parent })
	Components.label({ Text = "YOU ARE DEAD  ·  SPECTATING", Font = F.Heading, TextSize = 12, TextColor3 = C.RedBright, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, 0, 0, 16), Position = UDim2.fromOffset(0, 8), Parent = spectateBar })
	spectateLabel = Components.label({ Text = "", Font = F.Bold, TextSize = 20, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, -120, 0, 30), Position = UDim2.new(0.5, 0, 0, 30), AnchorPoint = Vector2.new(0.5, 0), Parent = spectateBar })
	GameHUD.SpectatePrev = Components.button({ text = "‹", size = UDim2.fromOffset(44, 40), position = UDim2.new(0, 12, 0, 22), style = "ghost", parent = spectateBar })
	GameHUD.SpectateNext = Components.button({ text = "›", size = UDim2.fromOffset(44, 40), position = UDim2.new(1, -56, 0, 22), style = "ghost", parent = spectateBar })

	-- MOBILE --------------------------------------------------------------
	GameHUD.MobileContainer = create("Frame", { Name = "Mobile", Size = UDim2.fromOffset(260, 260), Position = UDim2.new(1, -24, 1, -130), AnchorPoint = Vector2.new(1, 1), BackgroundTransparency = 1, Visible = UserInputService.TouchEnabled, Parent = root })
	GameHUD.PauseButton = Components.button({ text = "⚙", size = UDim2.fromOffset(44, 44), position = UDim2.new(0, 266, 0, 68), style = "ghost", parent = root })
	GameHUD.PauseButton.Visible = UserInputService.TouchEnabled
end

----------------------------------------------------------------------
-- updates
----------------------------------------------------------------------
-- compact (phones): shopping list rows hidden until the list is tapped
function GameHUD.setCompactList(compact: boolean)
	compactList = compact
	if listRows then
		listRows.Visible = not compact
	end
end

-- electricity + danger chips (4x per second from the render loop)
local statusAcc = 0
function GameHUD.updateStatus()
	if not powerChip then
		return
	end
	local powerOn = ClientState.match("PowerOn") ~= false
	powerChip.Text = if powerOn then "POWER ON" else "POWER OUT"
	powerChip.TextColor3 = if powerOn then C.TextDim else C.RedBright
	local threat = ClientState.match("MonsterThreat") or 0
	local danger = ClientState.get("danger") or 0
	local text, color
	if threat >= 3 and danger > 0.25 then
		text, color = "HUNTED", C.RedBright
	elseif danger > 0.45 then
		text, color = "IT'S CLOSE", C.RedBright
	elseif threat >= 1 or danger > 0.2 then
		text, color = "ALERT", C.Amber
	else
		text, color = "CALM", C.Green
	end
	dangerChip.Text = text
	dangerChip.TextColor3 = color
	local stroke = dangerChip:FindFirstChildOfClass("UIStroke")
	if stroke then
		stroke.Color = if color == C.Green then C.Stroke else color
	end
end

function GameHUD.updateDay()
	local day = ClientState.match("Day") or 1
	dayLabel.Text = string.format("DAY %d / %d", day, ClientState.match("MaxDays") or 5)
end

function GameHUD.updateTimer()
	local left = ClientState.match("TimeLeft") or 0
	if ClientState.match("Frenzy") then
		timerLabel.Text = "FRENZY"
		timerLabel.TextColor3 = C.RedBright
	else
		timerLabel.Text = Format.time(left)
		timerLabel.TextColor3 = if left <= 60 then C.RedBright elseif left <= 120 then C.Amber else C.White
	end
	local status = {}
	local stage = ClientState.match("Stage")
	if stage and stage ~= "None" and stage ~= "" then
		table.insert(status, string.upper(stage))
	end
	if ClientState.match("PowerOn") == false then
		table.insert(status, "NO POWER")
	end
	if ClientState.match("Alarm") then
		table.insert(status, "ALARM")
	end
	statusLabel.Text = table.concat(status, " · ")
end

local DEPT_HINTS = {
	Dairy = "dairy wall (west)",
	Bakery = "bakery (back wall)",
	Produce = "produce (south-west)",
	Canned = "aisles 4-6",
	Grains = "aisles 1-3",
	Snacks = "aisles 7-9",
	Drinks = "aisles 10-12 / cold drinks",
	Meat = "meat & deli (back wall)",
	Frozen = "frozen islands (west)",
}

function GameHUD.updateList()
	for _, child in listRows:GetChildren() do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
	local required = ClientState.required()
	local collected, total = 0, 0
	for i, entry in required do
		local product = ProductConfig.get(entry.id)
		local done = entry.have >= entry.need
		collected += math.min(entry.have, entry.need)
		total += entry.need
		local rowFrame = create("Frame", { Size = UDim2.new(1, 0, 0, 34), BackgroundTransparency = 1, LayoutOrder = i, Parent = listRows })
		local chip = create("Frame", { Size = UDim2.fromOffset(38, 22), Position = UDim2.fromOffset(0, 4), BackgroundColor3 = if product then product.color else C.PanelLight, BorderSizePixel = 0, Parent = rowFrame })
		Components.corner(4).Parent = chip
		Components.label({ Text = if product then product.icon else "?", Font = F.Bold, TextSize = 11, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = if product and (product.color.R + product.color.G + product.color.B) > 2 then C.Black else C.White, Size = UDim2.fromScale(1, 1), Parent = chip })
		local name = if product then product.displayName else entry.id
		Components.label({ Text = if done then string.format("<s>%s</s>", name) else name, Font = F.Bold, TextSize = 14, TextColor3 = if done then C.TextFaint else C.White, Size = UDim2.new(1, -130, 0, 18), Position = UDim2.fromOffset(48, 0), TextWrapped = false, Parent = rowFrame })
		Components.label({ Text = if product then (DEPT_HINTS[product.department] or product.department) else "", Font = F.Body, TextSize = 11, TextColor3 = C.TextFaint, Size = UDim2.new(1, -130, 0, 14), Position = UDim2.fromOffset(48, 18), TextWrapped = false, Parent = rowFrame })
		local extras = {}
		if (entry.cart or 0) > 0 and not done then
			table.insert(extras, string.format('<font color="#8FB4E0">%d in cart</font>', entry.cart))
		end
		if (entry.carried or 0) > 0 then
			table.insert(extras, string.format('<font color="#D7A546">%d in hands</font>', entry.carried))
		end
		local countLabel = Components.label({
			Text = (if done then "✓ " else "") .. string.format("%d/%d", entry.have, entry.need) .. (if #extras > 0 then "\n" .. table.concat(extras, " ") else ""),
			Font = F.Mono,
			TextSize = 13,
			TextColor3 = if done then C.Green else C.White,
			TextXAlignment = Enum.TextXAlignment.Right,
			Size = UDim2.new(0, 120, 1, 0),
			Position = UDim2.new(1, -120, 0, 0),
			Parent = rowFrame,
		})
		-- completion pop: a product line just got finished
		if done and (previousHave[entry.id] or 0) < entry.need then
			local scale = create("UIScale", { Scale = 1.35, Parent = countLabel })
			Components.tween(scale, TweenInfo.new(0.45, Enum.EasingStyle.Back), { Scale = 1 })
			AudioPlayer.play("UIClick", nil, 0.8, AudioPlayer.Groups.UI)
		end
		previousHave[entry.id] = entry.have
	end
	if #required == 0 then
		previousHave = {}
	end
	listHeader.Text = string.format("SHOPPING LIST   %d / %d SCANNED", collected, total)
	Components.tween(listBar, UIConfig.Tween.Normal, { Size = UDim2.fromScale(if total > 0 then collected / total else 0, 1) })
	if ClientState.match("QuotaComplete") then
		listStatus.Text = "LIST COMPLETE · EVERYONE TO THE SAFE ZONE BY THE EXIT"
		listStatus.TextColor3 = C.Green
	else
		listStatus.Text = "Products count once scanned in a checkout lane"
		listStatus.TextColor3 = C.TextFaint
	end
end

function GameHUD.updateEvacuation()
	local stage = ClientState.match("Stage")
	evacCard.Visible = stage == "Escape"
	if not evacCard.Visible then
		return
	end
	local progress = ClientState.match("EvacProgress") or 0
	local outside = ClientState.match("EvacOutside") or 0
	evacFill.Size = UDim2.fromScale(math.clamp(progress, 0, 1), 1)
	if outside > 0 then
		evacLabel.Text = string.format("GET TO THE EXIT · %d crew member%s still outside", outside, if outside == 1 then " is" else "s are")
		evacLabel.TextColor3 = C.Amber
	else
		evacLabel.Text = "EVERYONE IS HERE · HOLD POSITION..."
		evacLabel.TextColor3 = C.Green
	end
end

function GameHUD.updateClass()
	local ClassConfig = require(Shared.Config.ClassConfig)
	local def = ClassConfig.get(player:GetAttribute("Class"))
	classBadge.Text = def.name
	classBadge.TextColor3 = def.color
	intelLabel.Text = if def.mods.intel then (player:GetAttribute("Intel") or "") else ""
end

function GameHUD.updateObjective()
	-- a power cut turns into the crew's current task
	local powerTask = ClientState.inMatch() and ClientState.match("PowerOn") == false and ClientState.match("PowerTask") == true
	local text = if powerTask then "TASK: turn the power back on at the MAIN BREAKER (electrical room, staff wing)" else (ClientState.match("Objective") or "")
	objectiveCard.Visible = text ~= ""
	if objectiveLabel.Text ~= text then
		objectiveLabel.Text = string.upper(text)
		objectiveLabel.TextTransparency = 1
		Components.tween(objectiveLabel, UIConfig.Tween.Slow, { TextTransparency = 0 })
		local stroke = objectiveCard:FindFirstChildOfClass("UIStroke") :: UIStroke
		stroke.Color = C.RedBright
		stroke.Transparency = 0
		Components.tween(stroke, TweenInfo.new(1.2), { Transparency = 0.5, Color = C.Stroke })
	end
end

----------------------------------------------------------------------
-- optional tasks / shift tool / team signals
----------------------------------------------------------------------
local function markers(): Folder
	if markerFolder and markerFolder.Parent then
		return markerFolder
	end
	local f = Instance.new("Folder")
	f.Name = "NS_Markers"
	f.Parent = workspace.CurrentCamera or workspace
	markerFolder = f
	return f
end

-- a billboard in the world at a position (local only)
local function worldMarker(position: Vector3, text: string, color: Color3, lifetime: number?): Instance
	local anchor = Instance.new("Part")
	anchor.Name = "Marker"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	anchor.Position = position + Vector3.new(0, 4, 0)
	local gui = create("BillboardGui", { Size = UDim2.fromOffset(150, 34), AlwaysOnTop = true, LightInfluence = 0, MaxDistance = 600, Parent = anchor })
	local label = Components.label({ Text = text, Font = F.Heading, TextSize = 13, TextScaled = true, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = color, BackgroundColor3 = C.Background, BackgroundTransparency = 0.35, Size = UDim2.fromScale(1, 1), Parent = gui })
	Components.corner(6).Parent = label
	Components.stroke(color, 1, 0.3).Parent = label
	anchor.Parent = markers()
	if lifetime then
		task.delay(lifetime, function()
			if anchor.Parent then
				Components.tween(label, UIConfig.Tween.Slow, { TextTransparency = 1, BackgroundTransparency = 1 })
				task.wait(0.6)
				anchor:Destroy()
			end
		end)
	end
	return anchor
end

function GameHUD.updateSideTasks()
	if not sideTaskList then
		return
	end
	local ok, list = pcall(function()
		return HttpService:JSONDecode(ClientState.match("SideTasks") or "[]")
	end)
	if not ok or type(list) ~= "table" then
		list = {}
	end
	for _, child in sideTaskList:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
	local alive: { [number]: boolean } = {}
	for i, t in list do
		local row = card({ Size = UDim2.fromOffset(0, 26), AutomaticSize = Enum.AutomaticSize.X, LayoutOrder = i, Parent = sideTaskList })
		Components.padding(0, 10).Parent = row
		Components.label({
			Text = (if t.done then "✓ " else "◆ ") .. tostring(t.title),
			Font = F.Bold,
			TextSize = 12,
			TextColor3 = if t.done then C.Green else C.Amber,
			AutomaticSize = Enum.AutomaticSize.X,
			Size = UDim2.fromOffset(0, 26),
			TextWrapped = false,
			Parent = row,
		})
		if not t.done then
			alive[t.id] = true
			if not taskMarkers[t.id] then
				taskMarkers[t.id] = worldMarker(Vector3.new(t.x, t.y, t.z), "OPTIONAL TASK", C.Amber, nil)
			end
		end
	end
	for id, marker in taskMarkers do
		if not alive[id] then
			marker:Destroy()
			taskMarkers[id] = nil
		end
	end
end

-- shift tool chip: count left and the shift limit
function GameHUD.updateItems()
	if not itemChip then
		return
	end
	local ItemConfig = require(Shared.Config.ItemConfig)
	local profile = ClientState.get("profile")
	local items = profile and profile.items or {}
	local touch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
	for _, id in ItemConfig.Order do
		local def = ItemConfig.Items[id]
		local count = items[id] or 0
		if count > 0 and ClientState.inMatch() then
			local used = player:GetAttribute("ItemUses_" .. id) or 0
			itemChip.Visible = true
			itemLabel.Text = string.format("%s ×%d  ·  %d/%d this shift  ·  %s", def.name, count, used, def.perShift, if touch then "ITEM" else "[G]")
			itemLabel.TextColor3 = if used >= def.perShift then C.TextFaint else C.Amber
			return
		end
	end
	itemChip.Visible = false
end

local SIGNAL_STYLE = {
	Danger = { "DANGER!", C.RedBright },
	Found = { "FOUND IT", C.Green },
	Help = { "NEED HELP", Color3.fromRGB(120, 190, 255) },
	Done = { "DONE", C.White },
}
GameHUD.SignalStyle = SIGNAL_STYLE

-- a crew member's signal: one message + a marker where they stood (6 s)
function GameHUD.showSignal(fromName: string, kind: string, position: Vector3?)
	local style = SIGNAL_STYLE[kind]
	if not style then
		return
	end
	Notifications.push(fromName .. ": " .. style[1], "team", 4)
	if position then
		worldMarker(position, fromName .. ": " .. style[1], style[2], 6)
	end
	AudioPlayer.play("UIClick", nil, 0.7, AudioPlayer.Groups.UI)
end

function GameHUD.clearMarkers()
	for id, marker in taskMarkers do
		marker:Destroy()
		taskMarkers[id] = nil
	end
	if markerFolder then
		markerFolder:ClearAllChildren()
	end
end

function GameHUD.updateBreath()
	local hidden = player:GetAttribute("Hidden") == true
	breathCard.Visible = hidden
	if not hidden then
		return
	end
	local breath = player:GetAttribute("Breath") or 100
	breathFill.Size = UDim2.fromScale(math.clamp(breath / 100, 0, 1), 1)
	breathFill.BackgroundColor3 = if breath < 30 then C.RedBright elseif player:GetAttribute("HoldingBreath") then C.Amber else C.White
	local touch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
	if player:GetAttribute("MonsterNear") then
		breathHint.Text = if player:GetAttribute("HoldingBreath") then "HOLDING YOUR BREATH..." elseif touch then "IT'S CLOSE - HOLD THE BREATH BUTTON" else "IT'S CLOSE - HOLD [SPACE] TO HOLD YOUR BREATH"
		breathHint.TextColor3 = C.RedBright
	else
		breathHint.Text = "Stay still. Leave with [E]."
		breathHint.TextColor3 = C.TextDim
	end
end

function GameHUD.caption(text: string)
	if not captionHolder then
		return
	end
	local label = Components.label({ Text = text, Font = F.Bold, TextSize = 15, TextColor3 = C.White, BackgroundTransparency = 0.35, BackgroundColor3 = C.Black, AutomaticSize = Enum.AutomaticSize.X, Size = UDim2.fromOffset(0, 24), TextWrapped = false, Parent = captionHolder })
	Components.padding(2, 10).Parent = label
	task.delay(3.5, function()
		if label.Parent then
			Components.tween(label, UIConfig.Tween.Normal, { TextTransparency = 1, BackgroundTransparency = 1 })
			task.wait(0.3)
			label:Destroy()
		end
	end)
	local count = 0
	for _, child in captionHolder:GetChildren() do
		if child:IsA("TextLabel") then
			count += 1
		end
	end
	if count > 3 then
		for _, child in captionHolder:GetChildren() do
			if child:IsA("TextLabel") and child ~= label then
				child:Destroy()
				break
			end
		end
	end
end

function GameHUD.updateHands()
	-- how full YOUR cart is (the server keeps the CartCount attribute)
	local count = player:GetAttribute("CartCount") or 0
	if cartCountLabel then
		cartCountLabel.Text = string.format("CART %d / %d", count, GameConfig.CartCapacity)
		cartCountLabel.TextColor3 = if count >= GameConfig.CartCapacity then C.Amber else C.TextDim
	end
	for i, slot in handSlots do
		local text = slot:FindFirstChild("Text") :: TextLabel
		if i <= count then
			text.Text = ""
			slot.BackgroundColor3 = if count >= GameConfig.CartCapacity then C.Amber else C.Green
			slot.BackgroundTransparency = 0.15
		else
			text.Text = ""
			slot.BackgroundColor3 = C.Background
			slot.BackgroundTransparency = 0.45
		end
	end
end

function GameHUD.updateLives(animated: boolean)
	local lives = player:GetAttribute("Lives") or 0
	local maxLives = player:GetAttribute("MaxLives") or 5
	for i, heart in pips do
		heart.Visible = i <= maxLives
		local alive = i <= lives
		local scale = heart:FindFirstChildOfClass("UIScale") :: UIScale
		if animated and lastLives > lives and i > lives and i <= lastLives then
			-- lost life: the heart pops white, then fades to an empty grey heart
			scale.Scale = 1.8
			paintHeart(heart, C.White, 0)
			Components.tween(scale, TweenInfo.new(0.5, Enum.EasingStyle.Back), { Scale = 1 })
			task.delay(0.15, function()
				paintHeart(heart, C.TextFaint, 0.55)
			end)
		else
			paintHeart(heart, if alive then C.RedBright else C.TextFaint, if alive then 0 else 0.55)
		end
	end
	-- a slow heartbeat pulse on the LAST heart
	if pips[1] then
		local scale = pips[1]:FindFirstChildOfClass("UIScale") :: UIScale
		if lives == 1 then
			Components.tween(scale, TweenInfo.new(0.35, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Scale = 1.15 })
		elseif not animated then
			Components.tween(scale, TweenInfo.new(0.2), { Scale = 1 }) -- (a new tween ends the pulse)
		end
	end
	lastLives = lives
end

function GameHUD.updateStamina()
	local stamina = player:GetAttribute("Stamina") or 100
	local boostUntil = player:GetAttribute("BoostUntil")
	local left = if typeof(boostUntil) == "number" then boostUntil - workspace:GetServerTimeNow() else 0
	boostLabel.Visible = left > 0
	if left > 0 then
		boostLabel.Text = string.format("SPICY CHIPS · FASTER RUN %ds", math.ceil(left))
		if not boostTicking then
			boostTicking = true
			task.delay(1, function()
				boostTicking = false
				GameHUD.updateStamina()
			end)
		end
	end
	Components.tween(staminaFill, UIConfig.Tween.Fast, { Size = UDim2.fromScale(math.clamp(stamina / GameConfig.Movement.StaminaMax, 0, 1), 1) })
	staminaFill.BackgroundColor3 = if player:GetAttribute("MoveMode") == "Exhausted" or stamina < GameConfig.Movement.ExhaustedThreshold then C.RedBright else C.White
	local battery = player:GetAttribute("Battery") or 100
	batteryFill.Size = UDim2.fromScale(math.clamp(battery / 100, 0, 1), 1)
	batteryFill.BackgroundColor3 = if battery < 20 then C.RedBright else C.Amber
	batteryLabel.Text = string.format("LIGHT %d%%%s", battery, if player:GetAttribute("Flashlight") then " ON" else "")
end

function GameHUD.updateHints()
	local touch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
	if touch then
		hintsLabel.Text = ""
		return
	end
	local lines = {}
	if player:GetAttribute("Hidden") then
		table.insert(lines, "<b>[Space]</b> hold breath  ·  <b>[E]</b> leave hiding spot")
	else
		table.insert(lines, "<b>[C]</b> sneak   <b>[Shift]</b> run   <b>[F]</b> flashlight")
		if player:GetAttribute("Pushing") then
			table.insert(lines, "don't crash your cart - it's LOUD")
		else
			table.insert(lines, "<b>[Q]</b> take your cart back")
		end
	end
	table.insert(lines, "<b>[P]</b> settings")
	hintsLabel.Text = table.concat(lines, "\n")
end

-- called every frame with the smoothed noise value (0..100)
function GameHUD.renderNoise(value: number, dt: number)
	if not root.Visible then
		return
	end
	displayedNoise += (value - displayedNoise) * math.clamp(dt * 10, 0, 1)
	local level = NoiseConfig.levelFor(displayedNoise)
	noiseFill.Size = UDim2.fromScale(math.clamp(displayedNoise / 100, 0, 1), 1)
	noiseFill.BackgroundColor3 = noiseFill.BackgroundColor3:Lerp(level.color, math.clamp(dt * 8, 0, 1))
	noiseLevelLabel.Text = level.name
	noiseLevelLabel.TextColor3 = level.color
	local settings = ClientState.get("settings")
	noiseValueLabel.Visible = settings.showNoiseNumbers
	noiseValueLabel.Text = Format.percent(displayedNoise)
	for i, seg in segments do
		local active = displayedNoise > (i - 1) * 20
		seg.BackgroundTransparency = if active then 0.05 else 0.75
	end
	-- critical: pulse + shake
	if displayedNoise > 80 then
		local t = os.clock()
		noiseGlow.Color = C.RedBright
		noiseGlow.Transparency = 0.2 + math.sin(t * 14) * 0.2
		noiseGlow.Thickness = 2
		local shake = (displayedNoise - 80) / 20 * 2.5
		noiseHolder.Position = UDim2.new(0.5, math.sin(t * 60) * shake, 1, -24 + math.cos(t * 47) * shake)
	else
		noiseGlow.Color = if displayedNoise > 60 then level.color else C.Stroke
		noiseGlow.Transparency = 0.5
		noiseGlow.Thickness = 1
		noiseHolder.Position = UDim2.new(0.5, 0, 1, -24)
	end
end

----------------------------------------------------------------------
-- toasts / banner / spectating
----------------------------------------------------------------------

-- every toast goes through the shared notification system (queue,
-- priorities, auto-dismiss, clear on screen changes): UI/Notifications
function GameHUD.toast(text: string, kind: string?, duration: number?)
	Notifications.push(text, kind, duration)
end

function GameHUD.banner(text: string, sub: string?, color: Color3?)
	banner.Text = text
	banner.TextColor3 = color or C.RedBright
	bannerSub.Text = sub or ""
	banner.TextTransparency = 0
	bannerSub.TextTransparency = 0
	local scale = banner:FindFirstChildOfClass("UIScale") or create("UIScale", { Parent = banner })
	;(scale :: UIScale).Scale = 1.25
	Components.tween(scale :: UIScale, UIConfig.Tween.Slow, { Scale = 1 })
	task.delay(3, function()
		if banner.Text == text then
			Components.tween(banner, UIConfig.Tween.Slow, { TextTransparency = 1 })
			Components.tween(bannerSub, UIConfig.Tween.Slow, { TextTransparency = 1 })
		end
	end)
end

function GameHUD.setSpectating(targetName: string?)
	spectateBar.Visible = targetName ~= nil
	if targetName then
		spectateLabel.Text = targetName
	end
end

function GameHUD.setVisible(visible: boolean)
	root.Visible = visible
	if visible then
		GameHUD.updateDay()
		GameHUD.updateTimer()
		GameHUD.updateList()
		GameHUD.updateObjective()
		GameHUD.updateEvacuation()
		GameHUD.updateClass()
		GameHUD.updateBreath()
		GameHUD.updateHands()
		GameHUD.updateLives(false)
		GameHUD.updateStamina()
		GameHUD.updateHints()
	end
end

function GameHUD.isVisible(): boolean
	return root ~= nil and root.Visible
end

function GameHUD.connect()
	ClientState.MatchChanged:Connect(function(attribute, value)
		if not root then
			return
		end
		if attribute == "Day" or attribute == "MaxDays" then
			GameHUD.updateDay()
		elseif attribute == "TimeLeft" or attribute == "Frenzy" or attribute == "PowerOn" or attribute == "Alarm" or attribute == "PowerTask" then
			GameHUD.updateTimer()
			GameHUD.updateObjective()
		elseif attribute == "Required" or attribute == "QuotaComplete" then
			GameHUD.updateList()
		elseif attribute == "Objective" then
			GameHUD.updateObjective()
		elseif attribute == "SideTasks" then
			GameHUD.updateSideTasks()
		elseif attribute == "Phase" and value ~= "Day" then
			if value ~= "Intro" then
				GameHUD.clearMarkers()
			end
			GameHUD.updateItems()
		elseif attribute == "Stage" or attribute == "EvacProgress" or attribute == "EvacOutside" then
			GameHUD.updateEvacuation()
			GameHUD.updateTimer()
		end
	end)
	for _, attribute in { "Lives", "MaxLives" } do
		player:GetAttributeChangedSignal(attribute):Connect(function()
			GameHUD.updateLives(true)
		end)
	end
	for _, attribute in { "Stamina", "Battery", "Flashlight", "MoveMode", "BoostUntil" } do
		player:GetAttributeChangedSignal(attribute):Connect(GameHUD.updateStamina)
	end
	for _, id in require(Shared.Config.ItemConfig).Order do
		player:GetAttributeChangedSignal("ItemUses_" .. id):Connect(GameHUD.updateItems)
	end
	player:GetAttributeChangedSignal("InMatch"):Connect(GameHUD.updateItems)
	ClientState.Changed:Connect(function(key)
		if key == "profile" then
			GameHUD.updateItems()
		end
	end)
	for _, attribute in { "Class", "Intel" } do
		player:GetAttributeChangedSignal(attribute):Connect(GameHUD.updateClass)
	end
	for _, attribute in { "Hidden", "Breath", "HoldingBreath", "MonsterNear" } do
		player:GetAttributeChangedSignal(attribute):Connect(GameHUD.updateBreath)
	end
	for _, attribute in { "Carrying", "CarryCount", "Hidden", "Pushing", "CartCount" } do
		player:GetAttributeChangedSignal(attribute):Connect(function()
			GameHUD.updateHands()
			GameHUD.updateHints()
		end)
	end
	RunService.RenderStepped:Connect(function(dt)
		GameHUD.renderNoise(ClientState.get("noise") or 0, dt)
		statusAcc += dt
		if statusAcc >= 0.25 then
			statusAcc = 0
			GameHUD.updateStatus()
		end
	end)
end

return GameHUD
