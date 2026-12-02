--!strict
-- LobbyUI: room browser + room screen.
--   Browser: Quick Play · Create (public / private) · Join by code · list of public rooms
--   Room:    members with READY state, difficulty (host), START (host), LEAVE, countdown

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local UIConfig = require(Shared.Config.UIConfig)
local GameConfig = require(Shared.Config.GameConfig)
local DifficultyConfig = require(Shared.Config.DifficultyConfig)
local ShiftPrepUI = require(script.Parent.ShiftPrepUI)
local ClassConfig = require(Shared.Config.ClassConfig)
local Net = require(Shared.Util.Net)
local AudioPlayer = require(Shared.Util.AudioPlayer)
local Components = require(script.Parent.Parent.Components)

local C = UIConfig.Colors
local F = UIConfig.Fonts
local create = Components.create

local LobbyUI = {}

local root: Frame
local browser: Frame
local roomView: Frame
local roomList: ScrollingFrame
local emptyLabel: TextLabel
local codeBox: TextBox
local roomTitle: TextLabel
local roomInfo: TextLabel
local codeLabel: TextLabel
local memberSlots: { Frame } = {}
local readyButton: TextButton
local startButton: TextButton
local cancelButton: TextButton
local difficultyHolder: Frame
local difficultyLabel: TextLabel
local modeHolder: Frame
local countdownLabel: TextLabel
local classInfo: TextLabel
local statusLabel: TextLabel
local isReady = false
local lastSnapshot: any = nil
local conditionsLabel: TextLabel
local currentDifficulty = "Normal"
local onCloseCallback: () -> () = function() end

local function send(action: string, payload: any?)
	Net.fire("Lobby", action, payload)
end

local function statusText(status: string): string
	if status == "Open" then
		return "WAITING"
	elseif status == "Countdown" then
		return "STARTING"
	elseif status == "Queued" then
		return "IN QUEUE"
	elseif status == "Launching" then
		return "CLOCKING IN"
	end
	return string.upper(status)
end

