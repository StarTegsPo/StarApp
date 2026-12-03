--!strict
-- AudioAssetManifest: the list of custom audio the game is DESIGNED for.
--
-- The game ships playable with Roblox's built-in client sounds (rbxasset://)
-- shaped by effects (see AudioConfig). This manifest documents, for every key,
-- what a proper custom asset should be, so a sound designer can replace the
-- placeholders one by one. It contains NO asset ids: ids are only ever added
-- to AudioConfig by the owner, for audio they uploaded or licensed themselves.
--
--   kind     : "sfx" | "loop" | "music" | "ui"
--   purpose  : what the player must understand from the sound
--   spec     : length / character / mix notes
--   priority : 1 = gameplay-critical (players read the game from it)
--              2 = atmosphere, 3 = polish
--   where    : the script(s) that play it

local AudioConfig = require(script.Parent.AudioConfig)

export type Entry = { kind: string, purpose: string, spec: string, priority: number, where: string }

local M: { [string]: Entry } = {
	-- UI
	UIHover = { kind = "ui", purpose = "hover feedback", spec = "<0.1 s soft tick", priority = 3, where = "UI/Components" },
	UIClick = { kind = "ui", purpose = "button press", spec = "<0.15 s muted click", priority = 3, where = "UI/Components" },
	UIOpen = { kind = "ui", purpose = "panel opens", spec = "0.2 s low whoosh", priority = 3, where = "UI/Components" },
	UIClose = { kind = "ui", purpose = "panel closes", spec = "0.2 s reverse whoosh", priority = 3, where = "reserved (currently unused)" },
	UIError = { kind = "ui", purpose = "action refused", spec = "0.3 s dull buzz", priority = 3, where = "UIController" },
	Countdown = { kind = "ui", purpose = "lobby countdown tick", spec = "0.2 s beep", priority = 3, where = "LobbyUI" },
	CountdownGo = { kind = "ui", purpose = "shift starts", spec = "0.6 s low reverberant tone", priority = 3, where = "LobbyUI" },
	-- player / items
	Footstep = { kind = "sfx", purpose = "your own / teammates' steps on tile (the creature hears these)", spec = "6+ variations, 0.2 s, tile floor", priority = 1, where = "RbxCharacterSounds (client_override)" },
	PickupItem = { kind = "sfx", purpose = "product picked up", spec = "0.2 s packaging rustle", priority = 2, where = "ProductManager" },
	DropItem = { kind = "sfx", purpose = "product dropped = LOUD noise event", spec = "0.5 s clatter, 3 variations", priority = 1, where = "ProductManager" },
	CartLoad = { kind = "sfx", purpose = "product put in the cart", spec = "0.3 s wire basket clink", priority = 2, where = "CartManager" },
	CartRoll = { kind = "loop", purpose = "cart wheels rolling (client loop, volume follows speed). The SOUND is for players; the creature hears rolling through NoiseConfig.Impulses.CartRolling (quiet, scaled by speed and load) and crashes through CartBump", spec = "seamless 2-4 s loop, squeaky wheels", priority = 1, where = "AudioController" },
	NoiseBomb = { kind = "sfx", purpose = "noise bomb rattle (shift tool) = real sound event", spec = "1 s wind-up alarm bell rattle in a tin can", priority = 2, where = "ItemService" },
	CartBump = { kind = "sfx", purpose = "cart hits a shelf = noise event", spec = "0.5 s metal crash, 3 variations", priority = 1, where = "CartManager" },
	DoorOpen = { kind = "sfx", purpose = "staff door opens", spec = "0.8 s heavy hinge", priority = 2, where = "HazardManager" },
	DoorClose = { kind = "sfx", purpose = "staff door closes", spec = "0.5 s thud", priority = 2, where = "HazardManager" },
	HideEnter = { kind = "sfx", purpose = "entering a hiding spot", spec = "0.5 s cloth / locker creak", priority = 2, where = "HidingManager" },
	FlashlightClick = { kind = "sfx", purpose = "flashlight toggle", spec = "0.1 s plastic click", priority = 3, where = "FlashlightManager" },
	Damage = { kind = "sfx", purpose = "a crew member was hit (3D, heard by others)", spec = "0.6 s pained grunt", priority = 1, where = "HealthManager" },
	DamageLocal = { kind = "sfx", purpose = "YOU were hit", spec = "0.8 s muffled impact + ringing", priority = 1, where = "AudioController" },
	Heartbeat = { kind = "sfx", purpose = "danger proximity (rate rises as it gets closer)", spec = "single beat, 0.4 s, dry low end", priority = 1, where = "AudioController" },
	Breath = { kind = "sfx", purpose = "holding breath / exhaustion", spec = "1 s inhale and exhale variants", priority = 2, where = "HidingManager" },
	BatteryPickup = { kind = "sfx", purpose = "battery collected", spec = "0.2 s click + chirp", priority = 3, where = "FlashlightManager" },
	Scan = { kind = "sfx", purpose = "register scan beep (also a noise event)", spec = "0.15 s retail scanner beep", priority = 2, where = "CartManager" },
	ClockOut = { kind = "sfx", purpose = "evacuation complete", spec = "0.6 s time clock punch", priority = 2, where = "RoundManager" },
	Glass = { kind = "sfx", purpose = "broken glass stepped on = noise", spec = "0.4 s crunch, 3 variations", priority = 1, where = "HazardManager" },
	CanCrash = { kind = "sfx", purpose = "can display knocked over = very loud noise", spec = "1.2 s cascading tins", priority = 1, where = "HazardManager" },
	Puddle = { kind = "sfx", purpose = "splash = noise", spec = "0.3 s splash", priority = 2, where = "HazardManager" },
	-- the creature (the most important set: it is blind, the players read it by ear)
	MonsterStep = { kind = "sfx", purpose = "where it is and how fast it moves", spec = "heavy METAL machine footfall: low thud + steel scrape, 4 variations, separate walk / run weights", priority = 1, where = "MonsterAI (one per footfall, MonsterConfig.Gait)" },
	MonsterStepClank = { kind = "sfx", purpose = "metal rattle after each footfall (layer of MonsterStep)", spec = "0.3 s steel clank / chain rattle, 3 variations", priority = 2, where = "AudioConfig layer" },
	MonsterServo = { kind = "sfx", purpose = "the neck servos when the head snaps toward a sound (layer of MonsterClick)", spec = "0.4 s servo whine + joint creak", priority = 2, where = "AudioConfig layer" },
	MonsterClick = { kind = "sfx", purpose = "WARNING: it is listening (freeze!)", spec = "0.3 s echolocation click series", priority = 1, where = "MonsterAI (Signals.LISTENING)" },
	MonsterGrowl = { kind = "sfx", purpose = "WARNING: it heard you and is coming to check", spec = "1.5 s low growl, rising", priority = 1, where = "MonsterAI (Signals.INVESTIGATE)" },
	MonsterScreech = { kind = "sfx", purpose = "WARNING: it found you - chase started (also the death screamer)", spec = "1.5-2 s piercing high scream, audible across the store; the built-in placeholder is 3 layered processed sounds", priority = 1, where = "MonsterAI (Signals.CHASE)" },
	ScreechTear = { kind = "sfx", purpose = "high tearing layer of the scream", spec = "layer of MonsterScreech; drop it once a real scream is uploaded", priority = 3, where = "AudioPlayer (layer of MonsterScreech)" },
	ScreechThroat = { kind = "sfx", purpose = "throat layer of the scream", spec = "layer of MonsterScreech; drop it once a real scream is uploaded", priority = 3, where = "AudioPlayer (layer of MonsterScreech)" },
	JumpscareHit = { kind = "sfx", purpose = "impact under the death screamer", spec = "0.5 s loud distorted hit", priority = 2, where = "DeathController.jumpscare" },
	MonsterAttack = { kind = "sfx", purpose = "attack wind-up (last chance to dodge)", spec = "0.6 s inhale + snarl, ends on the hit", priority = 1, where = "MonsterAI.startAttack" },
	MonsterSniff = { kind = "sfx", purpose = "it is searching nearby", spec = "1 s wet sniffing", priority = 1, where = "MonsterAI (Signals.SEARCHING)" },
	MonsterBreath = { kind = "loop", purpose = "proximity tell when it is very close", spec = "seamless 3 s ragged breathing loop", priority = 1, where = "MonsterAI" },
	-- world / events
	FridgeHum = { kind = "loop", purpose = "refrigeration hum near fridges / freezers", spec = "seamless 4-8 s compressor loop, low", priority = 2, where = "AmbienceController" },
	VentHum = { kind = "loop", purpose = "air vents in the ceiling", spec = "seamless 6 s air-flow loop", priority = 3, where = "AmbienceController" },
	ElectricHum = { kind = "loop", purpose = "electrical room / ovens: mains hum", spec = "seamless 3 s 50-60 Hz hum with crackle", priority = 2, where = "AmbienceController" },
	ServerFans = { kind = "loop", purpose = "server room fans", spec = "seamless 5 s fan whir", priority = 3, where = "AmbienceController" },
	Machinery = { kind = "loop", purpose = "generators / compactor", spec = "seamless 6 s low machine rumble", priority = 3, where = "AmbienceController" },
	WarehouseWind = { kind = "loop", purpose = "big empty warehouse air", spec = "seamless 10 s low wind / roof creaks", priority = 3, where = "AmbienceController" },
	Rain = { kind = "loop", purpose = "rain outside / drumming on the roof", spec = "seamless 20-30 s steady rain loop", priority = 2, where = "WeatherController" },
	Thunder = { kind = "sfx", purpose = "distant thunder (with a lightning flash)", spec = "4-6 s far rolling thunder, 3 variations", priority = 3, where = "WeatherController" },
	DistantClank = { kind = "sfx", purpose = "random distant mechanical noise (atmosphere only)", spec = "1-2 s far metal clank with tail, 4 variations", priority = 3, where = "AmbienceController" },
	LightBuzz = { kind = "loop", purpose = "fluorescent tube hum", spec = "seamless loop, 120 Hz hum", priority = 2, where = "AudioController" },
	PAJingle = { kind = "loop", purpose = "store PA jingle during calm shopping", spec = "original 15-30 s chime melody, low-fi", priority = 2, where = "EventManager" },
	PhantomSteps = { kind = "sfx", purpose = "tension-phase scare (no gameplay meaning)", spec = "distant footsteps, 2 s", priority = 2, where = "AudioController (EventManager.StartTensionCues)" },
	PhantomKnock = { kind = "sfx", purpose = "tension-phase scare", spec = "3 knocks behind a wall", priority = 2, where = "AudioController" },
	AnomalySting = { kind = "sfx", purpose = "something is wrong", spec = "2 s dissonant swell", priority = 2, where = "AudioController" },
	PowerDown = { kind = "sfx", purpose = "BLACKOUT: the hunt begins", spec = "2 s electrical wind-down + breaker clunk", priority = 1, where = "AudioController (EventManager.Blackout)" },
	PowerUp = { kind = "sfx", purpose = "power restored (Endless mode)", spec = "1.5 s hum rising", priority = 2, where = "EventManager.RestorePower" },
	Alarm = { kind = "loop", purpose = "alarm = huge noise that attracts it", spec = "seamless 2 s store alarm loop", priority = 1, where = "EventManager / AudioController" },
	StorageBang = { kind = "sfx", purpose = "loud bang from the back rooms", spec = "1 s metal slam with tail", priority = 2, where = "EventManager" },
	ShutterClose = { kind = "sfx", purpose = "shutter rolls down (route closed)", spec = "2 s rolling metal shutter", priority = 2, where = "HazardManager" },
	Intercom = { kind = "sfx", purpose = "intercom chime before an announcement", spec = "0.8 s two-tone chime", priority = 2, where = "EventManager / AudioController" },
	-- results
	DayComplete = { kind = "music", purpose = "shift survived", spec = "3 s relief sting", priority = 3, where = "ResultsUI" },
	Victory = { kind = "music", purpose = "chapter cleared", spec = "5 s resolve sting", priority = 3, where = "ResultsUI" },
	Defeat = { kind = "music", purpose = "the crew fell", spec = "4 s low drone sting", priority = 3, where = "ResultsUI" },
	ChaseStinger = { kind = "music", purpose = "chase start hit", spec = "1 s orchestral/industrial hit", priority = 2, where = "AudioController" },
	Death = { kind = "sfx", purpose = "your death scene", spec = "2 s impact + tail", priority = 2, where = "AudioController" },
}

