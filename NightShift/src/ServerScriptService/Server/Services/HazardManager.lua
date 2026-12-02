--!strict
-- HazardManager: interactive / noisy world elements.
--   * Doors       - open/close prompt, creak noise, the monster bursts them open
--   * Shutters    - lowered by the "closed passages" event (pathfinding adapts)
--   * Can stacks  - knock them over by running or ramming a cart: very loud
--   * Glass       - crunches under anything faster than sneaking
--   * Puddles     - splash when running

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local NoiseConfig = require(Shared.Config.NoiseConfig)
local AudioPlayer = require(Shared.Util.AudioPlayer)

local HazardManager = {}
local S: any

local rng = Random.new()

type DoorState = { model: Model, panel: BasePart, hinge: CFrame, width: number, height: number, open: boolean, moving: boolean, prompt: ProximityPrompt }
local doors: { DoorState } = {}
local canHomes: { [BasePart]: CFrame } = {}
local knocked: { [Model]: boolean } = {}
local touchCooldown: { [string]: number } = {}

local function characterFromPart(part: BasePart): (Player?, BasePart?)
	local model = part:FindFirstAncestorOfClass("Model")
	while model and not model:FindFirstChildOfClass("Humanoid") do
		model = model:FindFirstAncestorOfClass("Model")
	end
	if not model then
		return nil, nil
	end
	local player = Players:GetPlayerFromCharacter(model)
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart?
	return player, root
end

local function horizontalSpeed(part: BasePart): number
	local v = part.AssemblyLinearVelocity
	return Vector3.new(v.X, 0, v.Z).Magnitude
end

local function cooldown(key: string, seconds: number): boolean
	local t = os.clock()
	if (touchCooldown[key] or 0) > t then
		return false
	end
	touchCooldown[key] = t + seconds
	return true
end

----------------------------------------------------------------------
-- doors
----------------------------------------------------------------------
local function doorCFrame(door: DoorState, angle: number): CFrame
	return door.hinge * CFrame.Angles(0, angle, 0) * CFrame.new(door.width / 2, door.height / 2, 0)
end

