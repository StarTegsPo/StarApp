--!strict
-- ResultsUI: end-of-day report, VICTORY and DEFEAT screens.
-- Shows day, products found, lives lost, time, per-player stats and rewards.

local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local UIConfig = require(Shared.Config.UIConfig)
local Format = require(Shared.Util.Format)
local AudioPlayer = require(Shared.Util.AudioPlayer)
local Components = require(script.Parent.Parent.Components)
local Net = require(Shared.Util.Net)
local Locale = require(Shared.Util.Locale)
local ClientState = require(script.Parent.Parent.Parent.ClientState)

local C = UIConfig.Colors
local F = UIConfig.Fonts
local create = Components.create

local ResultsUI = {}

local root: Frame
local panel: Frame
local titleLabel: TextLabel
local subtitleLabel: TextLabel
local statsRow: Frame
local playersFrame: Frame
local rewardLabel: TextLabel
local footerLabel: TextLabel
local countdownToken = 0
local upgradeRow: Frame
local infoLabel: TextLabel
local breakdownLabel: TextLabel

local function statCard(parent: Instance, label: string, value: string, order: number)
	local cardFrame = create("Frame", { Size = UDim2.fromOffset(160, 80), BackgroundColor3 = C.Background, BorderSizePixel = 0, LayoutOrder = order, Parent = parent })
	Components.corner(6).Parent = cardFrame
	Components.stroke(C.Stroke, 1, 0.4).Parent = cardFrame
	Components.label({ Text = label, Font = F.Bold, TextSize = 11, TextColor3 = C.TextDim, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, 0, 0, 16), Position = UDim2.fromOffset(0, 12), Parent = cardFrame })
	local valueLabel = Components.label({ Text = value, Font = F.Title, TextSize = 30, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, 0, 0, 40), Position = UDim2.fromOffset(0, 30), Parent = cardFrame })
	-- count-up feel
	valueLabel.TextTransparency = 1
	task.delay(0.15 * order, function()
		Components.tween(valueLabel, UIConfig.Tween.Slow, { TextTransparency = 0 })
	end)
end

function ResultsUI.build(parent: Frame)
	root = create("Frame", { Name = "ResultsUI", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false, ZIndex = 8, Parent = parent })
	Components.backdrop(root, 0.15)
	panel = Components.panel({ Size = UDim2.fromOffset(780, 730), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5), Parent = root })
	titleLabel = Components.label({ Text = "", Font = F.Title, TextSize = 58, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, 0, 0, 70), Position = UDim2.fromOffset(0, 26), Parent = panel })
	subtitleLabel = Components.label({ Text = "", Font = F.Body, TextSize = 16, TextColor3 = C.TextDim, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, -60, 0, 24), Position = UDim2.fromOffset(30, 96), Parent = panel })
	infoLabel = Components.label({ Text = "", Font = F.Bold, TextSize = 12, TextColor3 = C.Amber, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, -60, 0, 16), Position = UDim2.fromOffset(30, 120), Parent = panel })
	statsRow = create("Frame", { Size = UDim2.new(1, -60, 0, 80), Position = UDim2.fromOffset(30, 140), BackgroundTransparency = 1, Parent = panel })
	Components.list(14, Enum.FillDirection.Horizontal, Enum.HorizontalAlignment.Center).Parent = statsRow
	Components.label({ Text = "CREW", Font = F.Heading, TextSize = 13, TextColor3 = C.TextDim, Size = UDim2.new(1, -60, 0, 18), Position = UDim2.fromOffset(30, 240), Parent = panel })
	playersFrame = create("Frame", { Size = UDim2.new(1, -60, 0, 220), Position = UDim2.fromOffset(30, 262), BackgroundTransparency = 1, Parent = panel })
	Components.list(3).Parent = playersFrame
	-- team upgrade vote (between shifts)
	upgradeRow = create("Frame", { Size = UDim2.new(1, -60, 0, 90), Position = UDim2.new(0, 30, 1, -214), BackgroundTransparency = 1, Parent = panel })
	Components.list(10, Enum.FillDirection.Horizontal, Enum.HorizontalAlignment.Center).Parent = upgradeRow
	breakdownLabel = Components.label({ Text = "", Font = F.Body, TextSize = 12, TextColor3 = C.TextDim, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, -40, 0, 18), Position = UDim2.new(0, 20, 1, -110), Parent = panel })
	rewardLabel = Components.label({ Text = "", Font = F.Bold, TextSize = 18, TextColor3 = C.Amber, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, 0, 0, 26), Position = UDim2.new(0, 0, 1, -82), Parent = panel })
	footerLabel = Components.label({ Text = "", Font = F.Body, TextSize = 14, TextColor3 = C.TextDim, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, 0, 0, 22), Position = UDim2.new(0, 0, 1, -48), Parent = panel })
