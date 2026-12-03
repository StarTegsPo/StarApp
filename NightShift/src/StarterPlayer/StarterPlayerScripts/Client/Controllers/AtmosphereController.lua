--!strict
-- AtmosphereController (V12 4.4): slow, controlled changes of MOOD - the
-- store feels different without anything obvious happening.
--
--   tension   follows the creature's threat level (MatchState.MonsterThreat)
--             and an AFTERMATH: after a chase ends the tense mood holds for a
--             few seconds, then fades back over ~20 s
--   moods     rare shifts with long cooldowns (never during a chase, never
--             two at once): HUSH (the store's background drops away),
--             HUM (a low electrical drone swells and fades), COLD (the image
--             slowly turns colder and harsher). An equipment fault event
--             triggers a short HUM near it.
--
-- It never fights the systems that own things: colour grading uses its OWN
-- ColorCorrectionEffect ("MoodGrade"), the hush is an EqualizerSoundEffect
-- on the Ambient SoundGroup (settings still own the group volume), the hum is
-- its own local Sound. No light is switched off here. Everything is lerped
-- per frame toward targets: no jumps in volume or colour.

local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Net = require(Shared.Util.Net)
local AudioPlayer = require(Shared.Util.AudioPlayer)
local ClientState = require(script.Parent.Parent.ClientState)

local AtmosphereController = {}

local CONFIG = {
	MoodEvery = { 110, 200 }, -- seconds between two random mood shifts
	MoodLength = { 12, 20 },
	AftermathHold = 7, -- seconds the chase mood lingers after it ends
	AftermathFade = 20,
	HushDb = -14, -- ambient bed during a hush / when the creature is close
	HumVolume = 0.32,
}

local rng = Random.new()
local grade: ColorCorrectionEffect? = nil
local eq: EqualizerSoundEffect? = nil
local hum: Sound? = nil

local mood: string? = nil
local moodUntil = 0
local nextMoodAt = 0
local aftermathUntil = 0
local aftermathFadeUntil = 0
local lastThreat = 0
local humBoostUntil = 0

-- current smoothed values
local hushValue = 0
local humValue = 0
local coldValue = 0
local tensionValue = 0

local function ensureEffects()
	if not grade or not grade.Parent then
		local g = Instance.new("ColorCorrectionEffect")
		g.Name = "MoodGrade"
		g.Parent = Lighting
		grade = g
	end
	local ambient = SoundService:FindFirstChild("Ambient")
	if ambient and ambient:IsA("SoundGroup") and (not eq or not eq.Parent) then
		local e = Instance.new("EqualizerSoundEffect")
		e.Name = "MoodEQ"
		e.HighGain, e.MidGain, e.LowGain = 0, 0, 0
		e.Priority = 1
		e.Parent = ambient
		eq = e
	end
	if not hum then
		local s = AudioPlayer.create("StoreHum", SoundService)
		if s then
			s.Looped = true
			s.Volume = 0
			s:Play()
			hum = s
		end
	end
end

local function startMood(name: string, length: number)
	mood = name
	moodUntil = os.clock() + length
end

local function update(dt: number)
	local inMatch = ClientState.inMatch()
	local now = os.clock()
	local threat = tonumber(ClientState.match("MonsterThreat")) or 0
	-- aftermath: a chase (threat 3) just ended
	if lastThreat >= 3 and threat < 3 then
		aftermathUntil = now + CONFIG.AftermathHold
		aftermathFadeUntil = aftermathUntil + CONFIG.AftermathFade
	end
	lastThreat = threat
	local aftermath = 0
	if now < aftermathUntil then
		aftermath = 1
	elseif now < aftermathFadeUntil then
		aftermath = (aftermathFadeUntil - now) / CONFIG.AftermathFade
	end
	local tension = if inMatch then math.max(math.clamp(threat / 3, 0, 1), aftermath * 0.8) else 0

	-- rare random mood shifts (calm moments only, one at a time)
	if inMatch and mood == nil and threat < 2 and now >= nextMoodAt then
		if nextMoodAt > 0 then
			local roll = rng:NextNumber()
			startMood(if roll < 0.4 then "Hush" elseif roll < 0.75 then "Hum" else "Cold", rng:NextNumber(CONFIG.MoodLength[1], CONFIG.MoodLength[2]))
		end
		nextMoodAt = now + rng:NextNumber(CONFIG.MoodEvery[1], CONFIG.MoodEvery[2])
	end
	if mood and (now >= moodUntil or not inMatch or threat >= 3) then
		mood = nil
	end

	-- targets
	local hushTarget = math.max(if mood == "Hush" then 1 else 0, tension * 0.7)
	local humTarget = math.max(if mood == "Hum" then 1 else 0, if now < humBoostUntil then 0.8 else 0, tension * 0.35)
	local coldTarget = math.max(if mood == "Cold" then 1 else 0, tension * 0.6)
	if not inMatch then
		hushTarget, humTarget, coldTarget = 0, 0, 0
	end
	-- slow in, slower out (no jumps)
	local function approach(value: number, target: number, up: number, down: number): number
		local rate = if target > value then up else down
		return value + (target - value) * math.clamp(dt * rate, 0, 1)
	end
	hushValue = approach(hushValue, hushTarget, 0.5, 0.25)
	humValue = approach(humValue, humTarget, 0.35, 0.2)
	coldValue = approach(coldValue, coldTarget, 0.3, 0.15)
	tensionValue = approach(tensionValue, tension, 1, 0.3)

	ensureEffects()
	if eq then
		local db = CONFIG.HushDb * hushValue
		eq.HighGain, eq.MidGain, eq.LowGain = db * 1.2, db, db * 0.6
	end
	if hum then
		hum.Volume = CONFIG.HumVolume * humValue
	end
	if grade then
		grade.Saturation = -0.18 * coldValue
		grade.Contrast = 0.1 * coldValue
		grade.Brightness = -0.02 * coldValue
		grade.TintColor = Color3.new(1, 1, 1):Lerp(Color3.fromRGB(205, 220, 255), coldValue * 0.6)
	end
end

function AtmosphereController:Init() end

function AtmosphereController:Start()
	RunService.Heartbeat:Connect(update)
	Net.listen("MatchEvent", function(name, data)
		if name == "EquipmentFault" then
			-- a compressor dying nearby: the drone swells for a while
			humBoostUntil = os.clock() + (if type(data) == "table" and type(data.duration) == "number" then math.min(data.duration, 15) else 10)
		elseif name == "DayStart" then
			mood = nil
			nextMoodAt = os.clock() + rng:NextNumber(60, 100) -- never right at the start
			aftermathUntil, aftermathFadeUntil = 0, 0
		end
	end)
end

return AtmosphereController
