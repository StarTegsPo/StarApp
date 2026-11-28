--!strict
-- AudioController: ambience + dynamic music driven by danger.
--   danger (0..1) = how close the monster is to the camera, boosted by its
--   state (chasing > investigating > patrolling). It drives:
--     * a tension drone and a chase layer (crossfaded)
--     * a heartbeat that speeds up as it approaches
--   Uploaded music (AudioConfig.Music) is used when ids are set; otherwise
--   procedural layers built from built-in sounds are used.
--   Zone reverb follows MapLayout zones (hangar store, tiled restrooms...).

local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local AudioConfig = require(Shared.Config.AudioConfig)
local MapLayout = require(Shared.Config.MapLayout)
local AudioPlayer = require(Shared.Util.AudioPlayer)
local Net = require(Shared.Util.Net)
local ClientState = require(script.Parent.Parent.ClientState)

local AudioController = {}

type Layer = { sound: Sound, base: number, target: number }
local layers: { [string]: Layer } = {}
local nextHeartbeat = 0
local danger = 0
local currentZone = ""

local function makeLayer(name: string, def: any, isMusic: boolean): Layer?
	if not def or def.id == "" then
		return nil
	end
	local sound = Instance.new("Sound")
	sound.Name = "Layer_" .. name
	sound.SoundId = def.id
	sound.Looped = true
	sound.Volume = 0
	sound.PlaybackSpeed = def.speed or 1
	sound.SoundGroup = if isMusic then AudioPlayer.Groups.Music else AudioPlayer.Groups.SFX
	for _, presetName in def.effects or {} do
		local preset = AudioConfig.EffectPresets[presetName]
		if preset then
			local effect = Instance.new(preset.className)
			for k, v in preset.properties do
				pcall(function()
					(effect :: any)[k] = v
				end)
			end
			effect.Parent = sound
		end
	end
	sound.Parent = SoundService
	sound:Play()
	return { sound = sound, base = def.volume, target = 0 }
end

local function buildLayers()
	local music = AudioConfig.Music
	local procedural = AudioConfig.ProceduralLayers
	-- uploaded tracks take priority over procedural layers
	layers.Lobby = makeLayer("Lobby", if music.Lobby.id ~= "" then music.Lobby else procedural.LobbyDrone, true) :: Layer
	layers.Ambient = makeLayer("Ambient", if music.Ambient.id ~= "" then music.Ambient else procedural.StoreHum, true) :: Layer
	layers.Tension = makeLayer("Tension", if music.Tension.id ~= "" then music.Tension else { id = procedural.TensionDrone.id, volume = 0.4, speed = procedural.TensionDrone.speed, effects = procedural.TensionDrone.effects }, true) :: Layer
	layers.Chase = makeLayer("Chase", if music.Chase.id ~= "" then music.Chase else { id = procedural.ChaseNoise.id, volume = 0.35, speed = procedural.ChaseNoise.speed, effects = procedural.ChaseNoise.effects }, true) :: Layer
	layers.Buzz = makeLayer("Buzz", AudioConfig.Sounds.LightBuzz, false) :: Layer
end

local function findMonster(): Model?
	local folder = workspace:FindFirstChild("Monster")
	if not folder then
		return nil
	end
	for _, child in folder:GetChildren() do
		if child:IsA("Model") then
			return child
		end
	end
	return nil
end

local STATE_WEIGHT = {
	IDLE = 0.04,
	RECOVER = 0.3,
	PATROL = 0,
	LISTENING = 0.08,
	SEARCHING = 0.12,
	INVESTIGATE = 0.15,
	RETURN = 0,
	CHASE = 0.4,
	ATTACK = 0.5,
}

local function computeDanger(): (number, string)
	if not ClientState.inMatch() then
		return 0, ""
	end
	local monster = findMonster()
	local camera = workspace.CurrentCamera
	if not monster or not camera then
		return 0, ""
	end
	local root = monster:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return 0, ""
	end
	local state = monster:GetAttribute("State") or "PATROL"
	local distance = (root.Position - camera.CFrame.Position).Magnitude
	local proximity = math.clamp(1 - distance / 130, 0, 1)
	local value = proximity * 0.75 + (STATE_WEIGHT[state] or 0) * math.clamp(1 - distance / 220, 0, 1)
	return math.clamp(value, 0, 1), state
end

local function step(dt: number)
	local rawDanger, state = computeDanger()
	danger += (rawDanger - danger) * math.clamp(dt * 2.5, 0, 1)
	ClientState.setQuiet("danger", danger)
	local inMatch = ClientState.inMatch()
	local menuOrLobby = not inMatch
	if layers.Lobby then
		layers.Lobby.target = if menuOrLobby then 1 else 0
	end
	if layers.Ambient then
		layers.Ambient.target = if inMatch then 1 - danger * 0.5 else 0
	end
	if layers.Tension then
		layers.Tension.target = if inMatch then math.clamp(danger * 1.6, 0, 1) else 0
	end
	if layers.Chase then
		layers.Chase.target = if inMatch and (state == "CHASE" or state == "ATTACK") then math.clamp(danger * 2, 0.2, 1) else 0
	end
	if layers.Buzz then
		layers.Buzz.target = if inMatch and ClientState.match("PowerOn") ~= false then 0.6 else 0
	end
	for _, layer in layers do
		local goal = layer.base * layer.target
		layer.sound.Volume += (goal - layer.sound.Volume) * math.clamp(dt * 1.5, 0, 1)
	end
	if layers.Tension then
		layers.Tension.sound.PlaybackSpeed = AudioConfig.ProceduralLayers.TensionDrone.speed * (1 + danger * 0.6)
	end
	-- heartbeat
	local now = os.clock()
	if inMatch and ClientState.isAlive() and danger > 0.3 and now >= nextHeartbeat then
		local interval = 1.15 - danger * 0.8
		nextHeartbeat = now + interval
		AudioPlayer.play("Heartbeat", nil, 0.4 + danger * 0.8)
		task.delay(0.22, function()
			AudioPlayer.play("Heartbeat", nil, 0.25 + danger * 0.5)
		end)
	end
	-- zone reverb
	local camera = workspace.CurrentCamera
	if camera then
		local zone = MapLayout.zoneAt(camera.CFrame.Position)
		local id = if zone then zone.id else "Outside"
		if id ~= currentZone then
			currentZone = id
			SoundService.AmbientReverb = if zone then zone.reverb else Enum.ReverbType.Plain
			ClientState.set("zone", zone)
		end
	end
end

local STINGERS = {
	PowerOutage = "PowerDown",
	PowerRestored = "PowerUp",
	MonsterChase = "ChaseStinger",
	Intercom = "Intercom",
	Frenzy = "MonsterScreech",
	QuotaComplete = "DayComplete",
}

function AudioController:Init() end

function AudioController:Start()
	buildLayers()
	RunService.Heartbeat:Connect(step)
	Net.listen("MatchEvent", function(name)
		local key = STINGERS[name]
		if key then
			AudioPlayer.play(key, nil, if name == "Frenzy" then 0.5 else 1)
		end
	end)
	Net.listen("Damage", function()
		AudioPlayer.play("DamageLocal")
		AudioPlayer.play("Heartbeat", nil, 1.2)
	end)
	Net.listen("PickupFx", function()
		AudioPlayer.play("PickupItem", nil, 0.5)
	end)
	Net.listen("Died", function()
		AudioPlayer.play("Death")
	end)
end

return AudioController
