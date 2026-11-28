--!strict
-- EventManager: per-day store conditions and random events.
--   Lighting: broken / flickering fixtures (more each day)
--   Closed passages: shutters come down (pathing changes)
--   Random events during the day:
--     PowerOutage  - lights die, emergency lights on, the monster hears better.
--                    Restore it at the MAIN BREAKER (loud!) or wait it out.
--     Flicker      - a zone's lights stutter and buzz
--     StorageNoise - something crashes in the warehouse (lures the monster)
--     Alarm        - the alarm blares: masks your noise, but draws it to speakers
--     Intercom     - creepy store announcement (flavor + hint)

local CollectionService = game:GetService("CollectionService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Net = require(Shared.Util.Net)
local AudioPlayer = require(Shared.Util.AudioPlayer)
local MatchState = require(script.Parent.MatchState)

local EventManager = {}
local S: any

local rng = Random.new()
local director: any = nil
local lightingBase = "Normal"
local running = false
local outageToken = 0
local alarmToken = 0
local breakerPrompt: ProximityPrompt? = nil

local INTERCOM_LINES = {
	"Attention night crew: the stockroom is off limits after midnight. Thank you.",
	"Reminder: running in the store is strictly prohibited. It can hear you.",
	"Associates, please return carts to the corral. Quietly.",
	"Would the associate in aisle seven please... stop moving.",
	"Management thanks you for your silence.",
	"Customer service is closed. Please do not knock.",
	"Night crew, remember: lockers are for personal belongings only.",
}

function EventManager:Broadcast(eventName: string, data: any)
	Net.fireClients("MatchEvent", S.GameManager:GetMatchPlayers(), eventName, data)
end

----------------------------------------------------------------------
-- lighting state for the day
----------------------------------------------------------------------
function EventManager:SetupLighting(brokenFraction: number)
	for _, fixture in CollectionService:GetTagged("LightFixture") do
		local broken = rng:NextNumber() < brokenFraction
		fixture:SetAttribute("Broken", broken)
		fixture:SetAttribute("Flicker", not broken and rng:NextNumber() < 0.07 + brokenFraction * 0.15)
	end
end

----------------------------------------------------------------------
-- events
----------------------------------------------------------------------
local function setPower(on: boolean)
	MatchState.set("PowerOn", on)
	S.MonsterAI:SetModifier("powerOut", not on)
	if breakerPrompt then
		breakerPrompt.Enabled = not on
	end
end

function EventManager:PowerOutage(duration: number)
	if MatchState.get("PowerOn") == false then
		return
	end
	outageToken += 1
	local token = outageToken
	setPower(false)
	-- total blackout first, then the emergency lighting kicks in
	MatchState.set("LightingState", "Blackout")
	task.delay(6, function()
		if token == outageToken and MatchState.get("PowerOn") == false then
			MatchState.set("LightingState", "Emergency")
		end
	end)
	self:Broadcast("PowerOutage", { duration = duration })
	Net.fireClients("Notify", S.GameManager:GetMatchPlayers(), "POWER FAILURE - the main breaker is in the ELECTRICAL room (staff wing)", "danger", 5)
	task.delay(duration, function()
		if token == outageToken and MatchState.get("PowerOn") == false and running then
			self:RestorePower(nil)
		end
	end)
end

function EventManager:RestorePower(byPlayer: Player?)
	if MatchState.get("PowerOn") == true then
		return
	end
	outageToken += 1
	setPower(true)
	MatchState.set("LightingState", lightingBase)
	self:Broadcast("PowerRestored", { by = if byPlayer then byPlayer.DisplayName else nil })
	if byPlayer then
		Net.fireClients("Notify", S.GameManager:GetMatchPlayers(), byPlayer.DisplayName .. " restored the power", "success", 3)
	end
end

function EventManager:Flicker(duration: number?)
	local fixtures = S.Layout.lightFixtures
	if #fixtures == 0 then
		return
	end
	local center = fixtures[rng:NextInteger(1, #fixtures)].Position
	self:Broadcast("Flicker", { center = center, radius = 130, duration = duration or rng:NextNumber(6, 12) })
end

function EventManager:StorageNoise()
	local positions = S.Layout.storagePositions
	if #positions == 0 then
		return
	end
	local position = positions[rng:NextInteger(1, #positions)]
	AudioPlayer.playAt("StorageBang", position)
	S.NoiseManager:Emit(position, 0.85, nil, "Event")
	self:Broadcast("StorageNoise", { position = position })
end

function EventManager:Alarm(duration: number)
	if MatchState.get("Alarm") then
		return
	end
	alarmToken += 1
	local token = alarmToken
	MatchState.set("Alarm", true)
	self:Broadcast("Alarm", { duration = duration })
	Net.fireClients("Notify", S.GameManager:GetMatchPlayers(), "The alarm masks your footsteps - MOVE NOW", "warning", 4)
	local sounds = {}
	for _, position in S.Layout.alarmPositions do
		local anchor = Instance.new("Part")
		anchor.Name = "AlarmSpeaker"
		anchor.Anchored = true
		anchor.CanCollide = false
		anchor.CanQuery = false
		anchor.Transparency = 1
		anchor.Size = Vector3.one
		anchor.Position = position
		anchor.Parent = workspace
		local sound = AudioPlayer.create("Alarm", anchor)
		if sound then
			sound:Play()
		end
		table.insert(sounds, anchor)
	end
	task.spawn(function()
		local started = os.clock()
		while running and token == alarmToken and os.clock() - started < duration do
			local positions = S.Layout.alarmPositions
			S.NoiseManager:Emit(positions[rng:NextInteger(1, #positions)], 0.65, nil, "Event")
			task.wait(1.5)
		end
		for _, anchor in sounds do
			anchor:Destroy()
		end
		if token == alarmToken then
			MatchState.set("Alarm", false)
		end
	end)
end

function EventManager:Intercom()
	local line = INTERCOM_LINES[rng:NextInteger(1, #INTERCOM_LINES)]
	self:Broadcast("Intercom", { text = line })
end

----------------------------------------------------------------------
-- day scheduling
----------------------------------------------------------------------
function EventManager:StartDay(dayIndex: number, dayConfig: any, dayLength: number)
	self:StopDay()
	running = true
	setPower(true)
	MatchState.set("Alarm", false)
	self:SetupLighting(dayConfig.brokenLights)
	lightingBase = if dayConfig.brokenLights >= 0.3 then "Partial" else "Normal"
	MatchState.set("LightingState", lightingBase)
	local closed = S.HazardManager:CloseRandomShutters(dayConfig.closedPassages)
	if closed > 0 then
		task.delay(3, function()
			Net.fireClients("Notify", S.GameManager:GetMatchPlayers(), closed .. " passage(s) have been sealed tonight. Find another way.", "info", 4)
		end)
	end
	-- the event director picks events while the day runs (see Tick)
	director = {
		day = dayIndex,
		majorsLeft = dayConfig.events,
		minorsLeft = 2 + dayIndex,
		nextAt = 40 + rng:NextNumber(0, 20),
		gap = math.max(35, 75 - dayIndex * 8),
		intercomDone = false,
		lastRun = {},
		majorUntil = 0,
	}
end

----------------------------------------------------------------------
-- event catalogue: weight, first day, duration, cooldown, major (only one
-- major event at a time), optional condition
----------------------------------------------------------------------
type EventDef = { weight: number, minDay: number, major: boolean, cooldown: number, duration: { number }, condition: (() -> boolean)?, run: (number) -> () }

local EVENTS: { [string]: EventDef } = {}

EVENTS.PowerOutage = { weight = 3, minDay = 2, major = true, cooldown = 150, duration = { 35, 55 }, condition = function()
	return MatchState.get("PowerOn") ~= false
end, run = function(d)
	EventManager:PowerOutage(d)
end }
EVENTS.Alarm = { weight = 2, minDay = 2, major = true, cooldown = 120, duration = { 12, 18 }, run = function(d)
	EventManager:Alarm(d)
end }
EVENTS.Restless = { weight = 2, minDay = 3, major = true, cooldown = 160, duration = { 30, 45 }, run = function(d)
	-- the creature gets restless: patrols faster and is drawn harder to noisy zones
	S.MonsterAI:SetModifier("restless", true)
	EventManager:Broadcast("Restless", { duration = d })
	task.delay(d, function()
		S.MonsterAI:SetModifier("restless", false)
	end)
end }
EVENTS.Flicker = { weight = 3, minDay = 1, major = false, cooldown = 40, duration = { 6, 12 }, run = function(d)
	EventManager:Flicker(d)
end }
EVENTS.LightsSweep = { weight = 2, minDay = 1, major = false, cooldown = 90, duration = { 8, 12 }, run = function(d)
	-- lights die row by row across the shop floor, then come back
	EventManager:Broadcast("LightsSweep", { duration = d, fromZ = if rng:NextNumber() < 0.5 then -180 else 330 })
end }
EVENTS.StorageNoise = { weight = 2, minDay = 1, major = false, cooldown = 60, duration = { 0, 0 }, run = function()
	EventManager:StorageNoise()
end }
EVENTS.PhantomSounds = { weight = 2, minDay = 1, major = false, cooldown = 50, duration = { 0, 0 }, run = function()
	-- footsteps / knocks in the next room. Pure atmosphere: the monster does NOT hear them.
	local players = S.GameManager:GetAlivePlayers()
	if #players == 0 then
		return
	end
	local target = players[rng:NextInteger(1, #players)]
	local root = S.CharacterService:GetRoot(target)
	if root then
		local angle = rng:NextNumber(0, math.pi * 2)
		local position = root.Position + Vector3.new(math.cos(angle) * 28, 0, math.sin(angle) * 28)
		EventManager:Broadcast("Phantom", { position = position, kind = if rng:NextNumber() < 0.5 then "steps" else "knock" })
	end
end }
EVENTS.DoorsShift = { weight = 2, minDay = 2, major = false, cooldown = 90, duration = { 0, 0 }, run = function()
	-- doors far away from everyone slam on their own (and the creature hears it)
	S.HazardManager:SlamRandomDoors(3, 60)
end }
EVENTS.PAMusic = { weight = 1, minDay = 1, major = false, cooldown = 180, duration = { 18, 26 }, condition = function()
	return MatchState.get("PowerOn") ~= false and MatchState.get("PAMusic") ~= true
end, run = function(d)
	-- the PA starts playing a warped jingle: masks a little of your noise
	MatchState.set("PAMusic", true)
	EventManager:Broadcast("PAMusic", { duration = d })
	task.delay(d, function()
		MatchState.set("PAMusic", false)
	end)
end }
EVENTS.Anomaly = { weight = 1, minDay = 2, major = false, cooldown = 120, duration = { 0, 0 }, run = function()
	-- a tall silhouette at the end of an aisle (client-side visual only)
	EventManager:Broadcast("Anomaly", {})
end }
EventManager.Catalogue = EVENTS

local function pickEvent(elapsed: number): string?
	local d = director
	if not d then
		return nil
	end
	local total = 0
	local candidates = {}
	for name, def in EVENTS do
		local fresh = d.lastRun[name] == nil or elapsed - d.lastRun[name] >= def.cooldown
		local budget = if def.major then d.majorsLeft > 0 and elapsed >= d.majorUntil else d.minorsLeft > 0
		if d.day >= def.minDay and fresh and budget and (def.condition == nil or def.condition()) then
			total += def.weight
			table.insert(candidates, { name = name, weight = def.weight })
		end
	end
	if total <= 0 then
		return nil
	end
	local roll = rng:NextNumber(0, total)
	for _, c in candidates do
		roll -= c.weight
		if roll <= 0 then
			return c.name
		end
	end
	return candidates[#candidates].name
end

function EventManager:RunEvent(name: string, elapsed: number?)
	local def = EVENTS[name]
	if not def then
		return
	end
	local duration = if def.duration[2] > 0 then rng:NextNumber(def.duration[1], def.duration[2]) else 0
	local d = director
	if d then
		d.lastRun[name] = elapsed or 0
		if def.major then
			d.majorsLeft -= 1
			d.majorUntil = (elapsed or 0) + duration + 20 -- breathing room after a major event
		else
			d.minorsLeft -= 1
		end
	end
	local ok, err = pcall(def.run, duration)
	if not ok then
		warn("[EventManager] " .. name .. " failed: " .. tostring(err))
	end
end

-- called every second by RoundManager with the elapsed day time
function EventManager:Tick(elapsed: number)
	local d = director
	if not running or not d then
		return
	end
	if not d.intercomDone and elapsed > 25 then
		d.intercomDone = true
		self:Intercom()
	end
	if elapsed < d.nextAt then
		return
	end
	local name = pickEvent(elapsed)
	d.nextAt = elapsed + d.gap + rng:NextNumber(0, d.gap * 0.6)
	if name then
		self:RunEvent(name, elapsed)
	end
end

function EventManager:StopDay()
	running = false
	director = nil
	lightingBase = "Normal"
	MatchState.set("LightingState", "Normal")
	MatchState.set("PAMusic", false)
	outageToken += 1
	alarmToken += 1
	setPower(true)
	MatchState.set("Alarm", false)
end

function EventManager:Init(services)
	S = services
end

function EventManager:Start()
	local breaker = S.Layout.breaker :: BasePart
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "BreakerPrompt"
	prompt.ActionText = "Restore power"
	prompt.ObjectText = "Main breaker"
	prompt.HoldDuration = 2.5
	prompt.MaxActivationDistance = 8
	prompt.RequiresLineOfSight = false
	prompt.Style = Enum.ProximityPromptStyle.Custom
	prompt.Exclusivity = Enum.ProximityPromptExclusivity.OnePerButton
	prompt.Enabled = false
	prompt.Parent = breaker
	breakerPrompt = prompt
	prompt.Triggered:Connect(function(player)
		if not S.GameManager:IsPlayerActive(player) or player:GetAttribute("Hidden") then
			return
		end
		-- the breaker is LOUD: a calculated risk
		S.NoiseManager:Emit(breaker.Position, 0.55, player, "Interact")
		AudioPlayer.play("PowerUp", breaker)
		self:RestorePower(player)
	end)
end

return EventManager
