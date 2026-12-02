--!strict
-- SideTaskService: optional tasks during a shift (SideTaskConfig).
--   * placed on points the world tests prove reachable (patrol waypoints,
--     battery / note spots) in a zone of the store
--   * checked on the server only (proximity / ProximityPrompt), never trusted
--     from the client
--   * completing one: a crew bonus (shapliki at the end of the day), a stat,
--     a notification; ignoring them never blocks the shift
--   * all objects are removed at the end of the day
-- MatchState.SideTasks = JSON [{ id, type, title, zone, done, position }]

local HttpService = game:GetService("HttpService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local SideTaskConfig = require(Shared.Config.SideTaskConfig)
local GameConfig = require(Shared.Config.GameConfig)
local MapLayout = require(Shared.Config.MapLayout)
local Net = require(Shared.Util.Net)
local AudioPlayer = require(Shared.Util.AudioPlayer)
local MatchState = require(script.Parent.MatchState)

local SideTaskService = {}
local S: any

type Task = { id: number, type: string, title: string, zone: string, position: Vector3, done: boolean, model: Instance?, dwell: { [Player]: number } }

local tasks: { Task } = {}
local token = 0
local completed = 0
local folder: Folder? = nil
local nextId = 0

local function zoneName(id: string): string
	for _, z in MapLayout.Zones do
		if z.id == id then
			return z.displayName
		end
	end
	return id
end

local function publish()
	local list = {}
	for _, t in tasks do
		table.insert(list, { id = t.id, type = t.type, title = t.title, zone = t.zone, done = t.done, x = math.floor(t.position.X), y = math.floor(t.position.Y), z = math.floor(t.position.Z) })
	end
	MatchState.set("SideTasks", HttpService:JSONEncode(list))
end

local function getFolder(): Folder
	if folder and folder.Parent then
		return folder
	end
	local f = Instance.new("Folder")
	f.Name = "SideTasks"
	f.Parent = workspace
	folder = f
	return f
end

-- reachable points of a zone: patrol waypoints + battery / note spots
local function pointsIn(zoneId: string): { Vector3 }
	local out = {}
	local layout = S.Layout
	for _, wp in layout.waypoints or {} do
		if wp.zone == zoneId then
			table.insert(out, wp.position)
		end
	end
	for _, list in { layout.batterySpawns or {}, layout.noteSpawns or {} } do
		for _, cf in list do
			local zone = MapLayout.zoneAt(cf.Position)
			if zone and zone.id == zoneId then
				table.insert(out, cf.Position)
			end
		end
	end
	return out
end

local function complete(t: Task, by: Player?)
	if t.done then
		return -- protected against double completion
	end
	t.done = true
	completed += 1
	if t.model then
		t.model:Destroy()
		t.model = nil
	end
	local def = SideTaskConfig.Types[t.type]
	if def.noise and def.noise > 0 then
		S.NoiseManager:Emit(t.position, def.noise, by, "Interact")
	end
	for _, player in S.GameManager:GetMatchPlayers() do
		S.DataManager:AddStat(player, "sideTasks", 1)
	end
	publish()
	local who = if by then by.DisplayName else "The crew"
	Net.fireClients("Notify", S.GameManager:GetMatchPlayers(), who .. " finished: " .. t.title, "task", 4)
end

local function makePrompt(parent: BasePart, action: string, hold: number, t: Task)
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = action
	prompt.ObjectText = "Optional task"
	prompt.HoldDuration = hold
	prompt.MaxActivationDistance = 8
	prompt.RequiresLineOfSight = false
	prompt.Style = Enum.ProximityPromptStyle.Custom
	prompt.Parent = parent
	prompt.Triggered:Connect(function(player)
		if not S.GameManager:IsPlayerActive(player) or player:GetAttribute("Hidden") then
			return
		end
		local root = S.CharacterService:GetRoot(player)
		if not root or (root.Position - parent.Position).Magnitude > 12 then
			return -- server-side distance check
		end
		complete(t, player)
	end)
end

local function buildPanel(position: Vector3, t: Task): Instance
	local box = Instance.new("Part")
	box.Name = "FaultyPanel"
	box.Size = Vector3.new(2.2, 3, 0.8)
	box.CFrame = CFrame.new(position + Vector3.new(0, 1.5, 0))
	box.Material = Enum.Material.Metal
	box.Color = Color3.fromRGB(90, 95, 100)
	box.Anchored = true
	box.CanCollide = false -- never blocks a route
	box.Parent = getFolder()
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(120, 180, 255)
	light.Range = 10
	light.Brightness = 1.4
	light.Parent = box
	local sparks = Instance.new("ParticleEmitter")
	sparks.Rate = 8
	sparks.Lifetime = NumberRange.new(0.2, 0.5)
	sparks.Speed = NumberRange.new(6, 10)
	sparks.SpreadAngle = Vector2.new(60, 60)
	sparks.Size = NumberSequence.new(0.12)
	sparks.Color = ColorSequence.new(Color3.fromRGB(170, 210, 255))
	sparks.LightEmission = 1
	sparks.Parent = box
	makePrompt(box, "Repair", SideTaskConfig.Types.Repair.hold or 3, t)
	AudioPlayer.play("ElectricHum", box, 0.6)
	return box
end

local function buildKeys(position: Vector3, t: Task): Instance
	local ring = Instance.new("Part")
	ring.Name = "LostKeys"
	ring.Shape = Enum.PartType.Cylinder
	ring.Size = Vector3.new(0.15, 0.7, 0.7)
	ring.CFrame = CFrame.new(position + Vector3.new(0, 0.3, 0)) * CFrame.Angles(0, 0, math.pi / 2)
	ring.Material = Enum.Material.Metal
	ring.Color = Color3.fromRGB(210, 180, 90)
	ring.Reflectance = 0.3
	ring.Anchored = true
	ring.CanCollide = false
	ring.Parent = getFolder()
	local glint = Instance.new("PointLight")
	glint.Color = Color3.fromRGB(255, 220, 140)
	glint.Range = 5
	glint.Brightness = 0.8
	glint.Parent = ring
	makePrompt(ring, "Pick up", SideTaskConfig.Types.LostKeys.hold or 0.6, t)
	return ring
end

local function spawnTask(kind: string, zoneId: string, rng: Random): boolean
	local points = pointsIn(zoneId)
	if #points == 0 then
		return false
	end
	local position = points[rng:NextInteger(1, #points)]
	position = Vector3.new(position.X, 0.2, position.Z)
	local def = SideTaskConfig.Types[kind]
	nextId += 1
	local t: Task = { id = nextId, type = kind, title = string.format(def.title, zoneName(zoneId)), zone = zoneId, position = position, done = false, dwell = {} }
	if kind == "Repair" then
		t.model = buildPanel(position, t)
	elseif kind == "LostKeys" then
		t.model = buildKeys(position, t)
	end
	table.insert(tasks, t)
	publish()
	Net.fireClients("Notify", S.GameManager:GetMatchPlayers(), "OPTIONAL TASK: " .. t.title, "task", 5)
	return true
end

-- RoundManager: the shift went live
function SideTaskService:StartDay(dayIndex: number)
	self:EndDay()
	token += 1
	local my = token
	if GameConfig.SideTasksEnabled ~= true then
		return -- optional tasks are switched off (GameConfig.SideTasksEnabled)
	end
	local seed = (S.ShiftDirector and S.ShiftDirector:GetSeed() or 0) + dayIndex * 101
	local rng = Random.new(seed)
	local plan = SideTaskConfig.plan(seed, SideTaskConfig.MaxPerDay, SideTaskConfig.Zones)
	task.spawn(function()
		task.wait(rng:NextNumber(SideTaskConfig.FirstDelay[1], SideTaskConfig.FirstDelay[2]))
		for i, entry in plan do
			if token ~= my or MatchState.get("Phase") ~= "Day" then
				return
			end
			-- no new task once the crew is running for the exit
			if MatchState.get("Escape") == true then
				return
			end
			pcall(spawnTask, entry.type, entry.zone, rng)
			if i < #plan then
				task.wait(rng:NextNumber(SideTaskConfig.Gap[1], SideTaskConfig.Gap[2]))
			end
		end
	end)
	-- inspect tasks: a crew member must stay inside the area for a moment
	task.spawn(function()
		while token == my do
			task.wait(1)
			for _, t in tasks do
				if not t.done and t.type == "Inspect" then
					local def = SideTaskConfig.Types.Inspect
					for _, player in S.GameManager:GetAlivePlayers() do
						local root = S.CharacterService:GetRoot(player)
						local near = root and (root.Position * Vector3.new(1, 0, 1) - t.position * Vector3.new(1, 0, 1)).Magnitude <= (def.radius or 14)
						t.dwell[player] = if near then (t.dwell[player] or 0) + 1 else 0
						if (t.dwell[player] or 0) >= (def.dwell or 3) then
							complete(t, player)
							break
						end
					end
				end
			end
		end
	end)
end

function SideTaskService:CompletedCount(): number
	return completed
end

function SideTaskService:Complete(id: number, by: Player?): boolean
	for _, t in tasks do
		if t.id == id and not t.done then
			complete(t, by)
			return true
		end
	end
	return false
end

function SideTaskService:GetTasks(): { Task }
	return tasks
end

function SideTaskService:EndDay()
	token += 1
	for _, t in tasks do
		if t.model then
			t.model:Destroy()
		end
	end
	tasks = {}
	completed = 0
	if folder then
		folder:Destroy()
		folder = nil
	end
	MatchState.set("SideTasks", "[]")
end

-- test hook: spawn a task right now
function SideTaskService:SpawnNow(kind: string, zoneId: string): boolean
	return spawnTask(kind, zoneId, Random.new(1))
end

function SideTaskService:Init(services)
	S = services
end

function SideTaskService:Start() end

return SideTaskService