local function setDoor(door: DoorState, open: boolean, fromPosition: Vector3?, byMonster: boolean?, player: Player?)
	if door.moving or door.open == open then
		return
	end
	door.moving = true
	door.open = open
	door.model:SetAttribute("Open", open)
	local angle = 0
	if open then
		local side = 1
		if fromPosition then
			side = if (fromPosition - door.hinge.Position):Dot(door.hinge.LookVector) > 0 then 1 else -1
		end
		angle = -side * math.rad(100)
	end
	door.panel.CanCollide = false
	local tween = TweenService:Create(door.panel, TweenInfo.new(if byMonster then 0.18 else 0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { CFrame = doorCFrame(door, angle) })
	tween:Play()
	tween.Completed:Once(function()
		door.moving = false
		door.panel.CanCollide = true
	end)
	door.prompt.ActionText = if open then "Close" else "Open"
	if byMonster then
		AudioPlayer.play("DoorOpen", door.panel, 1.6)
	elseif open then
		AudioPlayer.play("DoorOpen", door.panel)
		S.NoiseManager:Emit(door.panel.Position, NoiseConfig.Impulses.DoorOpen, player, "Door")
	else
		AudioPlayer.play("DoorClose", door.panel)
		S.NoiseManager:Emit(door.panel.Position, NoiseConfig.Impulses.DoorOpen * 0.8, player, "Door")
	end
end

local function setupDoors()
	for _, model in S.Layout.doors do
		local panel = model.PrimaryPart :: BasePart
		local hingePosition = model:GetAttribute("HingePosition") :: Vector3
		local hingeYaw = model:GetAttribute("HingeYaw") :: number
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "DoorPrompt"
		prompt.ActionText = "Open"
		prompt.ObjectText = "Door"
		prompt.HoldDuration = 0
		prompt.MaxActivationDistance = 7
		prompt.RequiresLineOfSight = false
		prompt.KeyboardKeyCode = Enum.KeyCode.E
		prompt.Style = Enum.ProximityPromptStyle.Custom
		prompt.Exclusivity = Enum.ProximityPromptExclusivity.OnePerButton
		prompt.Parent = panel
		local door: DoorState = {
			model = model,
			panel = panel,
			hinge = CFrame.new(hingePosition) * CFrame.Angles(0, hingeYaw, 0),
			width = model:GetAttribute("Width") :: number,
			height = model:GetAttribute("Height") :: number,
			open = false,
			moving = false,
			prompt = prompt,
		}
		table.insert(doors, door)
		prompt.Triggered:Connect(function(player)
			if (not S.GameManager:IsPlayerActive(player) and S.MatchState.get("Phase") == "Day") or player:GetAttribute("Hidden") then
				return
			end
			local root = S.CharacterService:GetRoot(player)
			if not root or (root.Position - panel.Position).Magnitude > 11 then
				return
			end
			setDoor(door, not door.open, root.Position, false, player)
		end)
	end
end

----------------------------------------------------------------------
-- can stacks, glass, puddles
----------------------------------------------------------------------
local function knockStack(model: Model, culprit: Player?)
	if knocked[model] then
		return
	end
	knocked[model] = true
	local trigger = model.PrimaryPart :: BasePart
	for _, can in model:GetChildren() do
		if can:IsA("BasePart") and can.Name == "Can" then
			can.Anchored = false
			can.CanCollide = true
			can.AssemblyLinearVelocity = Vector3.new(rng:NextNumber(-14, 14), rng:NextNumber(4, 12), rng:NextNumber(-14, 14))
			can.AssemblyAngularVelocity = Vector3.new(rng:NextNumber(-8, 8), rng:NextNumber(-8, 8), rng:NextNumber(-8, 8))
		end
	end
	AudioPlayer.play("CanCrash", trigger)
	S.NoiseManager:Emit(trigger.Position, NoiseConfig.Impulses.CanStackCrash, culprit, "Hazard")
	if culprit then
		S.GameManager:RecordStat(culprit, "accidents", 1)
	end
end

local function setupHazards()
	for _, model in S.Layout.canStacks do
		for _, can in model:GetChildren() do
			if can:IsA("BasePart") and can.Name == "Can" then
				canHomes[can] = can.CFrame
			end
		end
		local trigger = model.PrimaryPart :: BasePart
		trigger.Touched:Connect(function(hit)
			if knocked[model] or S.MatchState.get("Phase") ~= "Day" then
				return
			end
			-- carts always knock stacks over when moving
			if hit.CollisionGroup == "Cart" then
				if horizontalSpeed(hit) > 5 then
					local cartModel = hit:FindFirstAncestorOfClass("Model")
					local pusher: Player? = nil
					for _, player in Players:GetPlayers() do
						if player:GetAttribute("Pushing") then
							local root = S.CharacterService:GetRoot(player)
							if root and cartModel and cartModel.PrimaryPart and (root.Position - cartModel.PrimaryPart.Position).Magnitude < 9 then
								pusher = player
							end
						end
					end
					knockStack(model, pusher)
				end
				return
			end
			local player, root = characterFromPart(hit)
			if player and root and horizontalSpeed(root) > 13.5 then
				knockStack(model, player)
			end
		end)
	end
	for _, patch in S.Layout.glassPatches do
		patch.Touched:Connect(function(hit)
			if S.MatchState.get("Phase") ~= "Day" then
				return
			end
			local player, root = characterFromPart(hit)
			if player and root and horizontalSpeed(root) > 8.6 and cooldown(player.Name .. patch:GetFullName(), 1.2) then
				AudioPlayer.play("Glass", patch)
				S.NoiseManager:Emit(patch.Position, NoiseConfig.Impulses.GlassStep, player, "Hazard")
			end
		end)
	end
	for _, puddle in S.Layout.puddles do
		puddle.Touched:Connect(function(hit)
			if S.MatchState.get("Phase") ~= "Day" then
				return
			end
			local player, root = characterFromPart(hit)
			if player and root and horizontalSpeed(root) > 13 and cooldown(player.Name .. puddle:GetFullName(), 0.8) then
				AudioPlayer.play("Puddle", puddle)
				S.NoiseManager:Emit(puddle.Position, NoiseConfig.Impulses.PuddleStep, player, "Hazard")
			end
		end)
	end
end

----------------------------------------------------------------------
-- shutters
----------------------------------------------------------------------
function HazardManager:SetShutter(model: Model, closed: boolean)
	local panel = model.PrimaryPart :: BasePart
	if model:GetAttribute("Closed") == closed then
		return
	end
	model:SetAttribute("Closed", closed)
	local y = if closed then panel:GetAttribute("ClosedY") else panel:GetAttribute("OpenY")
	local goal = CFrame.new(panel.Position.X, y :: number, panel.Position.Z) * panel.CFrame.Rotation
	TweenService:Create(panel, TweenInfo.new(if closed then 2.2 else 1.2, Enum.EasingStyle.Linear), { CFrame = goal }):Play()
	if closed then
		AudioPlayer.play("ShutterClose", panel)
	end
end

local warehouseSealed = false

-- Chapter 1: the warehouse is closed off (roll-down shutters on every way in)
function HazardManager:SetWarehouseSealed(sealed: boolean)
	warehouseSealed = sealed
	for _, shutter in S.Layout.shutters do
		if shutter:GetAttribute("SealsWarehouse") then
			if sealed then
				self:SetShutter(shutter, true)
			elseif shutter:GetAttribute("SealOnly") then
				self:SetShutter(shutter, false)
			end
		end
	end
end

function HazardManager:IsWarehouseSealed(): boolean
	return warehouseSealed
end

function HazardManager:CloseRandomShutters(count: number): number
	local list = {}
	for _, shutter in S.Layout.shutters do
		if not shutter:GetAttribute("SealOnly") and shutter:GetAttribute("Closed") ~= true then
			table.insert(list, shutter)
		end
	end
	local closed = 0
	for _ = 1, math.min(count, #list) do
		local shutter = table.remove(list, rng:NextInteger(1, #list)) :: Model
		self:SetShutter(shutter, true)
		closed += 1
	end
	return closed
end

----------------------------------------------------------------------
-- reset per day
----------------------------------------------------------------------
-- Event: doors far from every player slam on their own. The slam is a real
-- sound in the world, so it can lure the creature away (or toward you).
function HazardManager:SlamRandomDoors(count: number, minDistance: number)
	local candidates = {}
	for _, door in doors do
		local far = true
		for _, player in S.GameManager:GetAlivePlayers() do
			local root = S.CharacterService:GetRoot(player)
			if root and (root.Position - door.panel.Position).Magnitude < minDistance then
				far = false
			end
		end
		if far and not door.moving then
			table.insert(candidates, door)
		end
	end
	for _ = 1, math.min(count, #candidates) do
		local door = table.remove(candidates, rng:NextInteger(1, #candidates)) :: DoorState
		setDoor(door, not door.open, door.panel.Position + door.hinge.LookVector * 3, false, nil)
		AudioPlayer.play("DoorClose", door.panel, 1.8)
		S.NoiseManager:Emit(door.panel.Position, NoiseConfig.Impulses.DoorSlam, nil, "Event")
	end
end

function HazardManager:ResetForDay()
	for can, home in canHomes do
		can.Anchored = true
		can.CanCollide = true
		can.AssemblyLinearVelocity = Vector3.zero
		can.CFrame = home
	end
	knocked = {}
	for _, door in doors do
		-- leave about a third of the doors open so each night feels different
		local wantOpen = rng:NextNumber() < 0.33
		door.moving = false
		door.open = wantOpen
		door.model:SetAttribute("Open", wantOpen)
		door.panel.CFrame = doorCFrame(door, if wantOpen then math.rad(if rng:NextNumber() < 0.5 then 100 else -100) else 0)
		door.panel.CanCollide = true
		door.prompt.ActionText = if wantOpen then "Close" else "Open"
	end
	for _, shutter in S.Layout.shutters do
		local panel = shutter.PrimaryPart :: BasePart
		shutter:SetAttribute("Closed", false)
		panel.CFrame = CFrame.new(panel.Position.X, panel:GetAttribute("OpenY") :: number, panel.Position.Z) * panel.CFrame.Rotation
	end
end

function HazardManager:Init(services)
	S = services
end

function HazardManager:Start()
	setupDoors()
	setupHazards()
	-- the monster bursts doors open when it walks into them
	task.spawn(function()
		while true do
			task.wait(0.25)
			local position = S.MonsterAI:GetPosition()
			if position then
				for _, door in doors do
					if not door.open and (door.panel.Position - position).Magnitude < 9 then
						setDoor(door, true, position, true, nil)
					end
				end
			end
		end
	end)
end

return HazardManager
