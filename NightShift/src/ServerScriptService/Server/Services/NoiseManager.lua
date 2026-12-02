--!strict
-- NoiseManager: the authoritative sound-event system.
--
-- * Computes every player's noise level from SERVER-measured movement
--   (velocity of the character, floor material, carried items) - the client
--   cannot fake being quiet.
-- * Registers one-off sound events (drops, cart crashes, doors, hazards...)
--   with their world position and loudness.
-- * Broadcasts both to listeners (the monster AI) through NoiseManager.Heard.
-- * Replicates each player's meter (0..100) through the "Noise" attribute.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local NoiseConfig = require(Shared.Config.NoiseConfig)
local Signal = require(Shared.Util.Signal)
local MatchState = require(script.Parent.MatchState)

local NoiseManager = {}
local S: any

export type NoiseEvent = {
	position: Vector3,
	loudness: number,
	source: Player?,
	kind: string, -- "Movement" | "Body" | "Cart" | "Drop" | "Door" | "Hazard" | "Event" | "Hide" | "Interact"
	time: number,
}

NoiseManager.Heard = Signal.new()

type PlayerNoise = {
	meter: number, -- continuous smoothed meter (percent)
	impulse: number, -- spike meter (percent)
	extra: number, -- continuous loudness added this tick by other systems (cart rolling)
	lastEmit: number,
	peak: number,
	connections: { RBXScriptConnection },
	lastPos: Vector3?, -- last sampled root position (displacement-based speed)
	lastValid: Vector3?, -- last position that passed the speed check
	ignoreUntil: number, -- server teleports (spawn, hiding) are not movement
	violations: number,
}
local data: { [Player]: PlayerNoise } = {}

local function state(player: Player): PlayerNoise
	local entry = data[player]
	if not entry then
		entry = { meter = 0, impulse = 0, extra = 0, lastEmit = 0, peak = 0, connections = {}, ignoreUntil = 0, violations = 0 }
		data[player] = entry
	end
	return entry
end

local function isActive(): boolean
	return MatchState.get("Phase") == "Day"
end

-- Public: register a sound in the world.
function NoiseManager:Emit(position: Vector3, loudness: number, source: Player?, kind: string)
	if not isActive() then
		return
	end
	if loudness ~= loudness or loudness <= 0 then
		return
	end
	loudness = math.clamp(loudness, 0, 1)
	if source then
		local entry = state(source)
		entry.impulse = math.max(entry.impulse, loudness * 100)
	end
	NoiseManager.Heard:Fire({
		position = position,
		loudness = loudness,
		source = source,
		kind = kind,
		time = os.clock(),
	} :: NoiseEvent)
end

-- Public: other systems add continuous loudness for the current tick (e.g. rolling cart)
function NoiseManager:AddContinuous(player: Player, loudness: number)
	local entry = state(player)
	entry.extra = math.max(entry.extra, loudness)
end

-- Call before the SERVER moves a character (spawn, hide, exit) so the jump in
-- position is not treated as movement / a speed hack.
function NoiseManager:IgnoreMovement(player: Player, seconds: number?)
	local entry = state(player)
	entry.ignoreUntil = os.clock() + (seconds or 0.6)
	entry.lastPos = nil
	entry.lastValid = nil
end

-- Max plausible horizontal speed (studs/s): sprint + knockback + margin
local MAX_PLAUSIBLE_SPEED = 62

function NoiseManager:GetPeak(player: Player): number
	local entry = data[player]
	return entry and entry.peak or 0
end

function NoiseManager:ResetPeaks()
	for _, entry in data do
		entry.peak = 0
	end
end

local function hookCharacter(player: Player, character: Model)
	local entry = state(player)
	for _, c in entry.connections do
		c:Disconnect()
	end
	table.clear(entry.connections)
	local humanoid = character:WaitForChild("Humanoid", 5) :: Humanoid?
	local root = character:WaitForChild("HumanoidRootPart", 5) :: BasePart?
	if not humanoid or not root then
		return
	end
	local fallSpeed = 0
	table.insert(entry.connections, humanoid.StateChanged:Connect(function(_old, new)
		if not S.GameManager:IsPlayerActive(player) then
			return
		end
		if new == Enum.HumanoidStateType.Jumping then
			NoiseManager:Emit(root.Position, NoiseConfig.Impulses.Jump, player, "Body")
		elseif new == Enum.HumanoidStateType.Freefall then
			fallSpeed = 0
		elseif new == Enum.HumanoidStateType.Landed then
			local loud = if fallSpeed > 45 then NoiseConfig.Impulses.HardLand else NoiseConfig.Impulses.Land
			NoiseManager:Emit(root.Position, loud, player, "Body")
		end
	end))
	table.insert(entry.connections, RunService.Heartbeat:Connect(function()
		local vy = root.AssemblyLinearVelocity.Y
		if vy < -fallSpeed then
			fallSpeed = -vy
		end
	end))
end

local accumulator = 0
local TICK = 0.1