-- music tracks (AudioConfig.Music) - procedural layers are used while empty
local MUSIC: { [string]: Entry } = {
	Lobby = { kind = "music", purpose = "parking-lot lobby / menus", spec = "2-3 min seamless ambient loop, sparse", priority = 3, where = "AudioController (Lobby)" },
	Shop = { kind = "music", purpose = "shop / inventory screen", spec = "1-2 min light, friendly supermarket jingle loop", priority = 3, where = "AudioController (Shop) - procedural theme in MusicPatterns until uploaded" },
	Preparation = { kind = "music", purpose = "preparation: read the list", spec = "1-2 min quiet expectant loop", priority = 3, where = "AudioController (Preparation)" },
	Shopping = { kind = "music", purpose = "calm shopping phase", spec = "2-3 min near-silent pad loop - must not cover footsteps", priority = 2, where = "AudioController (Shopping)" },
	Suspense = { kind = "music", purpose = "tension / the creature is around", spec = "1-2 min uneasy pulse loop", priority = 2, where = "AudioController (Suspense)" },
	MonsterNearby = { kind = "music", purpose = "the creature is close", spec = "60 s low drone + heartbeat-friendly, no drums", priority = 2, where = "AudioController (MonsterNearby)" },
	Chase = { kind = "music", purpose = "active chase", spec = "60 s driving percussion loop, loops cleanly", priority = 1, where = "AudioController (Chase)" },
	Escape = { kind = "music", purpose = "list complete: get to the safe zone", spec = "60 s urgent rising loop", priority = 2, where = "AudioController (Escape)" },
	Results = { kind = "music", purpose = "results / upgrade vote", spec = "1-2 min calm relief loop", priority = 3, where = "AudioController (Results)" },
}

