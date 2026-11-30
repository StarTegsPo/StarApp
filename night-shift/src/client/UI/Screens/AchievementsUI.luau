--!strict
-- AchievementsUI: statistics, today's 3 daily tasks (with progress) and the
-- achievements list. Everything shown comes from the server profile.

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local UIConfig = require(Shared.Config.UIConfig)
local AchievementConfig = require(Shared.Config.AchievementConfig)
local Components = require(script.Parent.Parent.Components)

local C = UIConfig.Colors
local F = UIConfig.Fonts
local create = Components.create

local AchievementsUI = {}

local panel: Frame
local list: ScrollingFrame
local profile: any = nil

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

local function render()
	for _, child in list:GetChildren() do
		if not child:IsA("UIListLayout") then
			child:Destroy()
		end
	end
	local stats = profile and profile.stats or {}
	local done = profile and profile.achievements or {}
	heading("STATISTICS", 1)
	local statText = string.format("Shifts played %d  ·  survived %d  ·  wins %d\nProducts %d  ·  times caught %d  ·  power restored %d\nHidden %d times  ·  notes %d / 12  ·  best day %d",
		stats.gamesPlayed or 0, stats.daysSurvived or 0, stats.wins or 0, stats.productsCollected or 0, stats.livesLost or 0, stats.powerRestored or 0, stats.hides or 0, stats.notesFound or 0, stats.bestDay or 0)
	Components.label({ Text = statText, Font = F.Body, TextSize = 14, Size = UDim2.new(1, 0, 0, 58), LayoutOrder = 2, Parent = list })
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
	Components.label({ Text = "ACHIEVEMENTS", Font = F.Title, TextSize = 30, Size = UDim2.new(1, -40, 0, 40), Position = UDim2.fromOffset(24, 14), Parent = panel })
	list = create("ScrollingFrame", { Size = UDim2.new(1, -48, 1, -120), Position = UDim2.fromOffset(24, 62), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 4, ScrollBarImageColor3 = C.Red, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, Parent = panel })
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
