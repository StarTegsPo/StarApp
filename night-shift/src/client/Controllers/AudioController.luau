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
local S: any
local Players = game:GetService("Players")
local player = Players.LocalPlayer

local ZONE_LAYERS = { Hall = "ZoneHall", Cold = "ZoneCold", Warehouse = "ZoneWarehouse", Corridor = "ZoneCorridor", Small = "ZoneSmall" }
local muffles: { EqualizerSoundEffect } = {}
local paSound: Sound? = nil
local lastCaption: { [string]: number } = {}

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
	for ambience, key in ZONE_LAYERS do
		local def = (AudioConfig.ProceduralLayers :: any)[key]
		local layer = makeLayer(key, def, false)
		if layer then
			layer.sound.SoundGroup = AudioPlayer.Groups.Ambient
			layers["Zone" .. ambience] = layer
		end
	end
	-- "inside the locker": muffle world + monster sounds (EQ on the SoundGroups)
	for _, group in { AudioPlayer.Groups.SFX, AudioPlayer.Groups.Monster, AudioPlayer.Groups.Ambient } do
		local eq = Instance.new("EqualizerSoundEffect")
		eq.Name = "HideMuffle"
		eq.HighGain = 0
		eq.MidGain = 0
		eq.LowGain = 0
		eq.Enabled = false
		eq.Parent = group
		table.insert(muffles, eq)
	end
end

----------------------------------------------------------------------
-- captions (accessibility): important sounds with a direction
----------------------------------------------------------------------
local function directionTo(position: Vector3): string
	local camera = workspace.CurrentCamera
	if not camera then
		return ""
	end
	local rel = camera.CFrame:PointToObjectSpace(position)
	local distance = rel.Magnitude
	local where
	if math.abs(rel.X) > math.abs(rel.Z) then
		where = if rel.X > 0 then "right" else "left"
	else
		where = if rel.Z > 0 then "behind you" else "ahead"
	end
	local near = if distance < 30 then "close, " elseif distance > 110 then "far, " else ""
	return near .. where
end

function AudioController:Caption(key: string, text: string, position: Vector3?, cooldown: number?)
	local settings = ClientState.get("settings")
	if not settings or not settings.captions then
		return
	end
	local now = os.clock()
	if lastCaption[key] and now - lastCaption[key] < (cooldown or 3) then
		return
	end
	lastCaption[key] = now
	local line = if position then string.format("[%s - %s]", text, directionTo(position)) else "[" .. text .. "]"
	if S and S.UIController then
		S.UIController.HUD.caption(line)
	end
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
	LOSING_TARGET = 0.25,
	GRAB = 0.6,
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
	local camera = workspace.CurrentCamera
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
	-- music follows the shift: calm while shopping, a slow build in Tension,
	-- the hunt layer after the blackout, danger on top of everything
	local stageName = ClientState.match("Stage") or ""
	local stageFloor = if stageName == "Tension" then 0.35 elseif stageName == "Hunt" or stageName == "Escape" then 0.55 else 0
	if layers.Tension then
		layers.Tension.target = if inMatch then math.clamp(math.max(stageFloor, danger * 1.6), 0, 1) else 0
	end
	if layers.Chase then
		layers.Chase.target = if inMatch and (state == "CHASE" or state == "ATTACK") then math.clamp(danger * 2, 0.2, 1) else 0
	end
	if layers.Buzz then
		layers.Buzz.target = if inMatch and ClientState.match("PowerOn") ~= false then 0.6 else 0
	end
	local zone = ClientState.get("zone")
	for ambience in ZONE_LAYERS do
		local layer = layers["Zone" .. ambience]
		if layer then
			layer.target = if inMatch and zone and zone.ambience == ambience then 1 else 0
		end
	end
	-- hidden: world sounds are muffled (and your own heartbeat is louder)
	local hidden = player:GetAttribute("Hidden") == true
	for _, eq in muffles do
		eq.Enabled = hidden
		if hidden then
			eq.HighGain = -28
			eq.MidGain = -9
			eq.LowGain = 3
		end
	end
	-- captions for the creature's presence
	if inMatch and state ~= "" then
		local monster = findMonster()
		local root = monster and monster:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			local distance = (root.Position - (if camera then camera.CFrame.Position else root.Position)).Magnitude
			if state == "CHASE" and distance < 160 then
				AudioController:Caption("chase", "Screeching, running toward a sound", root.Position, 4)
			elseif distance < 45 then
				AudioController:Caption("click", "Clicking nearby", root.Position, 5)
			elseif distance < 90 then
				AudioController:Caption("steps", "Heavy footsteps", root.Position, 8)
			end
		end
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

function AudioController:Init(services)
	S = services
end

function AudioController:Start()
	buildLayers()
	RunService.Heartbeat:Connect(step)
	Net.listen("MatchEvent", function(name, data)
		local key = STINGERS[name]
		if key then
			AudioPlayer.play(key, nil, if name == "Frenzy" then 0.5 else 1)
		end
		if name == "PAMusic" then
			if paSound then
				paSound:Destroy()
			end
			paSound = AudioPlayer.create("PAJingle", nil, AudioPlayer.Groups.Ambient)
			if paSound then
				paSound:Play()
				local thisSound = paSound
				task.delay(if type(data) == "table" and data.duration then data.duration else 20, function()
					if thisSound.Parent then
						thisSound:Destroy()
					end
				end)
			end
			self:Caption("pa", "Store PA plays a warped jingle", nil, 1)
		elseif name == "Phantom" and type(data) == "table" and typeof(data.position) == "Vector3" then
			-- atmosphere only: the creature cannot hear these
			local soundKey = if data.kind == "knock" then "PhantomKnock" else "PhantomSteps"
			for i = 0, (if data.kind == "knock" then 2 else 0) do
				task.delay(i * 0.45, function()
					AudioPlayer.playAt(soundKey, data.position + Vector3.new(0, 3, 0))
				end)
			end
			self:Caption("phantom", if data.kind == "knock" then "Knocking" else "Footsteps", data.position, 2)
		elseif name == "Anomaly" then
			AudioPlayer.play("AnomalySting", nil, 0.8)
		elseif name == "Restless" then
			self:Caption("restless", "It sounds restless", nil, 1)
		elseif name == "StorageNoise" and type(data) == "table" and typeof(data.position) == "Vector3" then
			self:Caption("storage", "Crash in the warehouse", data.position, 1)
		elseif name == "Alarm" then
			self:Caption("alarm", "Alarm blaring", nil, 1)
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
