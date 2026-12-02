--!strict
-- AudioPlayer: builds Sound instances from AudioConfig definitions.
-- Works on the server (3D sounds everybody hears) and on the client
-- (local UI / music / heartbeat sounds).

local Debris = game:GetService("Debris")
local SoundService = game:GetService("SoundService")

local AudioConfig = require(script.Parent.Parent.Config.AudioConfig)

local AudioPlayer = {}

local rng = Random.new()

local RunService = game:GetService("RunService")

local function ensureGroup(name: string): SoundGroup
	-- the server creates the groups; clients wait for the replicated ones so
	-- volume settings affect server-made 3D sounds too
	local existing = if RunService:IsClient() then SoundService:WaitForChild(name, 6) else SoundService:FindFirstChild(name)
	if existing and existing:IsA("SoundGroup") then
		return existing
	end
	local group = Instance.new("SoundGroup")
	group.Name = name
	group.Volume = 1
	group.Parent = SoundService
	return group
end

AudioPlayer.Groups = {
	SFX = ensureGroup("SFX"),
	Music = ensureGroup("Music"),
	UI = ensureGroup("UI"),
	Ambient = ensureGroup("Ambient"),
	Monster = ensureGroup("Monster"),
}

local function applyEffects(sound: Sound, effects: { string }?)
	if not effects then
		return
	end
	for priority, presetName in effects do
		local preset = AudioConfig.EffectPresets[presetName]
		if preset then
			local ok, effect = pcall(Instance.new, preset.className)
			if ok and effect then
				for property, value in preset.properties do
					pcall(function()
						(effect :: any)[property] = value
					end)
				end
				pcall(function()
					(effect :: any).Priority = 10 - priority
				end)
				effect.Parent = sound
			end
		end
	end
end

-- Creates (but does not play) a sound for a config key.
function AudioPlayer.create(key: string, parent: Instance?, group: SoundGroup?): Sound?
	local def = AudioConfig.Sounds[key] or (AudioConfig.ProceduralLayers :: any)[key]
	if not def or def.id == "" then
		return nil
	end
	local sound = Instance.new("Sound")
	sound.Name = key
	sound.SoundId = def.id
	sound.Volume = def.volume
	local speed = def.speed or 1
	if def.speedVariance then
		speed += rng:NextNumber(-def.speedVariance, def.speedVariance)
	end
	sound.PlaybackSpeed = speed
	sound.Looped = def.looped == true
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMaxDistance = def.rollOff or 100
	sound.RollOffMinDistance = def.rollOffMin or 6
	sound.SoundGroup = group or (def.group and (AudioPlayer.Groups :: any)[def.group]) or AudioPlayer.Groups.SFX
	applyEffects(sound, def.effects)
	sound.Parent = parent or SoundService
	return sound
end

-- Fire-and-forget sound attached to a part (3D) or the SoundService (2D).
function AudioPlayer.play(key: string, parent: Instance?, volumeScale: number?, group: SoundGroup?): Sound?
	local sound = AudioPlayer.create(key, parent, group)
	if not sound then
		return nil
	end
	if volumeScale then
		sound.Volume *= volumeScale
	end
	sound:Play()
	local length = if sound.TimeLength > 0 then sound.TimeLength / math.max(sound.PlaybackSpeed, 0.05) else 6
	Debris:AddItem(sound, math.min(length + 1, 20))
	local def = AudioConfig.Sounds[key]
	if def and def.layers then
		for _, layer in def.layers do
			if layer ~= key then
				AudioPlayer.play(layer, parent, volumeScale, group)
			end
		end
	end
	return sound
end

-- Plays a 3D sound at a world position using a temporary invisible anchor.
function AudioPlayer.playAt(key: string, position: Vector3, volumeScale: number?): Sound?
	local anchor = Instance.new("Part")
	anchor.Name = "SoundAnchor"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	anchor.Transparency = 1
	anchor.Size = Vector3.one * 0.2
	anchor.Position = position
	anchor.Parent = workspace
	local sound = AudioPlayer.play(key, anchor, volumeScale)
	Debris:AddItem(anchor, 12)
	return sound
end

return AudioPlayer
