--!strict
-- AudioConfig: every sound in the game is referenced by key.
--
-- IMPORTANT ABOUT AUDIO ASSETS
-- The project ships ONLY with sounds that are part of the Roblox client itself
-- (rbxasset://sounds/...). They are always available and need no permissions.
-- They are shaped into horror sounds with PlaybackSpeed and effects
-- (pitch shifting, reverb, distortion, equalizer), see AudioPlayer.
--
-- To use your own uploaded audio, put "rbxassetid://<your id>" into `id`
-- (only use audio you uploaded yourself or that is licensed for your experience).
-- Music tracks are empty by default: when a music `id` is empty the dynamic
-- music system falls back to procedural layers (drone + heartbeat + stingers).

export type SoundDef = {
	id: string,
	volume: number,
	speed: number?,
	speedVariance: number?,
	looped: boolean?,
	rollOff: number?, -- RollOffMaxDistance for 3D sounds
	rollOffMin: number?,
	effects: { string }?, -- names from AudioConfig.EffectPresets
	group: string?, -- SoundGroup: SFX (default) | Monster | Ambient | UI | Music
	layers: { string }?, -- other keys played at the same moment (one sound made of several)
}

local AudioConfig = {}

local BUILTIN = {
	Footstep = "rbxasset://sounds/action_footsteps_plastic.mp3",
	Jump = "rbxasset://sounds/action_jump.mp3",
	Land = "rbxasset://sounds/action_jump_land.mp3",
	Fall = "rbxasset://sounds/action_falling.mp3",
	GetUp = "rbxasset://sounds/action_get_up.mp3",
	Swim = "rbxasset://sounds/action_swim.mp3",
	Splash = "rbxasset://sounds/impact_water.mp3",
	Explosion = "rbxasset://sounds/impact_explosion_03.mp3",
	Groan = "rbxasset://sounds/uuhhh.mp3",
	Ping = "rbxasset://sounds/electronicpingshort.wav",
	Button = "rbxasset://sounds/button.wav",
	Click = "rbxasset://sounds/clickfast.wav",
	Swoosh = "rbxasset://sounds/swoosh.wav",
	Snap = "rbxasset://sounds/snap.wav",
	Glass = "rbxasset://sounds/glassbreak.wav",
	Splat = "rbxasset://sounds/splat.wav",
	Victory = "rbxasset://sounds/victory.wav",
}
AudioConfig.Builtin = BUILTIN

AudioConfig.EffectPresets = {
	-- Each preset: { className, properties }
	BigRoom = { className = "ReverbSoundEffect", properties = { DecayTime = 3.2, Density = 0.9, Diffusion = 0.9, DryLevel = -2, WetLevel = -6 } },
	Cavern = { className = "ReverbSoundEffect", properties = { DecayTime = 7, Density = 1, Diffusion = 1, DryLevel = -4, WetLevel = 0 } },
	Grit = { className = "DistortionSoundEffect", properties = { Level = 0.55 } },
	HeavyGrit = { className = "DistortionSoundEffect", properties = { Level = 0.85 } },
	PitchDown = { className = "PitchShiftSoundEffect", properties = { Octave = 0.6 } },
	PitchDeep = { className = "PitchShiftSoundEffect", properties = { Octave = 0.5 } },
	Muffle = { className = "EqualizerSoundEffect", properties = { HighGain = -30, MidGain = -8, LowGain = 4 } },
	Tinny = { className = "EqualizerSoundEffect", properties = { HighGain = 4, MidGain = 2, LowGain = -30 } },
	Echo = { className = "EchoSoundEffect", properties = { Delay = 0.35, Feedback = 0.45, DryLevel = 0, WetLevel = -8 } },
	Chorus = { className = "ChorusSoundEffect", properties = { Depth = 0.45, Mix = 0.6, Rate = 0.4 } },
	Tremolo = { className = "TremoloSoundEffect", properties = { Depth = 0.9, Duty = 0.5, Frequency = 6 } },
	Vibrato = { className = "TremoloSoundEffect", properties = { Depth = 0.55, Duty = 0.5, Frequency = 13 } }, -- fast, throat-like wobble
}

AudioConfig.Sounds = {
	-- UI
	UIHover = { id = BUILTIN.Click, volume = 0.12, speed = 1.6 },
	UIClick = { id = BUILTIN.Button, volume = 0.3, speed = 0.85 },
	UIOpen = { id = BUILTIN.Swoosh, volume = 0.25, speed = 0.7 },
	UIClose = { id = BUILTIN.Swoosh, volume = 0.2, speed = 0.55 },
	UIError = { id = BUILTIN.Ping, volume = 0.3, speed = 0.45, effects = { "Grit" } },
	Countdown = { id = BUILTIN.Ping, volume = 0.35, speed = 0.8 },
	CountdownGo = { id = BUILTIN.Ping, volume = 0.45, speed = 0.5, effects = { "BigRoom" } },

	-- Player
	Footstep = { id = BUILTIN.Footstep, volume = 0.35, speedVariance = 0.08, rollOff = 70 },
	PickupItem = { id = BUILTIN.Snap, volume = 0.5, speed = 1.3, speedVariance = 0.1, rollOff = 40 },
	DropItem = { id = BUILTIN.Land, volume = 1, speed = 1.4, speedVariance = 0.15, rollOff = 120, effects = { "BigRoom" } },
	CartLoad = { id = BUILTIN.Land, volume = 0.6, speed = 1.8, rollOff = 50 },
	CartRoll = { id = BUILTIN.Swim, volume = 0.35, speed = 2.2, looped = true, rollOff = 80, effects = { "Tinny" } },
	NoiseBomb = { id = BUILTIN.Ping, volume = 1.3, speed = 1.9, speedVariance = 0.05, rollOff = 220, rollOffMin = 12, effects = { "Tinny", "BigRoom" } },
	CartBump = { id = BUILTIN.Land, volume = 1.2, speed = 0.7, speedVariance = 0.12, rollOff = 160, effects = { "BigRoom" } },
	DoorOpen = { id = BUILTIN.GetUp, volume = 0.8, speed = 0.55, rollOff = 90, effects = { "BigRoom" } },
	DoorClose = { id = BUILTIN.Land, volume = 0.8, speed = 0.6, rollOff = 90 },
	HideEnter = { id = BUILTIN.GetUp, volume = 0.5, speed = 0.8, rollOff = 50 },
	FlashlightClick = { id = BUILTIN.Click, volume = 0.5, speed = 0.7, rollOff = 30 },
	Damage = { id = BUILTIN.Groan, volume = 1, speed = 1.05, rollOff = 140 },
	DamageLocal = { id = BUILTIN.Explosion, volume = 0.55, speed = 0.35, effects = { "Muffle" } },
	Heartbeat = { id = BUILTIN.Land, volume = 0.8, speed = 0.35, effects = { "Muffle" } },
	Breath = { id = BUILTIN.Swoosh, volume = 0.18, speed = 0.3, effects = { "Muffle" } },
	BatteryPickup = { id = BUILTIN.Ping, volume = 0.35, speed = 1.5, rollOff = 40 },
	Scan = { id = BUILTIN.Ping, volume = 0.55, speed = 1.9, speedVariance = 0.03, rollOff = 90, effects = { "Tinny" } },
	ClockOut = { id = BUILTIN.Ping, volume = 0.7, speed = 0.9, rollOff = 80, effects = { "BigRoom" } },
	Glass = { id = BUILTIN.Glass, volume = 0.9, speed = 1.2, speedVariance = 0.1, rollOff = 120 },
	CanCrash = { id = BUILTIN.Explosion, volume = 0.6, speed = 2.2, rollOff = 200, effects = { "BigRoom", "Tinny" } },
	Puddle = { id = BUILTIN.Splash, volume = 0.4, speed = 1.6, rollOff = 50 },

	-- Monster (3D, attached to the creature)
	-- a heavy machine footfall: low thud + a metal clank layered on top
	MonsterStep = { id = BUILTIN.Land, volume = 1.4, speed = 0.45, speedVariance = 0.08, rollOff = 130, rollOffMin = 12, effects = { "PitchDeep" }, group = "Monster", layers = { "MonsterStepClank" } },
	MonsterStepClank = { id = BUILTIN.Snap, volume = 0.8, speed = 0.4, speedVariance = 0.12, rollOff = 110, rollOffMin = 10, effects = { "Tinny", "Echo" }, group = "Monster" },
	MonsterClick = { id = BUILTIN.Snap, volume = 1.4, speed = 0.55, speedVariance = 0.2, rollOff = 150, rollOffMin = 10, effects = { "Echo" }, group = "Monster", layers = { "MonsterServo" } },
	-- servo whine of the neck turning toward a sound
	MonsterServo = { id = BUILTIN.Ping, volume = 0.35, speed = 0.3, speedVariance = 0.06, rollOff = 70, rollOffMin = 8, effects = { "Grit", "Tremolo" }, group = "Monster" },
	MonsterGrowl = { id = BUILTIN.Groan, volume = 1.6, speed = 0.32, speedVariance = 0.05, rollOff = 170, rollOffMin = 12, effects = { "HeavyGrit", "Cavern" }, group = "Monster" },
	-- the scream: a high, torn shriek (several layers played together - see `layers`)
	MonsterScreech = { id = BUILTIN.Groan, volume = 2.4, speed = 1.65, rollOff = 360, rollOffMin = 24, effects = { "Grit", "Vibrato", "BigRoom" }, group = "Monster", layers = { "ScreechTear", "ScreechThroat" } },
	ScreechTear = { id = BUILTIN.Glass, volume = 1.3, speed = 0.5, rollOff = 360, rollOffMin = 24, effects = { "Grit", "Echo" }, group = "Monster" },
	ScreechThroat = { id = BUILTIN.Groan, volume = 1.5, speed = 1.2, rollOff = 300, rollOffMin = 20, effects = { "HeavyGrit", "Chorus" }, group = "Monster" },
	JumpscareHit = { id = BUILTIN.Explosion, volume = 1.4, speed = 0.9, effects = { "Grit" } },
	MonsterAttack = { id = BUILTIN.Explosion, volume = 1.6, speed = 0.55, rollOff = 120, effects = { "Grit" }, group = "Monster" },
	MonsterSniff = { id = BUILTIN.Swoosh, volume = 1.2, speed = 0.4, rollOff = 80, rollOffMin = 8, effects = { "Grit" }, group = "Monster" },
	MonsterBreath = { id = BUILTIN.Swim, volume = 0.9, speed = 0.35, looped = true, rollOff = 60, rollOffMin = 6, effects = { "PitchDeep", "Grit" }, group = "Monster" },

	-- World / events
	-- spatial ambience sources (AmbienceController plays the nearest few)
	FridgeHum = { id = BUILTIN.Swim, volume = 0.35, speed = 0.22, looped = true, rollOff = 30, rollOffMin = 4, effects = { "PitchDeep", "Muffle" }, group = "Ambient" },
	VentHum = { id = BUILTIN.Splash, volume = 0.25, speed = 0.14, looped = true, rollOff = 45, rollOffMin = 6, effects = { "Muffle", "BigRoom" }, group = "Ambient" },
	ElectricHum = { id = BUILTIN.Swim, volume = 0.3, speed = 3.6, looped = true, rollOff = 40, rollOffMin = 4, effects = { "Tinny", "Tremolo" }, group = "Ambient" },
	ServerFans = { id = BUILTIN.Swim, volume = 0.35, speed = 1.8, looped = true, rollOff = 40, rollOffMin = 6, effects = { "Muffle" }, group = "Ambient" },
	Machinery = { id = BUILTIN.Fall, volume = 0.35, speed = 0.3, looped = true, rollOff = 70, rollOffMin = 8, effects = { "PitchDeep", "Grit", "Muffle" }, group = "Ambient" },
	WarehouseWind = { id = BUILTIN.Fall, volume = 0.3, speed = 0.15, looped = true, rollOff = 120, rollOffMin = 20, effects = { "PitchDeep", "Cavern", "Muffle" }, group = "Ambient" },
	Rain = { id = BUILTIN.Splash, volume = 1, speed = 0.35, looped = true, effects = { "Muffle", "Chorus" }, group = "Ambient" },
	Thunder = { id = BUILTIN.Explosion, volume = 1, speed = 0.2, speedVariance = 0.04, effects = { "Cavern", "Muffle" }, group = "Ambient" },
	DistantClank = { id = BUILTIN.Land, volume = 0.5, speed = 0.4, speedVariance = 0.1, rollOff = 160, rollOffMin = 20, effects = { "Cavern", "Muffle" }, group = "Ambient" },
	LightBuzz = { id = BUILTIN.Swim, volume = 0.15, speed = 4, looped = true, rollOff = 35, effects = { "Tinny", "Tremolo" }, group = "Ambient" },
	PAJingle = { id = BUILTIN.Victory, volume = 0.45, speed = 0.55, looped = true, effects = { "Tinny", "Chorus", "BigRoom" }, group = "Ambient" },
	PhantomSteps = { id = BUILTIN.Footstep, volume = 0.7, speed = 0.8, rollOff = 90, effects = { "Muffle", "BigRoom" }, group = "Ambient" },
	PhantomKnock = { id = BUILTIN.Land, volume = 1, speed = 0.5, rollOff = 90, effects = { "Muffle", "Echo" }, group = "Ambient" },
	AnomalySting = { id = BUILTIN.Groan, volume = 0.35, speed = 0.25, effects = { "Cavern", "Muffle" }, group = "Ambient" },
	PowerDown = { id = BUILTIN.Explosion, volume = 0.9, speed = 0.25, effects = { "Cavern" } },
	PowerUp = { id = BUILTIN.Ping, volume = 0.7, speed = 0.35, effects = { "Cavern" } },
	Alarm = { id = BUILTIN.Ping, volume = 1.4, speed = 1.1, looped = true, rollOff = 400, rollOffMin = 40, effects = { "Tremolo", "BigRoom" } },
	StorageBang = { id = BUILTIN.Explosion, volume = 1.3, speed = 0.5, rollOff = 350, rollOffMin = 30, effects = { "Cavern" } },
	ShutterClose = { id = BUILTIN.Fall, volume = 1.2, speed = 0.4, rollOff = 220, effects = { "HeavyGrit", "BigRoom" } },
	Intercom = { id = BUILTIN.Ping, volume = 0.8, speed = 0.62, effects = { "Tinny", "BigRoom" } },

	-- Stingers / results
	DayComplete = { id = BUILTIN.Victory, volume = 0.6, speed = 0.8, effects = { "BigRoom" } },
	Victory = { id = BUILTIN.Victory, volume = 0.8, speed = 1, effects = { "BigRoom" } },
	Defeat = { id = BUILTIN.Groan, volume = 0.9, speed = 0.4, effects = { "Cavern", "Grit" } },
	ChaseStinger = { id = BUILTIN.Explosion, volume = 0.7, speed = 0.4, effects = { "Cavern" } },
	Death = { id = BUILTIN.Groan, volume = 1, speed = 0.6, effects = { "Cavern" } },
} :: { [string]: SoundDef }

-- Optional uploaded music. Leave id empty to use procedural layers.
-- One (optional) uploaded track per music state. While an id is empty the
-- procedural layers below carry that state (AudioController.MusicMix).
AudioConfig.Music = {
	Lobby = { id = "", volume = 0.35 },
	Shop = { id = "", volume = 0.35 },
	Preparation = { id = "", volume = 0.3 },
	Shopping = { id = "", volume = 0.3 },
	Suspense = { id = "", volume = 0.35 },
	MonsterNearby = { id = "", volume = 0.4 },
	Chase = { id = "", volume = 0.45 },
	Escape = { id = "", volume = 0.45 },
	Results = { id = "", volume = 0.35 },
}

-- Procedural music layers built from built-in sounds (looped + heavily processed)
AudioConfig.ProceduralLayers = {
	LobbyDrone = { id = BUILTIN.Swim, volume = 0.16, speed = 0.25, looped = true, effects = { "Muffle", "Cavern", "Chorus" } },
	StoreHum = { id = BUILTIN.Swim, volume = 0.22, speed = 0.12, looped = true, effects = { "PitchDeep", "Muffle", "Cavern" } },
	TensionDrone = { id = BUILTIN.Splash, volume = 0.0, speed = 0.08, looped = true, effects = { "PitchDeep", "Cavern", "Tremolo" } },
	ChaseNoise = { id = BUILTIN.Fall, volume = 0.0, speed = 0.45, looped = true, effects = { "HeavyGrit", "Cavern" } },
	-- zone ambience (crossfaded by the area the camera is in)
	ZoneHall = { id = BUILTIN.Swim, volume = 0.12, speed = 3.2, looped = true, effects = { "Tinny", "Tremolo", "BigRoom" } }, -- fluorescent buzz
	ZoneCold = { id = BUILTIN.Swim, volume = 0.3, speed = 0.18, looped = true, effects = { "PitchDeep", "Muffle", "Tremolo" } }, -- compressor hum
	ZoneWarehouse = { id = BUILTIN.Fall, volume = 0.22, speed = 0.12, looped = true, effects = { "PitchDeep", "Cavern", "Muffle" } }, -- vents / wind
	ZoneCorridor = { id = BUILTIN.Splash, volume = 0.16, speed = 0.1, looped = true, effects = { "PitchDeep", "Muffle", "Echo" } }, -- pipes
	ZoneSmall = { id = BUILTIN.Splash, volume = 0.1, speed = 0.6, looped = true, effects = { "Muffle", "Echo" } }, -- dripping
}

return AudioConfig
