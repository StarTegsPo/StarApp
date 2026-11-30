--!strict
-- AchievementsUI: PROGRESS - three tabs, all from the server profile:
--   ACHIEVEMENTS  statistics, today's 3 daily tasks, achievements
--   COLLECTIONS   notes / stock catalogue / survived conditions (CollectionConfig)
--   HISTORY       the last 10 runs (result, mode, shapliki, conditions)

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local UIConfig = require(Shared.Config.UIConfig)
local AchievementConfig = require(Shared.Config.AchievementConfig)
local CollectionConfig = require(Shared.Config.CollectionConfig)
local ShiftConditions = require(Shared.Config.ShiftConditions)
local Components = require(script.Parent.Parent.Components)
local Locale = require(Shared.Util.Locale)
local ClientState = require(script.Parent.Parent.Parent.ClientState)

local C = UIConfig.Colors
local F = UIConfig.Fonts
local create = Components.create

local AchievementsUI = {}

local panel: Frame
local list: ScrollingFrame
local profile: any = nil
local tab = "Achievements"
local tabButtons: { [string]: TextButton } = {}

local function heading(text: string, order: number)
	Components.label({ Text = text, Font = F.Heading, TextSize = 14, TextColor3 = C.RedBright, Size = UDim2.new(1, 0, 0, 26), LayoutOrder = order, Parent = list })
end

local function progressRow(title: string, detail: string, value: number, goal: number, done: boolean, order: number)
	local row = create("Frame", { Size = UDim2.new(1, -8, 0, 54), BackgroundColor3 = C.Background, BorderSizePixel = 0, LayoutOrder = order, Parent = list })
	Components.corner(6).Parent = row
	Components.stroke(if done then C.Green else C.Stroke, 1, if done then 0.1 else 0.4).Parent = row
	Components.label({ Text = title, Font = F.Bold, TextSize = 15, TextColor3 = if done then C.Green else C.White, Size = UDim2.new(1, -120, 0, 20), Position = UDim2.fromOffset(12, 6), Parent = row })
	Components.label({ Text = detail, Font = F.Body, TextSize = 12, TextColor3 = C.TextDim, Size = UDim2.new(1, -120, 0, 16), Position = UDim2.fromOffset(12, 28), Parent = row })
	Components.label({ Text = if done then "DONE" else string.format("%d / %d", math.min(value, goal), goal), Font = F.Mono, TextSize = 14, TextColor3 = if done then C.Green else C.Amber, TextXAlignment = Enum.TextXAlignment.Right, Size = UDim2.fromOffset(100, 20), Position = UDim2.new(1, -112, 0, 8), Parent = row })
	local track = create("Frame", { Size = UDim2.new(0, 100, 0, 4), Position = UDim2.new(1, -112, 0, 34), BackgroundColor3 = C.PanelLight, BorderSizePixel = 0, Parent = row })
	create("Frame", { Size = UDim2.fromScale(math.clamp(value / math.max(goal, 1), 0, 1), 1), BackgroundColor3 = if done then C.Green else C.RedBright, BorderSizePixel = 0, Parent = track })
end