end

local function playerRow(entry: any, order: number, tokens: any)
	local row = create("Frame", { Size = UDim2.new(1, 0, 0, 33), BackgroundColor3 = C.Background, BorderSizePixel = 0, LayoutOrder = order, Parent = playersFrame })
	Components.corner(6).Parent = row
	local isMe = entry.userId == Players.LocalPlayer.UserId
	if isMe then
		Components.stroke(C.Red, 1, 0.2).Parent = row
	end
	Components.label({ Text = entry.name .. (if entry.clockedOut then "  ·  clocked out" else ""), Font = F.Bold, TextSize = 16, Size = UDim2.new(0.38, 0, 1, 0), Position = UDim2.fromOffset(14, 0), TextColor3 = if entry.alive then C.White else C.TextFaint, Parent = row })
	local status = if entry.alive then string.format("%d lives", entry.lives) else '<font color="#CD2D30">DEAD</font>'
	Components.label({ Text = string.format("%d products  ·  %d hits  ·  peak noise %d%%  ·  %s", entry.products, entry.livesLost, entry.noisePeak, status), Font = F.Body, TextSize = 14, TextColor3 = C.TextDim, Size = UDim2.new(0.62, -90, 1, 0), Position = UDim2.new(0.38, 0, 0, 0), Parent = row })
	local reward = tokens and tokens[tostring(entry.userId)]
	if reward and reward > 0 then
		Components.label({ Text = "+" .. reward, Font = F.Mono, TextSize = 16, TextColor3 = C.Amber, TextXAlignment = Enum.TextXAlignment.Right, Size = UDim2.new(0, 70, 1, 0), Position = UDim2.new(1, -84, 0, 0), Parent = row })
	end
end