----------------------------------------------------------------------
-- build
----------------------------------------------------------------------
local function buildBrowser()
	browser = Components.panel({ Name = "Browser", Size = UDim2.fromOffset(760, 560), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5), Visible = false, Parent = root })
	Components.label({ Text = "FIND A SHIFT", Font = F.Title, TextSize = 38, Size = UDim2.new(1, -40, 0, 50), Position = UDim2.fromOffset(28, 18), Parent = browser })
	Components.label({ Text = "Up to 4 night-crew members per shift.", Font = F.Body, TextSize = 14, TextColor3 = C.TextDim, Size = UDim2.new(1, -40, 0, 20), Position = UDim2.fromOffset(30, 64), Parent = browser })
	Components.button({ text = "✕", size = UDim2.fromOffset(40, 40), position = UDim2.new(1, -18, 0, 18), anchor = Vector2.new(1, 0), style = "ghost", parent = browser, onClick = function()
		onCloseCallback()
	end })

	local actions = create("Frame", { Size = UDim2.new(1, -56, 0, 50), Position = UDim2.fromOffset(28, 100), BackgroundTransparency = 1, Parent = browser })
	Components.list(10, Enum.FillDirection.Horizontal).Parent = actions
	Components.button({ text = "QUICK PLAY", style = "primary", size = UDim2.fromOffset(200, 48), layoutOrder = 1, parent = actions, onClick = function()
		send("QuickPlay")
	end })
	Components.button({ text = "CREATE PUBLIC", size = UDim2.fromOffset(180, 48), layoutOrder = 2, parent = actions, onClick = function()
		send("Create", { private = false, difficulty = currentDifficulty })
	end })
	Components.button({ text = "CREATE PRIVATE", size = UDim2.fromOffset(180, 48), layoutOrder = 3, parent = actions, onClick = function()
		send("Create", { private = true, difficulty = currentDifficulty })
	end })

	-- join by code
	local codeRow = create("Frame", { Size = UDim2.new(1, -56, 0, 44), Position = UDim2.fromOffset(28, 162), BackgroundTransparency = 1, Parent = browser })
	local boxHolder = create("Frame", { Size = UDim2.fromOffset(220, 44), BackgroundColor3 = C.Background, BorderSizePixel = 0, Parent = codeRow })
	Components.corner(6).Parent = boxHolder
	Components.stroke(C.Stroke, 1, 0.2).Parent = boxHolder
	codeBox = create("TextBox", {
		Size = UDim2.new(1, -20, 1, 0),
		Position = UDim2.fromOffset(10, 0),
		BackgroundTransparency = 1,
		PlaceholderText = "ROOM CODE",
		PlaceholderColor3 = C.TextFaint,
		Text = "",
		Font = F.Mono,
		TextSize = 20,
		TextColor3 = C.White,
		ClearTextOnFocus = false,
		Parent = boxHolder,
	})
	codeBox:GetPropertyChangedSignal("Text"):Connect(function()
		local clean = string.upper((string.gsub(codeBox.Text, "[^%w]", "")))
		clean = string.sub(clean, 1, 6)
		if clean ~= codeBox.Text then
			codeBox.Text = clean
		end
	end)
	Components.button({ text = "JOIN BY CODE", size = UDim2.fromOffset(170, 44), position = UDim2.fromOffset(232, 0), parent = codeRow, onClick = function()
		if #codeBox.Text >= 3 then
			send("Join", { code = codeBox.Text })
		end
	end })

	Components.label({ Text = "OPEN SHIFTS", Font = F.Heading, TextSize = 14, TextColor3 = C.TextDim, Size = UDim2.new(1, 0, 0, 18), Position = UDim2.fromOffset(30, 222), Parent = browser })
	roomList = create("ScrollingFrame", {
		Size = UDim2.new(1, -56, 1, -270),
		Position = UDim2.fromOffset(28, 248),
		BackgroundColor3 = C.Background,
		BackgroundTransparency = 0.2,
		BorderSizePixel = 0,
		ScrollBarThickness = 4,
		ScrollBarImageColor3 = C.Red,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		Parent = browser,
	})
	Components.corner(6).Parent = roomList
	Components.list(6).Parent = roomList
	Components.padding(8).Parent = roomList
	emptyLabel = Components.label({ Text = "No open shifts. Create one or press QUICK PLAY.", TextColor3 = C.TextFaint, TextSize = 15, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, 0, 0, 60), Parent = roomList })
end

local function memberSlot(parent: Instance, index: number): Frame
	local slot = create("Frame", { Name = "Slot" .. index, Size = UDim2.new(1, 0, 0, 43), BackgroundColor3 = C.Background, BorderSizePixel = 0, LayoutOrder = index, Parent = parent })
	Components.corner(6).Parent = slot
	Components.stroke(C.Stroke, 1, 0.4).Parent = slot
	create("Frame", { Name = "Bar", Size = UDim2.new(0, 4, 1, -16), Position = UDim2.fromOffset(8, 8), BackgroundColor3 = C.PanelLight, BorderSizePixel = 0, Parent = slot })
	Components.label({ Name = "Name", Text = "Waiting for crew...", Font = F.Bold, TextSize = 16, TextColor3 = C.TextFaint, Size = UDim2.new(0.6, 0, 0, 20), Position = UDim2.fromOffset(24, 3), Parent = slot })
	Components.label({ Name = "Title", Text = "", Font = F.Body, TextSize = 12, TextColor3 = C.TextDim, Size = UDim2.new(0.6, 0, 0, 16), Position = UDim2.fromOffset(24, 23), Parent = slot })
	local badge = create("Frame", { Name = "Badge", Size = UDim2.fromOffset(110, 26), Position = UDim2.new(1, -14, 0.5, 0), AnchorPoint = Vector2.new(1, 0.5), BackgroundColor3 = C.PanelLight, BorderSizePixel = 0, Visible = false, Parent = slot })
	Components.corner(15).Parent = badge
	Components.label({ Name = "Text", Text = "", Font = F.Bold, TextSize = 13, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1), Parent = badge })
	return slot