local function renderCollections()
	local owned = profile and profile.collections or {}
	for ci, category in CollectionConfig.Categories do
		local have, total = CollectionConfig.progress(owned, category)
		heading(string.format("%s  ·  %d / %d", CollectionConfig.CategoryNames[category] or category, have, total), ci * 100)
		local grid = create("Frame", { Size = UDim2.new(1, -8, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = ci * 100 + 1, Parent = list })
		create("UIGridLayout", { CellSize = UDim2.fromOffset(130, 92), CellPadding = UDim2.fromOffset(8, 8), SortOrder = Enum.SortOrder.LayoutOrder, Parent = grid })
		for i, entry in CollectionConfig.byCategory(category) do
			local unlocked = owned[entry.id] == true
			local cell = create("Frame", { BackgroundColor3 = C.Background, BorderSizePixel = 0, LayoutOrder = i, Parent = grid })
			Components.corner(6).Parent = cell
			Components.stroke(if unlocked then entry.color else C.Stroke, 1, if unlocked then 0.2 else 0.6).Parent = cell
			-- the "picture": a drawn tile with the entry's code, no image asset
			local pic = create("Frame", { Size = UDim2.fromOffset(40, 40), Position = UDim2.new(0.5, 0, 0, 8), AnchorPoint = Vector2.new(0.5, 0), BackgroundColor3 = if unlocked then entry.color else C.PanelLight, BackgroundTransparency = if unlocked then 0.15 else 0.4, BorderSizePixel = 0, Parent = cell })
			Components.corner(8).Parent = pic
			Components.label({ Text = if unlocked then entry.glyph else "?", Font = F.Heading, TextSize = 12, TextColor3 = if unlocked then C.Black else C.TextFaint, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1), Parent = pic })
			Components.label({ Text = if unlocked then entry.name else entry.how, Font = if unlocked then F.Bold else F.Body, TextSize = 11, TextColor3 = if unlocked then C.White else C.TextFaint, TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = true, Size = UDim2.new(1, -8, 0, 34), Position = UDim2.new(0, 4, 0, 52), Parent = cell })
		end
	end
end