function ResultsUI.show(payload: any)
	for _, child in statsRow:GetChildren() do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
	for _, child in playersFrame:GetChildren() do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
	local kind = payload.kind
	if kind == "Day" then
		titleLabel.Text = string.format("DAY %d SURVIVED", payload.day)
		titleLabel.TextColor3 = C.White
		subtitleLabel.Text = if payload.frenzy then "You made it... barely. It was enraged." else "The crew clocked out. For now."
		statCard(statsRow, "PRODUCTS", string.format("%d/%d", payload.collected, payload.quota), 1)
		statCard(statsRow, "SURVIVORS", string.format("%d/%d", payload.survivors or 0, payload.crew or 0), 2)
		statCard(statsRow, "LIVES LOST", tostring(payload.livesLost), 3)
		statCard(statsRow, "TIME", Format.time(payload.time), 4)
		AudioPlayer.play("DayComplete", nil, nil, AudioPlayer.Groups.UI)
	elseif kind == "Victory" then
		titleLabel.Text = "YOU SURVIVED THE NIGHT SHIFT"
		titleLabel.TextColor3 = C.Green
		subtitleLabel.Text = string.format("All %d days cleared on %s. The store will open... eventually.", payload.maxDays, payload.difficulty)
		statCard(statsRow, "DAYS", string.format("%d/%d", payload.daysCleared, payload.maxDays), 1)
		statCard(statsRow, "PRODUCTS", tostring(payload.totalProducts), 2)
		statCard(statsRow, "LIVES LOST", tostring(payload.livesLost), 3)
		statCard(statsRow, "TOTAL TIME", Format.time(payload.time), 4)
		AudioPlayer.play("Victory", nil, nil, AudioPlayer.Groups.UI)
	else
		titleLabel.Text = "YOUR SHIFT IS OVER"
		titleLabel.TextColor3 = C.RedBright
		subtitleLabel.Text = string.format("The crew fell on day %d (%s). It's still hungry.", payload.day, payload.difficulty or "")
		statCard(statsRow, "DAYS CLEARED", string.format("%d/%d", payload.daysCleared or 0, payload.maxDays), 1)
		statCard(statsRow, "PRODUCTS", tostring(payload.totalProducts or 0), 2)
		statCard(statsRow, "LIVES LOST", tostring(payload.livesLost or 0), 3)
		statCard(statsRow, "TOTAL TIME", Format.time(payload.time or 0), 4)
		AudioPlayer.play("Defeat", nil, nil, AudioPlayer.Groups.UI)
	end
	for i, entry in payload.players or {} do
		playerRow(entry, i, payload.tokens)
	end
	for _, child in upgradeRow:GetChildren() do
		if child:IsA("TextButton") or child:IsA("Frame") then
			child:Destroy()
		end
	end
	local voted: TextButton? = nil
	for i, upgrade in payload.upgrades or {} do
		local b
		b = Components.button({ text = upgrade.name, size = UDim2.fromOffset(220, 40), textSize = 13, layoutOrder = i, parent = upgradeRow, onClick = function()
			Net.fire("VoteUpgrade", upgrade.id)
			if voted then
				Components.setButtonText(voted, (voted:GetAttribute("UpgradeName") :: string))
			end
			voted = b
			Components.setButtonText(b, "✓ " .. upgrade.name)
		end })
		b:SetAttribute("UpgradeName", upgrade.name)
		local desc = Components.label({ Text = upgrade.description, Font = F.Body, TextSize = 11, TextColor3 = C.TextDim, TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, 0, 0, 40), Position = UDim2.new(0, 0, 1, 4), Parent = b })
		local _ = desc
	end
	upgradeRow.Visible = payload.upgrades ~= nil and #payload.upgrades > 0
	-- optional tasks + conditions of the shift
	local info = {}
	if (payload.sideTasks or 0) > 0 then
		table.insert(info, string.format("Optional tasks done: %d", payload.sideTasks))
	end
	if payload.conditions and #payload.conditions > 0 then
		local ShiftConditions = require(Shared.Config.ShiftConditions)
		local names = {}
		for _, id in payload.conditions do
			local c = ShiftConditions.get(id)
			if c then
				table.insert(names, Locale.translate(c.name, ClientState.get("language")))
			end
		end
		table.insert(info, "Conditions: " .. table.concat(names, " + "))
	end
	infoLabel.Text = table.concat(info, "   ·   ")
	-- rewards: tokens + SHAPLIKI (counted up), breakdown, new balance
	local me = tostring(Players.LocalPlayer.UserId)
	local myReward = payload.tokens and payload.tokens[me]
	local shap = payload.shapliki and payload.shapliki[me]
	local earned = if shap then shap.total or 0 else 0
	if kind ~= "Day" and payload.runShapliki then
		earned = payload.runShapliki[me] or earned
	end
	local balance = payload.balances and payload.balances[me]
	local lines = {}
	for _, line in (shap and shap.lines) or {} do
		local label = Locale.translate(tostring(line[1]), ClientState.get("language"))
		table.insert(lines, string.format("%s %s%d", label, if line[2] >= 0 then "+" else "", line[2]))
	end
	breakdownLabel.Text = table.concat(lines, "  ·  ")
	local tokensText = if myReward and myReward > 0 then string.format("+%d NIGHT TOKENS", myReward) else ""
	local function rewardText(n: number): string
		local parts = {}
		if tokensText ~= "" then
			table.insert(parts, tokensText)
		end
		if earned > 0 then
			table.insert(parts, string.format("+%d SHAPLIKI%s", n, if balance then string.format("  (balance %d)", balance) else ""))
		end
		return table.concat(parts, "   ·   ")
	end
	rewardLabel.Text = rewardText(0)
	if earned > 0 then
		task.spawn(function()
			task.wait(0.6)
			local steps = 20
			for i = 1, steps do
				if not root.Visible then
					return
				end
				rewardLabel.Text = rewardText(math.floor(earned * i / steps + 0.5))
				if i % 4 == 0 then
					AudioPlayer.play("UIClick", nil, 0.4, AudioPlayer.Groups.UI)
				end
				task.wait(0.035)
			end
			rewardLabel.Text = rewardText(earned)
		end)
	end
	root.Visible = true
	Components.show(panel, 40)
	countdownToken += 1
	local token = countdownToken
	local duration = payload.duration or 10
	task.spawn(function()
		for remaining = math.floor(duration), 1, -1 do
			if token ~= countdownToken then
				return
			end
			footerLabel.Text = if kind == "Day" then string.format("Vote for a crew upgrade · shift %d (%d products) begins in %d...", payload.nextDay, payload.nextQuota or 0, remaining) else string.format("Returning to the parking lot in %d...", remaining)
			task.wait(1)
		end
		if token == countdownToken then
			ResultsUI.hide()
		end
	end)
end

function ResultsUI.hide()
	countdownToken += 1
	if root.Visible then
		Components.hide(panel)
		task.delay(0.15, function()
			root.Visible = false
		end)
	end
end

function ResultsUI.isVisible(): boolean
	return root ~= nil and root.Visible
end

return ResultsUI