local Manifest = {}
Manifest.Sounds = M
Manifest.Music = MUSIC

local function status(id: string): string
	if id == "" then
		return "procedural"
	elseif string.sub(id, 1, 11) == "rbxasset://" then
		return "builtin"
	elseif string.match(id, "^rbxassetid://%d+$") then
		return "custom"
	end
	return "invalid"
end
Manifest.status = status

-- Problems: keys without a manifest entry, entries without a sound, bad ids.
function Manifest.validate(): { string }
	local issues = {}
	for key, def in AudioConfig.Sounds do
		if not M[key] then
			table.insert(issues, "no manifest entry for sound " .. key)
		end
		if status(def.id) == "invalid" or status(def.id) == "procedural" then
			table.insert(issues, "sound " .. key .. " has an unusable id")
		end
	end
	for key in M do
		if not AudioConfig.Sounds[key] then
			table.insert(issues, "manifest lists unknown sound " .. key)
		end
	end
	for key, def in AudioConfig.Music do
		if not MUSIC[key] then
			table.insert(issues, "no manifest entry for music " .. key)
		end
		if status(def.id) == "invalid" then
			table.insert(issues, "music " .. key .. " has an invalid id")
		end
	end
	table.sort(issues)
	return issues
end

-- Sorted list of what still needs a custom asset (priority 1 first).
function Manifest.missing(): { { key: string, entry: Entry, status: string } }
	local list = {}
	for key, entry in M do
		local s = status(AudioConfig.Sounds[key].id)
		if s ~= "custom" then
			table.insert(list, { key = key, entry = entry, status = s })
		end
	end
	for key, entry in MUSIC do
		local s = status(AudioConfig.Music[key].id)
		if s ~= "custom" then
			table.insert(list, { key = key, entry = entry, status = s })
		end
	end
	table.sort(list, function(a, b)
		if a.entry.priority ~= b.entry.priority then
			return a.entry.priority < b.entry.priority
		end
		return a.key < b.key
	end)
	return list
end

return Manifest