local function renderHistory()
	local history = profile and profile.history or {}
	heading(string.format("LAST SHIFTS  ·  %d SHAPLIKI EARNED IN TOTAL", profile and profile.totalShapliki or 0), 1)
	if #history == 0 then
		Components.label({ Text = "No finished runs yet. Your last 10 runs appear here.", Font = F.Body, TextSize = 14, TextColor3 = C.TextDim, Size = UDim2.new(1, 0, 0, 30), LayoutOrder = 2, Parent = list })
		return
	end
	for i, h in history do
		local names = {}
		for _, id in h.conditions or {} do
			local c = ShiftConditions.get(id)
			if c then
				table.insert(names, Locale.translate(c.name, ClientState.get("language")))
			end
		end
		local when = if type(h.t) == "number" then os.date("!%Y-%m-%d %H:%M", h.t) else ""
		local win = h.result == "Victory"
		local row = create("Frame", { Size = UDim2.new(1, -8, 0, 54), BackgroundColor3 = C.Background, BorderSizePixel = 0, LayoutOrder = 1 + i, Parent = list })
		Components.corner(6).Parent = row
		Components.stroke(if win then C.Green else C.Stroke, 1, 0.4).Parent = row
		Components.label({ Text = string.format("%s  ·  day %s  ·  %s", if win then "SURVIVED" else "FELL", tostring(h.day or "?"), tostring(h.difficulty or "")), Font = F.Bold, TextSize = 15, TextColor3 = if win then C.Green else C.White, Size = UDim2.new(1, -140, 0, 20), Position = UDim2.fromOffset(12, 6), Parent = row })
		Components.label({ Text = string.format("%s UTC  ·  %s", when, if #names > 0 then table.concat(names, " + ") else "no conditions"), Font = F.Body, TextSize = 12, TextColor3 = C.TextDim, Size = UDim2.new(1, -140, 0, 16), Position = UDim2.fromOffset(12, 30), Parent = row })
		Components.label({ Text = string.format("+%d SHAPLIKI", h.shapliki or 0), Font = F.Mono, TextSize = 14, TextColor3 = C.Amber, TextXAlignment = Enum.TextXAlignment.Right, Size = UDim2.fromOffset(120, 20), Position = UDim2.new(1, -132, 0, 16), Parent = row })
	end
end

local function render()
	for _, child in list:GetChildren() do
		if not child:IsA("UIListLayout") then
			child:Destroy()
		end
	end
	for id, b in tabButtons do
		local stroke = b:FindFirstChildOfClass("UIStroke")
		if stroke then
			stroke.Color = if id == tab then C.RedBright else C.Stroke
		end
	end
	if tab == "Collections" then
		renderCollections()
		return
	elseif tab == "History" then
		renderHistory()
		return
	end
	local stats = profile and profile.stats or {}
	local done = profile and profile.achievements or {}
	heading("STATISTICS", 1)
	local statText = string.format("Shifts played %d  ·  survived %d  ·  wins %d\nProducts %d  ·  times caught %d  ·  power restored %d\nHidden %d times  ·  notes %d / 12  ·  best day %d\nOptional tasks %d  ·  shifts with conditions %d  ·  team signals %d",
		stats.gamesPlayed or 0, stats.daysSurvived or 0, stats.wins or 0, stats.productsCollected or 0, stats.livesLost or 0, stats.powerRestored or 0, stats.hides or 0, stats.notesFound or 0, stats.bestDay or 0, stats.sideTasks or 0, stats.conditionShifts or 0, stats.signalsSent or 0)
	Components.label({ Text = statText, Font = F.Body, TextSize = 14, Size = UDim2.new(1, 0, 0, 76), LayoutOrder = 2, Parent = list })
	heading("TODAY'S TASKS", 10)
	local daily = profile and profile.daily
	local today = AchievementConfig.dayKey(os.time())
	local progress = if daily and daily.day == today then daily.progress or {} else {}
	local claimed = if daily and daily.day == today then daily.claimed or {} else {}
	for i, task in AchievementConfig.tasksFor(today) do
		progressRow(task.name, string.format("+%d tokens · resets at 00:00 UTC", task.reward), progress[task.stat] or 0, task.goal, claimed[task.id] == true, 10 + i)
	end
	heading("ACHIEVEMENTS", 20)
	for i, a in AchievementConfig.Achievements do
		local isDone = done[a.id] ~= nil
		if a.secret and not isDone then
			progressRow("???", "A secret achievement.", 0, 1, false, 20 + i)
		else
			progressRow(a.name, string.format("%s  +%d tokens", a.description, a.reward), stats[a.stat] or 0, a.goal, isDone, 20 + i)
		end
	end
end

function AchievementsUI.build(parent: Frame)
	panel = Components.panel({ Name = "Achievements", Size = UDim2.fromOffset(620, 600), Position = UDim2.new(0.5, 80, 0.5, 0), AnchorPoint = Vector2.new(0, 0.5), Visible = false, Parent = parent })
	Components.label({ Text = "PROGRESS", Font = F.Title, TextSize = 30, Size = UDim2.new(1, -40, 0, 40), Position = UDim2.fromOffset(24, 14), Parent = panel })
	local tabs = create("Frame", { Size = UDim2.new(1, -48, 0, 34), Position = UDim2.fromOffset(24, 58), BackgroundTransparency = 1, Parent = panel })
	Components.list(8, Enum.FillDirection.Horizontal).Parent = tabs
	for i, entry in { { "Achievements", "ACHIEVEMENTS" }, { "Collections", "COLLECTIONS" }, { "History", "HISTORY" } } do
		tabButtons[entry[1]] = Components.button({ text = entry[2], size = UDim2.fromOffset(170, 32), textSize = 13, layoutOrder = i, parent = tabs, onClick = function()
			tab = entry[1]
			render()
		end })
	end
	list = create("ScrollingFrame", { Size = UDim2.new(1, -48, 1, -158), Position = UDim2.fromOffset(24, 100), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 4, ScrollBarImageColor3 = C.Red, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, Parent = panel })
	Components.list(6).Parent = list
	Components.button({ text = "BACK", size = UDim2.fromOffset(160, 42), position = UDim2.new(1, -24, 1, -14), anchor = Vector2.new(1, 1), style = "ghost", parent = panel, onClick = function()
		Components.hide(panel)
	end })
end

function AchievementsUI.setProfile(newProfile: any)
	profile = newProfile
	if panel and panel.Visible then
		render()
	end
end

function AchievementsUI.show(currentProfile: any)
	profile = currentProfile
	render()
	Components.show(panel)
end

function AchievementsUI.hide()
	if panel then
		Components.hide(panel, true)
	end
end

function AchievementsUI.isVisible(): boolean
	return panel ~= nil and panel.Visible
end

return AchievementsUI