end

local function buildRoomView()
	roomView = Components.panel({ Name = "Room", Size = UDim2.fromOffset(760, 680), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5), Visible = false, Parent = root })
	roomTitle = Components.label({ Text = "SHIFT", Font = F.Title, TextSize = 34, Size = UDim2.new(1, -260, 0, 44), Position = UDim2.fromOffset(28, 18), TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd, Parent = roomView })
	roomInfo = Components.label({ Text = "", Font = F.Body, TextSize = 14, TextColor3 = C.TextDim, Size = UDim2.new(1, -260, 0, 20), Position = UDim2.fromOffset(30, 62), Parent = roomView })
	local codeHolder = create("Frame", { Size = UDim2.fromOffset(200, 64), Position = UDim2.new(1, -28, 0, 20), AnchorPoint = Vector2.new(1, 0), BackgroundColor3 = C.Background, BorderSizePixel = 0, Parent = roomView })
	Components.corner(6).Parent = codeHolder
	Components.stroke(C.Red, 1, 0.3).Parent = codeHolder
	Components.label({ Text = "ROOM CODE", Font = F.Bold, TextSize = 11, TextColor3 = C.TextDim, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, 0, 0, 18), Position = UDim2.fromOffset(0, 6), Parent = codeHolder })
	codeLabel = Components.label({ Text = "----", Font = F.Mono, TextSize = 30, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, 0, 0, 36), Position = UDim2.fromOffset(0, 24), Parent = codeHolder })

	local members = create("Frame", { Size = UDim2.new(0.6, -28, 0, 290), Position = UDim2.fromOffset(28, 104), BackgroundTransparency = 1, Parent = roomView })
	Components.list(6).Parent = members
	for i = 1, GameConfig.MaxPlayersPerRoom do -- 6 crew members fit (43 px rows)
		memberSlots[i] = memberSlot(members, i)
	end

	-- right column: difficulty + rules
	local side = create("Frame", { Size = UDim2.new(0.4, -36, 0, 290), Position = UDim2.new(0.6, 8, 0, 104), BackgroundColor3 = C.Background, BorderSizePixel = 0, Parent = roomView })
	Components.corner(6).Parent = side
	Components.stroke(C.Stroke, 1, 0.4).Parent = side
	Components.padding(14).Parent = side
	Components.label({ Text = "DIFFICULTY", Font = F.Heading, TextSize = 13, TextColor3 = C.TextDim, Size = UDim2.new(1, 0, 0, 18), Parent = side })
	difficultyHolder = create("Frame", { Size = UDim2.new(1, 0, 0, 44), Position = UDim2.fromOffset(0, 22), BackgroundTransparency = 1, Parent = side })
	local names = {}
	for _, id in DifficultyConfig.Order do
		table.insert(names, DifficultyConfig.Presets[id].displayName)
	end
	local selector = Components.selector(difficultyHolder, "", names, "NORMAL", function(display)
		for _, id in DifficultyConfig.Order do
			if DifficultyConfig.Presets[id].displayName == display then
				send("Difficulty", { difficulty = id })
			end
		end
	end)
	selector.Size = UDim2.fromScale(1, 1)
	-- game mode (host)
	local GameConfig = require(Shared.Config.GameConfig)
	local modeNames = {}
	for _, id in GameConfig.ModeOrder do
		table.insert(modeNames, GameConfig.Modes[id].displayName)
	end
	modeHolder = create("Frame", { Size = UDim2.new(1, 0, 0, 36), Position = UDim2.fromOffset(0, 68), BackgroundTransparency = 1, Parent = side })
	local modeSelector = Components.selector(modeHolder, "", modeNames, modeNames[1], function(display)
		for _, id in GameConfig.ModeOrder do
			if GameConfig.Modes[id].displayName == display then
				send("Mode", { mode = id })
			end
		end
	end)
	modeSelector.Size = UDim2.fromScale(1, 1)
	difficultyLabel = Components.label({ Text = "", Font = F.Body, TextSize = 13, TextColor3 = C.White, Size = UDim2.new(1, 0, 0, 92), Position = UDim2.fromOffset(0, 74), Parent = side })
	statusLabel = Components.label({ Text = "", Font = F.Bold, TextSize = 13, TextColor3 = C.Amber, Size = UDim2.new(1, 0, 0, 60), Position = UDim2.new(0, 0, 1, -60), Parent = side })

	-- your class (bought and equipped in the SHOP, not picked here)
	Components.label({ Text = "YOUR CLASS", Font = F.Heading, TextSize = 13, TextColor3 = C.TextDim, Size = UDim2.new(1, -56, 0, 16), Position = UDim2.fromOffset(28, 404), Parent = roomView })
	classInfo = Components.label({ Text = "", Font = F.Body, TextSize = 15, TextColor3 = C.White, Size = UDim2.new(0.6, -56, 0, 110), Position = UDim2.fromOffset(28, 424), Parent = roomView })
	-- shift conditions (crew vote) - opens the SHIFT CONDITIONS screen
	Components.label({ Text = "SHIFT CONDITIONS", Font = F.Heading, TextSize = 13, TextColor3 = C.TextDim, Size = UDim2.new(0.4, -36, 0, 16), Position = UDim2.new(0.6, 8, 0, 404), Parent = roomView })
	conditionsLabel = Components.label({ Text = "", Font = F.Body, TextSize = 13, TextColor3 = C.Amber, Size = UDim2.new(0.4, -36, 0, 48), Position = UDim2.new(0.6, 8, 0, 424), Parent = roomView })
	Components.button({ text = "CHOOSE CONDITIONS", size = UDim2.new(0.4, -36, 0, 44), position = UDim2.new(0.6, 8, 0, 478), textSize = 14, parent = roomView, onClick = function()
		ShiftPrepUI.show()
	end })

	local buttons = create("Frame", { Size = UDim2.new(1, -56, 0, 54), Position = UDim2.new(0, 28, 1, -80), BackgroundTransparency = 1, Parent = roomView })
	Components.list(10, Enum.FillDirection.Horizontal).Parent = buttons
	readyButton = Components.button({ text = "READY", size = UDim2.fromOffset(200, 54), textSize = 19, layoutOrder = 1, parent = buttons, onClick = function()
		send("Ready", { ready = not isReady })
	end })
	startButton = Components.button({ text = "START SHIFT", style = "primary", size = UDim2.fromOffset(220, 54), textSize = 19, layoutOrder = 2, parent = buttons, onClick = function()
		send("Start")
	end })
	cancelButton = Components.button({ text = "CANCEL", size = UDim2.fromOffset(140, 54), layoutOrder = 3, parent = buttons, onClick = function()
		send("Cancel")
	end })
	Components.button({ text = "LEAVE", style = "danger", size = UDim2.fromOffset(140, 54), layoutOrder = 4, parent = buttons, onClick = function()
		send("Leave")
	end })

	countdownLabel = Components.label({ Text = "", Font = F.Title, TextSize = 140, TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = C.RedBright, Size = UDim2.fromScale(1, 1), Visible = false, ZIndex = 10, Parent = root })