local function step(dt: number)
	local now = os.clock()
	local meterCfg = NoiseConfig.Meter
	local active = isActive()
	local alarm = MatchState.get("Alarm") == true
	for _, player in Players:GetPlayers() do
		local entry = state(player)
		local target = 0
		local movementLoudness = 0
		local root = S.CharacterService:GetRoot(player)
		local humanoid = S.CharacterService:GetHumanoid(player)
		if active and root and humanoid and S.GameManager:IsPlayerActive(player) and not player:GetAttribute("Hidden") then
			local velocity = root.AssemblyLinearVelocity
			local speed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
			-- Anti-bypass: also measure the real displacement since the last tick.
			-- Moving the character by CFrame (exploit) has ~0 velocity but still
			-- moves it, so the louder of the two values is used.
			local position = root.Position
			if now >= entry.ignoreUntil and entry.lastPos then
				local delta = position - (entry.lastPos :: Vector3)
				local displacementSpeed = Vector3.new(delta.X, 0, delta.Z).Magnitude / math.max(dt, 1 / 60)
				if displacementSpeed > MAX_PLAUSIBLE_SPEED then
					entry.violations += 1
					if entry.violations >= 3 and entry.lastValid then
						-- impossible movement: put the character back
						entry.violations = 0
						root.AssemblyLinearVelocity = Vector3.zero
						local character = player.Character
						if character then
							character:PivotTo(CFrame.new(entry.lastValid :: Vector3) * root.CFrame.Rotation)
						end
						position = entry.lastValid :: Vector3
						warn("[NoiseManager] movement correction for " .. player.Name)
					end
				else
					entry.violations = math.max(0, entry.violations - 1)
					entry.lastValid = position
					speed = math.max(speed, math.min(displacementSpeed, 30))
				end
			elseif not entry.lastValid then
				entry.lastValid = position
			end
			entry.lastPos = position
			local grounded = humanoid.FloorMaterial ~= Enum.Material.Air
			movementLoudness = NoiseConfig.movementLoudness(speed)
			if grounded then
				local mult = NoiseConfig.FloorMultipliers[humanoid.FloorMaterial.Name] or NoiseConfig.DefaultFloorMultiplier
				-- the floor only matters for footsteps, not for breathing
				if speed > 2 then
					movementLoudness *= mult
				end
			end
			movementLoudness *= S.ClassService:Mod(player, "footstepNoise", 1) * S.UpgradeService:Mod("footstepNoise", 1)
			-- shift conditions: WET FLOORS (louder steps); thunder / a humming
			-- broken freezer briefly cover footsteps (ShiftDirector)
			if S.ShiftDirector then
				movementLoudness *= S.ShiftDirector:Value("movementNoise", 1) * S.ShiftDirector:NoiseMask(root.Position)
			end
			local carried = player:GetAttribute("CarryCount") or 0
			if speed > 2 then
				movementLoudness += carried * NoiseConfig.CarryRattlePerItem
			end
			-- extra continuous sources (cart wheels) ADD to the footsteps: with
			-- max() a quiet rolling cart could never be heard over walking
			movementLoudness += entry.extra
			if alarm then
				movementLoudness *= NoiseConfig.AlarmMasking
			elseif MatchState.get("PAMusic") == true then
				movementLoudness *= 0.8 -- the warped PA jingle covers some footsteps
			end
			target = movementLoudness * 100
			-- broadcast continuous movement noise to the monster
			if now - entry.lastEmit >= meterCfg.EmitInterval and movementLoudness > 0.025 then
				entry.lastEmit = now
				NoiseManager.Heard:Fire({
					position = root.Position,
					loudness = movementLoudness,
					source = player,
					kind = "Movement",
					time = now,
				} :: NoiseEvent)
			end
		else
			entry.lastPos = nil
		end
		entry.extra = 0
		-- smooth meter
		if entry.meter < target then
			entry.meter = math.min(target, entry.meter + meterCfg.RiseSpeed * dt)
		else
			entry.meter = math.max(target, entry.meter - meterCfg.FallSpeed * dt)
		end
		entry.impulse = math.max(0, entry.impulse - meterCfg.ImpulseDecay * dt)
		local value = math.clamp(math.max(entry.meter, entry.impulse), 0, 100)
		if value > entry.peak then
			entry.peak = value
		end
		local previous = player:GetAttribute("Noise") or 0
		if math.abs(previous - value) >= meterCfg.SendThreshold or (value == 0 and previous ~= 0) then
			player:SetAttribute("Noise", math.floor(value * 10 + 0.5) / 10)
		end
	end
end

function NoiseManager:Init(services)
	S = services
end

function NoiseManager:Start()
	local function onPlayer(player: Player)
		state(player)
		player.CharacterAdded:Connect(function(character)
			hookCharacter(player, character)
		end)
		if player.Character then
			task.spawn(hookCharacter, player, player.Character)
		end
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		local entry = data[player]
		if entry then
			for _, c in entry.connections do
				c:Disconnect()
			end
		end
		data[player] = nil
	end)
	RunService.Heartbeat:Connect(function(dt)
		accumulator += dt
		if accumulator >= TICK then
			local elapsed = accumulator
			accumulator = 0
			step(elapsed)
		end
	end)
end

return NoiseManager
