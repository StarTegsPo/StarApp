--!strict
-- ShiftPrepUI: "SHIFT CONDITIONS" - the crew votes for the conditions of the
-- next run before it starts. Every condition shows what EXACTLY changes, how
-- hard it is, the shapliki bonus, its restrictions and what it can't be
-- combined with. The server resolves the votes (ShiftConditions.resolve):
-- a condition needs at least half of the crew, at most 2 run at once, and
-- incompatible ones never run together - everyone sees the same result.

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local UIConfig = require(Shared.Config.UIConfig)
local ShiftConditions = require(Shared.Config.ShiftConditions)
local Net = require(Shared.Util.Net)
local Components = require(script.Parent.Parent.Components)
local Locale = require(Shared.Util.Locale)
local ClientState = require(script.Parent.Parent.Parent.ClientState)

local C = UIConfig.Colors
local F = UIConfig.Fonts
local create = Components.create

local ShiftPrepUI = {}

local panel: Frame
local listFrame: ScrollingFrame
local detailTitle: TextLabel
local detailBody: TextLabel
local summaryLabel: TextLabel
local selected = "LightsOut"
local room: any = nil
local rows: { [string]: Frame } = {}

-- the detail text is assembled from pieces: translate each piece first
local function tr(text: string): string
	return Locale.translate(text, ClientState.get("language"))
end

local function stars(n: number): string
	return string.rep("●", n) .. string.rep("○", 3 - n)
end

local function isActive(id: string): boolean
	return room ~= nil and table.find(room.conditions or {}, id) ~= nil
end

local function renderDetail()
	local c = ShiftConditions.get(selected)
	if not c then
		return
	end
	detailTitle.Text = c.name
	local incompatible = {}
	for _, other in c.incompatible do
		local oc = ShiftConditions.get(other)
		if oc then
			table.insert(incompatible, tr(oc.name))
		end
	end
	detailBody.Text = table.concat({
		tr(c.short),
		"",
		"<b>" .. tr("WHAT CHANGES") .. "</b>",
		tr(c.details),
		"",
		"<b>" .. tr("DIFFICULTY") .. "</b>  " .. stars(c.difficulty),
		"<b>" .. tr("BONUS") .. "</b>  " .. tr(string.format("+%d%% shapliki for every shift", c.reward)),
		if c.restrictions then "\n<b>" .. tr("RESTRICTIONS") .. "</b>\n" .. tr(c.restrictions) else "",
		if #incompatible > 0 then "<b>" .. tr("NOT TOGETHER WITH") .. "</b>  " .. table.concat(incompatible, ", ") else tr("Combines with every other condition."),
	}, "\n")
end

local function renderList()
	local counts = (room and room.conditionVotes) or {}
	local mine = (room and room.myVotes) or {}
	local crew = if room and room.members then #room.members else 1
	local needed = math.max(1, math.ceil(crew / 2))
	for id, row in rows do
		local c = ShiftConditions.get(id) :: any
		local votes = counts[id] or 0
		local active = isActive(id)
		local status = row:FindFirstChild("Status") :: TextLabel
		status.Text = if active then "ACTIVE" else string.format("%d / %d votes", votes, needed)
		status.TextColor3 = if active then C.Green else C.TextDim
		local vote = row:FindFirstChild("Vote") :: TextButton
		Components.setButtonText(vote, if mine[id] then "VOTED" else "VOTE")
		vote.BackgroundColor3 = if mine[id] then C.Red else C.PanelLight
		local stroke = row:FindFirstChildOfClass("UIStroke")
		if stroke then
			stroke.Color = if id == selected then C.RedBright elseif active then C.Green else C.Stroke
		end
		local _ = c
	end
	local active = (room and room.conditions) or {}
	if #active == 0 then
		summaryLabel.Text = "No conditions: a regular night. Vote to make it harder - and better paid."
	else
		local names = {}
		for _, id in active do
			local c = ShiftConditions.get(id)
			if c then
				table.insert(names, tr(c.name))
			end
		end
		summaryLabel.Text = string.format("ACTIVE: %s  ·  +%d%% shapliki", table.concat(names, " + "), ShiftConditions.rewardBonus(active))
	end
end