end

function LobbyUI.build(parent: Frame, onClose: () -> ())
	onCloseCallback = onClose
	root = create("Frame", { Name = "LobbyUI", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false, Parent = parent })
	Components.backdrop(root, 0.45)
	buildBrowser()
	buildRoomView()
	ShiftPrepUI.build(root)
end

----------------------------------------------------------------------
-- update
----------------------------------------------------------------------
local function renderRooms(rooms: { any })
	for _, child in roomList:GetChildren() do
		if child:IsA("Frame") and child.Name == "RoomRow" then
			child:Destroy()
		end
	end
	emptyLabel.Visible = #rooms == 0
	for i, room in rooms do
		local rowFrame = create("Frame", { Name = "RoomRow", Size = UDim2.new(1, 0, 0, 56), BackgroundColor3 = C.PanelLight, BorderSizePixel = 0, LayoutOrder = i, Parent = roomList })
		Components.corner(6).Parent = rowFrame
		Components.label({ Text = room.name, Font = F.Bold, TextSize = 16, Size = UDim2.new(0.45, 0, 0, 22), Position = UDim2.fromOffset(14, 8), TextTruncate = Enum.TextTruncate.AtEnd, TextWrapped = false, Parent = rowFrame })
		local diff = DifficultyConfig.get(room.difficulty)
		Components.label({ Text = string.format("%s  ·  %s", diff.displayName, statusText(room.status)), Font = F.Body, TextSize = 13, TextColor3 = C.TextDim, Size = UDim2.new(0.45, 0, 0, 18), Position = UDim2.fromOffset(14, 30), Parent = rowFrame })
		Components.label({ Text = string.format("%d / %d", room.players, room.max), Font = F.Mono, TextSize = 20, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(0.2, 0, 1, 0), Position = UDim2.fromScale(0.52, 0), Parent = rowFrame })
		local joinable = room.status == "Open" and room.players < room.max
		local join = Components.button({ text = if joinable then "JOIN" else "FULL", size = UDim2.fromOffset(110, 38), position = UDim2.new(1, -10, 0.5, 0), anchor = Vector2.new(1, 0.5), style = if joinable then "primary" else "ghost", parent = rowFrame, onClick = function()
			send("Join", { roomId = room.id })
		end })
		Components.setDisabled(join, not joinable)
	end
