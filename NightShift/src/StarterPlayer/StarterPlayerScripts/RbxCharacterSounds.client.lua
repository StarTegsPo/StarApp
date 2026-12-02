--!strict
-- RbxCharacterSounds override (replaces Roblox's default character sounds).
-- Footsteps for EVERY character, scaled by speed so players can actually
-- hear the difference between sneaking, walking, running and sprinting -
-- the same distinction the monster makes on the server.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local FOOTSTEP_ID = "rbxasset://sounds/action_footsteps_plastic.mp3"
local JUMP_ID = "rbxasset://sounds/action_jump.mp3"
local LAND_ID = "rbxasset://sounds/action_jump_land.mp3"

local MATERIAL_PITCH: { [string]: number } = {
	DiamondPlate = 1.25,
	Metal = 1.2,
	CeramicTiles = 1.05,
	Marble = 1.1,
	Carpet = 0.8,
	Concrete = 0.95,
	Grass = 0.85,
	Asphalt = 0.95,
}

type Rig = { character: Model, root: BasePart, humanoid: Humanoid, steps: Sound, jump: Sound, land: Sound }
local rigs: { [Model]: Rig } = {}

local function sfxGroup(): SoundGroup?
	local group = SoundService:FindFirstChild("SFX")
	return if group and group:IsA("SoundGroup") then group else nil
end

local function makeSound(parent: Instance, id: string, looped: boolean): Sound
	local sound = Instance.new("Sound")
	sound.SoundId = id
	sound.Looped = looped
	sound.Volume = 0
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = 5
	sound.RollOffMaxDistance = 80
	sound.SoundGroup = sfxGroup()
	sound.Parent = parent
	return sound
end

local function setup(character: Model)
	local root = character:WaitForChild("HumanoidRootPart", 10) :: BasePart?
	local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
	if not root or not humanoid then
		return
	end
	local rig: Rig = {
		character = character,
		root = root,
		humanoid = humanoid,
		steps = makeSound(root, FOOTSTEP_ID, true),
		jump = makeSound(root, JUMP_ID, false),
		land = makeSound(root, LAND_ID, false),
	}
	rig.steps:Play()
	humanoid.StateChanged:Connect(function(_, new)
		if new == Enum.HumanoidStateType.Jumping then
			rig.jump.Volume = 0.35
			rig.jump:Play()
		elseif new == Enum.HumanoidStateType.Landed then
			rig.land.Volume = 0.5
			rig.land:Play()
		end
	end)
	rigs[character] = rig
	character.Destroying:Connect(function()
		rigs[character] = nil
	end)
end

local function onPlayer(player: Player)
	player.CharacterAdded:Connect(setup)
	if player.Character then
		task.spawn(setup, player.Character)
	end
end

Players.PlayerAdded:Connect(onPlayer)
for _, player in Players:GetPlayers() do
	onPlayer(player)
end

RunService.Heartbeat:Connect(function(dt)
	for character, rig in rigs do
		if not character.Parent then
			rigs[character] = nil
			continue
		end
		local v = rig.root.AssemblyLinearVelocity
		local speed = Vector3.new(v.X, 0, v.Z).Magnitude
		local grounded = rig.humanoid.FloorMaterial ~= Enum.Material.Air and rig.humanoid.Health > 0
		local target = 0
		if grounded and speed > 1 then
			-- sneak ~0.04, walk ~0.3, run ~0.55, sprint ~0.8
			target = math.clamp((speed - 5) / 22, 0.04, 0.85)
		end
		rig.steps.Volume += (target - rig.steps.Volume) * math.clamp(dt * 12, 0, 1)
		local pitch = MATERIAL_PITCH[rig.humanoid.FloorMaterial.Name] or 1
		rig.steps.PlaybackSpeed = math.clamp(speed / 14, 0.55, 1.75) * pitch
	end
end)
