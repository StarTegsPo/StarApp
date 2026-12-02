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
local trackLayers: { [string]: Layer } = {} -- uploaded per-state music (AudioConfig.Music)
local musicState = "Lobby"

-- MUSIC STATE MACHINE (pure, unit-tested): one state at a time, decided from
-- the match stage, the creature's state and how close it is.
function AudioController.MusicState(ctx: { inMatch: boolean, results: boolean, stage: string, danger: number, monsterState: string, shop: boolean? }): string
	if ctx.results then
		return "Results"
	elseif not ctx.inMatch then
		return if ctx.shop then "Shop" else "Lobby"
	elseif (ctx.monsterState == "CHASE" or ctx.monsterState == "ATTACK" or ctx.monsterState == "GRAB") and ctx.danger > 0.15 then
		return "Chase"
	elseif ctx.stage == "Escape" then
		return "Escape"
	elseif ctx.danger > 0.45 then
		return "MonsterNearby"
	elseif ctx.stage == "Tension" or ctx.stage == "Hunt" or ctx.danger > 0.2 then
		return "Suspense"
	elseif ctx.stage == "Preparation" then
		return "Preparation"
	end
	return "Shopping"
end

-- procedural bed mix per state (0..1 of each layer's base volume); quiet
-- enough that footsteps and the creature stay audible
AudioController.MusicMix = {
	Lobby = { Lobby = 1 },
	Shop = { Lobby = 0.3 },
	Results = { Lobby = 0.6 },
	Preparation = { Ambient = 0.7 },
	Shopping = { Ambient = 1 },
	Suspense = { Ambient = 0.6, Tension = 0.55 },
	MonsterNearby = { Ambient = 0.3, Tension = 1 },
	Chase = { Tension = 0.45, Chase = 1 },
	Escape = { Tension = 0.7, Chase = 0.45 },
}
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
	-- procedural beds (always available) ...
	layers.Lobby = makeLayer("Lobby", procedural.LobbyDrone, true) :: Layer
	layers.Ambient = makeLayer("Ambient", procedural.StoreHum, true) :: Layer
	layers.Tension = makeLayer("Tension", { id = procedural.TensionDrone.id, volume = 0.4, speed = procedural.TensionDrone.speed, effects = procedural.TensionDrone.effects }, true) :: Layer
	layers.Chase = makeLayer("Chase", { id = procedural.ChaseNoise.id, volume = 0.35, speed = procedural.ChaseNoise.speed, effects = procedural.ChaseNoise.effects }, true) :: Layer
	-- ... plus one uploaded track per music state, when an id is configured
	for stateName, def in music do
		if def.id ~= "" then
			local layer = makeLayer("Track_" .. stateName, { id = def.id, volume = def.volume }, true)
			if layer then
				trackLayers[stateName] = layer
			end
		end
	end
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
	SUSPICIOUS = 0.1,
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

local cartAcc = 0
local breathAcc = 0
local rollSounds: { [BasePart]: Sound } = {}
local function updateCartRolling()
	local carts = workspace:FindFirstChild("Carts")
	local seen = {}
	if carts then
		for _, cart in carts:GetChildren() do
			local base = cart:IsA("Model") and (cart.PrimaryPart or cart:FindFirstChild("Base")) :: BasePart?
			if base then
				seen[base] = true
				local sound = rollSounds[base]
				if not sound then
					sound = AudioPlayer.create("CartRoll", base)
					if sound then
						sound.Volume = 0
						sound:Play()
						rollSounds[base] = sound
					end
				end
				if sound then
					local v = base.AssemblyLinearVelocity
					local speed = Vector3.new(v.X, 0, v.Z).Magnitude
					local def = AudioConfig.Sounds.CartRoll
					local goal = if speed > 1.5 then def.volume * math.clamp(speed / 18, 0.15, 1.2) else 0
					sound.Volume += (goal - sound.Volume) * 0.35
					sound.PlaybackSpeed = def.speed * (0.85 + math.clamp(speed / 22, 0, 0.4))
				end
			end
		end
	end
	for base, sound in rollSounds do
		if not seen[base] or not base.Parent then
			sound:Destroy()
			rollSounds[base] = nil
		end
	end
end

local function step(dt: number)
	local camera = workspace.CurrentCamera
	local rawDanger, state = computeDanger()
	danger += (rawDanger - danger) * math.clamp(dt * 2.5, 0, 1)
	ClientState.setQuiet("danger", danger)
	local inMatch = ClientState.inMatch()
	local menuOrLobby = not inMatch
	local _ = menuOrLobby
	musicState = AudioController.MusicState({
		inMatch = inMatch,
		results = S ~= nil and S.UIController ~= nil and S.UIController:IsResultsVisible(),
		shop = S ~= nil and S.UIController ~= nil and S.UIController:IsShopVisible(),
		stage = ClientState.match("Stage") or "",
		danger = danger,
		monsterState = state,
	})
	-- SILENT NIGHT condition: no soundtrack during the shift
	if inMatch and ClientState.match("NoMusic") == true then
		musicState = "Silence"
	end
	ClientState.setQuiet("musicState", musicState)
	-- an uploaded track for this state replaces the procedural beds (which
	-- drop to a quiet bed under it); every other track fades out
	local track = trackLayers[musicState]
	for name, layer in trackLayers do
		layer.target = if name == musicState then 1 else 0
	end
	local mix = AudioController.MusicMix[musicState] or {}
	for _, name in { "Lobby", "Ambient", "Tension", "Chase" } do
		local layer = layers[name]
		if layer then
			layer.target = (mix[name] or 0) * (if track then 0.25 else 1)
		end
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
	-- smooth crossfades (no cuts); one Sound per layer, never restarted
	for _, group in { layers, trackLayers } do
		for _, layer in group do
			local goal = layer.base * layer.target
			layer.sound.Volume += (goal - layer.sound.Volume) * math.clamp(dt * 1.2, 0, 1)
		end
	end
	if layers.Tension then
		layers.Tension.sound.PlaybackSpeed = AudioConfig.ProceduralLayers.TensionDrone.speed * (1 + danger * 0.6)
	end
	-- heartbeat
	local now = os.clock()
	-- the heartbeat follows FEAR (FearController): proximity, darkness, chase...
	local fear = math.max(danger, ClientState.get("fear") or 0)
	if inMatch and ClientState.isAlive() and fear > 0.3 and now >= nextHeartbeat then
		local interval = 1.15 - fear * 0.8
		nextHeartbeat = now + interval
		AudioPlayer.play("Heartbeat", nil, 0.4 + fear * 0.8)
		task.delay(0.22, function()
			AudioPlayer.play("Heartbeat", nil, 0.25 + fear * 0.5)
		end)
	end
	-- fatigue: your own heavy breathing (only you hear it - client side)
	breathAcc += dt
	local fatigue = (player:GetAttribute("Fatigue") :: number?) or 0
	if inMatch and ClientState.isAlive() and fatigue > 0.4 and breathAcc >= 2.6 - fatigue then
		breathAcc = 0
		AudioPlayer.play("Breath", nil, 0.5 + fatigue)
	end
	-- cart wheels: every cart rolls audibly with its speed (pure sound - the
	-- creature only hears crashes, see NoiseConfig.Impulses.CartRolling)
	cartAcc += dt
	if cartAcc >= 0.1 then
		cartAcc = 0
		updateCartRolling()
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