end

local function renderRoom(room: any)
	roomTitle.Text = string.upper(room.name)
	local diff = DifficultyConfig.get(room.difficulty)
	currentDifficulty = room.difficulty
	roomInfo.Text = string.format("%s room  ·  %d / %d crew", if room.isPrivate then "Private" else "Public", #room.members, room.max)
	codeLabel.Text = room.code
	difficultyHolder.Visible = room.isHost and room.status == "Open"
	modeHolder.Visible = room.isHost and room.status == "Open"
	local GameConfig = require(Shared.Config.GameConfig)
	local modeDef = GameConfig.mode(room.mode)
	difficultyLabel.Text = string.format('<b>%s</b>\n%s\n\n<b>%s</b>\n%s', diff.displayName, diff.description, modeDef.displayName, modeDef.description)
	if not difficultyHolder.Visible then
		difficultyLabel.Position = UDim2.fromOffset(0, 24)
	else
		difficultyLabel.Position = UDim2.fromOffset(0, 110)
	end
	local me = nil
	for i = 1, GameConfig.MaxPlayersPerRoom do
		local slot = memberSlots[i]
		local member = room.members[i]
		local nameLabel = slot:FindFirstChild("Name") :: TextLabel
		local titleLabel = slot:FindFirstChild("Title") :: TextLabel
		local badge = slot:FindFirstChild("Badge") :: Frame
		local badgeText = badge:FindFirstChild("Text") :: TextLabel
		local bar = slot:FindFirstChild("Bar") :: Frame
		if member then
			if member.userId == game:GetService("Players").LocalPlayer.UserId then
				me = member
			end
			nameLabel.Text = member.name
			nameLabel.TextColor3 = C.White
			local classDef = ClassConfig.get(member.class)
			titleLabel.Text = string.format('%s  ·  <font color="#%s">%s</font>', string.upper(member.title or ""), classDef.color:ToHex(), classDef.name)
			badge.Visible = true
			if member.host then
				badgeText.Text = "HOST"
				badge.BackgroundColor3 = C.RedDark
				bar.BackgroundColor3 = C.Red
			elseif member.ready then
				badgeText.Text = "READY"
				badge.BackgroundColor3 = Color3.fromRGB(40, 80, 50)
				bar.BackgroundColor3 = C.Green
			else
				badgeText.Text = "NOT READY"
				badge.BackgroundColor3 = C.PanelLight
				bar.BackgroundColor3 = C.TextFaint
			end
		else
			nameLabel.Text = "Waiting for crew..."
			nameLabel.TextColor3 = C.TextFaint
			titleLabel.Text = ""
			badge.Visible = false
			bar.BackgroundColor3 = C.PanelLight
		end
	end
	conditionsLabel.Text = ShiftPrepUI.summary(room)
	ShiftPrepUI.update(room)
	isReady = me ~= nil and me.ready and not room.isHost
	local myClass = ClassConfig.get(if me then me.class else "Universal")
	classInfo.Text = string.format('<font color="#%s"><b>%s</b></font> - %s\n<font color="#6EAA6E">+ %s</font>\n<font color="#9A9AA0">Buy and equip classes in the SHOP (main menu).</font>', myClass.color:ToHex(), myClass.name, myClass.role, myClass.passive)
	readyButton.Visible = not room.isHost
	Components.setButtonText(readyButton, if isReady then "NOT READY" else "READY")
	startButton.Visible = room.isHost
	Components.setDisabled(startButton, not room.canStart)
	cancelButton.Visible = room.isHost and (room.status == "Countdown" or room.status == "Queued")
	if room.queued or room.status == "Queued" then
		statusLabel.Text = "Another crew is on shift in this server. You will start automatically when the store is free."
	elseif room.status == "Countdown" then
		statusLabel.Text = "Shift starting..."
	elseif room.isHost and not room.canStart then
		statusLabel.Text = "Waiting for everyone to be ready."
	elseif not room.isHost then
		statusLabel.Text = if isReady then "Waiting for the host to start." else "Press READY when you're set."
	else
		statusLabel.Text = "Ready to clock in."
	end
end

function LobbyUI.update(snapshot: any)
	lastSnapshot = snapshot
	if not root then
		return
	end
	-- the big countdown only exists while MY room is counting down
	-- (fixes it staying on screen after creating / leaving a shift)
	if countdownLabel and (not snapshot.myRoom or snapshot.myRoom.status ~= "Countdown") then
		countdownLabel.Visible = false
	end
	renderRooms(snapshot.rooms or {})
	if snapshot.myRoom then
		renderRoom(snapshot.myRoom)
		if root.Visible then
			if browser.Visible then
				Components.hide(browser, true)
			end
			if not roomView.Visible then
				Components.show(roomView)
			end
		end
	else
		ShiftPrepUI.hide()
		if root.Visible then
			if roomView.Visible then
				Components.hide(roomView, true)
			end
			if not browser.Visible then
				Components.show(browser)
			end
		end
	end
end

function LobbyUI.countdown(seconds: number)
	if seconds < 0 then
		countdownLabel.Visible = false
		return
	end
	countdownLabel.Visible = true
	countdownLabel.Text = if seconds == 0 then "" else tostring(seconds)
	countdownLabel.TextTransparency = 0
	local scale = countdownLabel:FindFirstChild("Pop") :: UIScale? or create("UIScale", { Name = "Pop", Parent = countdownLabel })
	;(scale :: UIScale).Scale = 1.4
	Components.tween(scale :: UIScale, UIConfig.Tween.Slow, { Scale = 1 })
	Components.tween(countdownLabel, TweenInfo.new(0.95), { TextTransparency = 0.6 })
	AudioPlayer.play(if seconds == 0 then "CountdownGo" else "Countdown", nil, nil, AudioPlayer.Groups.UI)
	if seconds == 0 then
		countdownLabel.Visible = false
	end
end

function LobbyUI.show()
	root.Visible = true
	if lastSnapshot then
		LobbyUI.update(lastSnapshot)
	else
		Components.show(browser)
	end
	send("Refresh")
end

function LobbyUI.hide()
	ShiftPrepUI.hide()
	root.Visible = false
	browser.Visible = false
	roomView.Visible = false
	countdownLabel.Visible = false
end

function LobbyUI.isVisible(): boolean
	return root ~= nil and root.Visible
end

function LobbyUI.inRoom(): boolean
	return lastSnapshot ~= nil and lastSnapshot.myRoom ~= nil
end

return LobbyUI