function ShiftPrepUI.build(parent: Frame)
	panel = Components.panel({ Name = "ShiftConditions", Size = UDim2.fromOffset(760, 600), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5), Visible = false, ZIndex = 5, Parent = parent })
	Components.label({ Text = "SHIFT CONDITIONS", Font = F.Title, TextSize = 32, Size = UDim2.new(1, -120, 0, 40), Position = UDim2.fromOffset(28, 18), Parent = panel })
	Components.label({ Text = "The crew votes. Half of the crew makes a condition active (max " .. ShiftConditions.MaxVoted .. "). It lasts the whole run.", Font = F.Body, TextSize = 13, TextColor3 = C.TextDim, Size = UDim2.new(1, -120, 0, 18), Position = UDim2.fromOffset(30, 58), Parent = panel })
	Components.button({ text = "✕", size = UDim2.fromOffset(40, 40), position = UDim2.new(1, -18, 0, 18), anchor = Vector2.new(1, 0), style = "ghost", parent = panel, onClick = function()
		ShiftPrepUI.hide()
	end })
	listFrame = create("ScrollingFrame", { Size = UDim2.new(0.5, -34, 1, -170), Position = UDim2.fromOffset(28, 92), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 4, AutomaticCanvasSize = Enum.AutomaticSize.Y, CanvasSize = UDim2.new(), Parent = panel })
	local layout = Components.list(6)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = listFrame
	for i, c in ShiftConditions.List do
		if c.kind ~= "voted" then
			continue
		end
		local row = create("TextButton", { Name = c.id, Size = UDim2.new(1, -8, 0, 54), BackgroundColor3 = C.Background, AutoButtonColor = false, Text = "", LayoutOrder = i, Parent = listFrame })
		Components.corner(6).Parent = row
		Components.stroke(C.Stroke, 1, 0.2).Parent = row
		Components.label({ Text = c.name, Font = F.Heading, TextSize = 14, Size = UDim2.new(1, -110, 0, 20), Position = UDim2.fromOffset(12, 7), Parent = row })
		Components.label({ Name = "Status", Text = "", Font = F.Body, TextSize = 12, TextColor3 = C.TextDim, Size = UDim2.new(1, -110, 0, 16), Position = UDim2.fromOffset(12, 30), Parent = row })
		local vote = Components.button({ text = "VOTE", size = UDim2.fromOffset(86, 36), position = UDim2.new(1, -9, 0.5, 0), anchor = Vector2.new(1, 0.5), textSize = 13, parent = row, onClick = function()
			local mine = (room and room.myVotes) or {}
			Net.fire("Lobby", "Vote", { condition = c.id, on = not mine[c.id] })
		end })
		vote.Name = "Vote"
		row.Activated:Connect(function()
			selected = c.id
			renderDetail()
			renderList()
		end)
		rows[c.id] = row
	end
	local detail = create("Frame", { Size = UDim2.new(0.5, -22, 1, -170), Position = UDim2.new(0.5, 6, 0, 92), BackgroundColor3 = C.Background, BorderSizePixel = 0, Parent = panel })
	Components.corner(6).Parent = detail
	Components.padding(14).Parent = detail
	detailTitle = Components.label({ Text = "", Font = F.Heading, TextSize = 18, TextColor3 = C.RedBright, Size = UDim2.new(1, 0, 0, 24), Parent = detail })
	detailBody = Components.label({ Text = "", Font = F.Body, TextSize = 14, RichText = true, TextYAlignment = Enum.TextYAlignment.Top, Size = UDim2.new(1, 0, 1, -32), Position = UDim2.fromOffset(0, 32), Parent = detail })
	summaryLabel = Components.label({ Text = "", Font = F.Bold, TextSize = 14, TextColor3 = C.Amber, Size = UDim2.new(1, -56, 0, 50), Position = UDim2.new(0, 28, 1, -66), Parent = panel })
	renderDetail()
end

function ShiftPrepUI.update(myRoom: any)
	room = myRoom
	if panel and panel.Visible then
		renderList()
	end
end

-- one line for the room view
function ShiftPrepUI.summary(myRoom: any): string
	local active = (myRoom and myRoom.conditions) or {}
	if #active == 0 then
		return "Conditions: none (regular night)"
	end
	local names = {}
	for _, id in active do
		local c = ShiftConditions.get(id)
		if c then
			table.insert(names, tr(c.name))
		end
	end
	return string.format("Conditions: %s  (+%d%% shapliki)", table.concat(names, " + "), ShiftConditions.rewardBonus(active))
end

function ShiftPrepUI.show()
	renderList()
	renderDetail()
	Components.show(panel)
end

function ShiftPrepUI.hide()
	if panel and panel.Visible then
		Components.hide(panel)
	end
end

function ShiftPrepUI.isVisible(): boolean
	return panel ~= nil and panel.Visible
end

return ShiftPrepUI
