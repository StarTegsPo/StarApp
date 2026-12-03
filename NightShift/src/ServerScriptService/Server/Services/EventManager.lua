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
local GameConfig = require(Shared.Config.GameConfig)
local Net = require(Shared.Util.Net)
local AudioPlayer = require(Shared.Util.AudioPlayer)
local MatchState = require(script.Parent.MatchState)

local EventManager = {}
local S: any

local rng = Random.new()
local director: any = nil
local lightingBase = "Normal"
-- lighting resolver: outage > final escape > active hunt > alert > base
local lightFlags = { outage = nil :: string?, final = false, hunt = false, tension = false, alert = false }
local currentMode: any = nil
local permanentBlackout = false -- true only when the blackout can't be fixed (BlackoutIsTask = false)
local breakerMarker: BillboardGui? = nil
local tensionToken = 0
local EVENTS_REF: any = nil -- the event catalogue (defined further below)
local function resolveLighting()
	local state = lightFlags.outage or (if lightFlags.final then "Final" elseif lightFlags.hunt then "Hunt" elseif lightFlags.tension then "Tension" elseif lightFlags.alert then "Alert" else lightingBase)
	MatchState.set("LightingState", state)
end
local alarmPromptRef: ProximityPrompt? = nil
local malfunction: { register: Model, prompt: ProximityPrompt, token: number }? = nil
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
	MatchState.set("PowerTask", not on and not permanentBlackout) -- HUD shows the breaker task
	S.MonsterAI:SetModifier("powerOut", not on)
	if breakerPrompt then
		-- the breaker can't fix THE blackout of a Chapter 1 shift
		breakerPrompt.Enabled = not on and not permanentBlackout
	end
	if breakerMarker then
		breakerMarker.Enabled = not on and not permanentBlackout and running
	end
end

-- Chapter 1 blackout: the main event of the shift. Lights die, a few seconds
-- of darkness, then emergency lighting. With GameConfig.BlackoutIsTask the
-- crew gets a task: restore the power at the main breaker (the creature
-- keeps hunting either way); otherwise it lasts until the shift ends.
function EventManager:Blackout()
	if permanentBlackout or MatchState.get("PowerOn") == false then
		return
	end
	permanentBlackout = not GameConfig.BlackoutIsTask
	outageToken += 1
	local token = outageToken
	setPower(false)
	lightFlags.outage = "Blackout"
	resolveLighting()
	task.delay(6, function()
		if token == outageToken and MatchState.get("PowerOn") == false then
			lightFlags.outage = "Emergency"
			resolveLighting()
		end
	end)
	self:Broadcast("PowerOutage", { duration = 0, permanent = permanentBlackout })
	Net.fireClients("Notify", S.GameManager:GetMatchPlayers(), if permanentBlackout then "THE LIGHTS ARE OUT. It's in the store now. Listen." else "THE LIGHTS ARE OUT. TASK: turn the power back on at the MAIN BREAKER (electrical room, staff wing).", "danger", 7)
end

-- Tension cues (between shopping and the blackout): distant sounds near the
-- crew, unstable lights. Atmosphere only - nothing here is heard by the creature.
function EventManager:StartTensionCues()
	tensionToken += 1
	local token = tensionToken
	task.spawn(function()
		while running and tensionToken == token do
			task.wait(rng:NextNumber(7, 13))
			if not running or tensionToken ~= token then
				break
			end
			if rng:NextNumber() < 0.6 then
				EVENTS_REF.PhantomSounds.run(0)
			else
				self:Flicker(rng:NextNumber(3, 6))
			end
		end
	end)
end

function EventManager:StopTensionCues()
	tensionToken += 1
end

function EventManager:PowerOutage(duration: number)
	if MatchState.get("PowerOn") == false then
		return
	end
	outageToken += 1
	local token = outageToken
	setPower(false)
	-- total blackout first, then the emergency lighting kicks in
	lightFlags.outage = "Blackout"
	resolveLighting()
	task.delay(6, function()
		if token == outageToken and MatchState.get("PowerOn") == false then
			lightFlags.outage = "Emergency"
			resolveLighting()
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
	if MatchState.get("PowerOn") == true or permanentBlackout then
		return
	end
	outageToken += 1
	setPower(true)
	lightFlags.outage = nil
	resolveLighting()
	self:Broadcast("PowerRestored", { by = if byPlayer then (byPlayer.DisplayName or byPlayer.Name) else nil })
	if byPlayer then
		Net.fireClients("Notify", S.GameManager:GetMatchPlayers(), (byPlayer.DisplayName or byPlayer.Name) .. " restored the power", "success", 3)
		S.DataManager:AddStat(byPlayer, "powerRestored", 1)
		-- task reward
		if GameConfig.PowerTaskReward > 0 then
			S.DataManager:AddTokens(byPlayer, GameConfig.PowerTaskReward)
			Net.fireClient("Notify", byPlayer, string.format("TASK COMPLETE: power restored (+%d tokens)", GameConfig.PowerTaskReward), "success", 4)
		end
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
	if alarmPromptRef then
		alarmPromptRef.Enabled = true
	end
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
			if alarmPromptRef then
				alarmPromptRef.Enabled = false
			end
		end
	end)
end

function EventManager:SilenceAlarm(player: Player?)
	if not MatchState.get("Alarm") then
		return
	end
	alarmToken += 1
	MatchState.set("Alarm", false)
	if alarmPromptRef then
		alarmPromptRef.Enabled = false
	end
	for _, d in workspace:GetChildren() do
		if d.Name == "AlarmSpeaker" then
			d:Destroy()
		end
	end
	if player then
		Net.fireClients("Notify", S.GameManager:GetMatchPlayers(), player.DisplayName .. " silenced the alarm", "success", 3)
	end
end

-- Equipment malfunction: a checkout scanner jams and beeps loudly every few
-- seconds near the lanes you must use. Anyone can fix it (hold 4 s), a
-- Technician in 1 s. Fixing it is a bonus task (+tokens for the fixer).
function EventManager:Malfunction(maxDuration: number)
	if malfunction or #(S.Layout.registers or {}) == 0 then
		return
	end
	local registers = S.Layout.registers
	local register = registers[rng:NextInteger(1, #registers)]
	local counter = register:FindFirstChild("Counter") :: BasePart?
	if not counter then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "RepairPrompt"
	prompt.ActionText = "Fix scanner"
	prompt.ObjectText = "Jammed checkout"
	prompt.KeyboardKeyCode = Enum.KeyCode.F
	prompt.HoldDuration = 4
	prompt.MaxActivationDistance = 9
	prompt.RequiresLineOfSight = false
	prompt.Style = Enum.ProximityPromptStyle.Custom
	prompt.Exclusivity = Enum.ProximityPromptExclusivity.OnePerButton
	prompt.Parent = counter
	local token = os.clock()
	malfunction = { register = register, prompt = prompt, token = token }
	register:SetAttribute("Malfunction", true)
	self:Broadcast("Malfunction", { position = counter.Position })
	Net.fireClients("Notify", S.GameManager:GetMatchPlayers(), "BONUS TASK: a checkout scanner jammed and is beeping - fix it!", "warning", 5)
	local function finish(fixer: Player?)
		if not malfunction or malfunction.token ~= token then
			return
		end
		malfunction = nil
		register:SetAttribute("Malfunction", nil)
		prompt:Destroy()
		if fixer then
			S.DataManager:AddTokens(fixer, 30)
			S.DataManager:AddXP(fixer, 40)
			Net.fireClients("Notify", S.GameManager:GetMatchPlayers(), fixer.DisplayName .. " fixed the scanner (+30 tokens)", "success", 3)
		end
	end
	S.ClassService:FastHold(prompt, "technician", 1, function(player)
		if S.GameManager:IsPlayerActive(player) and not player:GetAttribute("Hidden") then
			finish(player)
		end
	end)
	task.spawn(function()
		local started = os.clock()
		while malfunction and malfunction.token == token and running and os.clock() - started < maxDuration do
			AudioPlayer.play("Scan", counter, 1.6)
			S.NoiseManager:Emit(counter.Position, 0.32, nil, "Event")
			task.wait(3)
		end
		finish(nil)
	end)
end

function EventManager:Intercom()
	local line = INTERCOM_LINES[rng:NextInteger(1, #INTERCOM_LINES)]
	self:Broadcast("Intercom", { text = line })
end

----------------------------------------------------------------------
-- day scheduling
----------------------------------------------------------------------
-- flags set by other systems (MonsterAI state, RoundManager escape phase)
function EventManager:SetLightFlag(name: string, value: boolean)
	if (lightFlags :: any)[name] ~= value then
		(lightFlags :: any)[name] = value
		if running then
			resolveLighting()
		end
	end
end

function EventManager:StartDay(dayIndex: number, dayConfig: any, dayLength: number, difficulty: any?, tension: number?, mode: any?)
	self:StopDay()
	running = true
	currentMode = mode
	permanentBlackout = false
	setPower(true)
	MatchState.set("Alarm", false)
	local shiftDirector = S.ShiftDirector
	local broken = math.clamp(dayConfig.brokenLights + (if difficulty then difficulty.extraBrokenLights else 0) + (if shiftDirector then shiftDirector:Value("extraBrokenLights", 0) else 0), 0, 0.7)
	self:SetupLighting(broken)
	lightingBase = if broken >= 0.3 then "Partial" else "Normal"
	lightFlags.outage, lightFlags.final, lightFlags.hunt, lightFlags.tension, lightFlags.alert = nil, false, false, false, false
	resolveLighting()
	local closed = S.HazardManager:CloseRandomShutters(dayConfig.closedPassages + (if shiftDirector then shiftDirector:Value("extraClosedPassages", 0) else 0))
	if closed > 0 then
		task.delay(3, function()
			Net.fireClients("Notify", S.GameManager:GetMatchPlayers(), closed .. " passage(s) have been sealed tonight. Find another way.", "info", 4)
		end)
	end
	-- the event director picks events while the day runs (see Tick)
	local gapCondition = if S.ShiftDirector then S.ShiftDirector:Value("eventGap", 1) else 1
	director = {
		day = dayIndex,
		majorsLeft = dayConfig.events + (if (tension or 0) > 0.15 then 1 else 0),
		minorsLeft = 2 + dayIndex,
		nextAt = 40 + rng:NextNumber(0, 20),
		-- difficulty and dynamic tension make events more frequent (never below 25 s apart)
		gap = math.max(25, (75 - dayIndex * 8) * (if difficulty then difficulty.eventGapMultiplier else 1) * gapCondition / (1 + (tension or 0))),
		intercomDone = false,
		lastRun = {},
		majorUntil = 0,
		raresLeft = 1, -- V12: at most ONE rare event per shift
	}
end

----------------------------------------------------------------------
-- event catalogue: weight, first day, duration, cooldown, major (only one
-- major event at a time), optional condition
----------------------------------------------------------------------
-- phase: "calm" events may run before the hunt in Chapter 1; "hunt" events only
-- while the creature is in the store (Hunt/Escape); "any" always
-- tier (V12): "common" | "uncommon" | "rare" - rare events happen at most once
-- per shift, uncommon ones are weighted down; every event keeps its cooldown
type EventDef = { weight: number, minDay: number, major: boolean, cooldown: number, duration: { number }, phase: string?, tier: string?, condition: (() -> boolean)?, run: (number) -> () }

local EVENTS: { [string]: EventDef } = {}
EVENTS_REF = EVENTS

EVENTS.PowerOutage = { phase = "hunt", weight = 3, minDay = 2, major = true, cooldown = 150, duration = { 35, 55 }, condition = function()
	return MatchState.get("PowerOn") ~= false
end, run = function(d)
	EventManager:PowerOutage(d)
end }
EVENTS.Alarm = { phase = "hunt", weight = 2, minDay = 2, major = true, cooldown = 120, duration = { 12, 18 }, run = function(d)
	EventManager:Alarm(d)
end }
EVENTS.Restless = { phase = "hunt", weight = 2, minDay = 3, major = true, cooldown = 160, duration = { 30, 45 }, run = function(d)
	-- the creature gets restless: patrols faster and is drawn harder to noisy zones
	S.MonsterAI:SetModifier("restless", true)
	EventManager:Broadcast("Restless", { duration = d })
	task.delay(d, function()
		S.MonsterAI:SetModifier("restless", false)
	end)
end }
EVENTS.Flicker = { phase = "calm", weight = 3, minDay = 1, major = false, cooldown = 40, duration = { 6, 12 }, run = function(d)
	EventManager:Flicker(d)
end }
EVENTS.LightsSweep = { phase = "calm", weight = 2, minDay = 1, major = false, cooldown = 90, duration = { 8, 12 }, run = function(d)
	-- lights die row by row across the shop floor, then come back
	EventManager:Broadcast("LightsSweep", { duration = d, fromZ = if rng:NextNumber() < 0.5 then -180 else 330 })
end }
EVENTS.StorageNoise = { phase = "hunt", weight = 2, minDay = 1, major = false, cooldown = 60, duration = { 0, 0 }, run = function()
	EventManager:StorageNoise()
end }
EVENTS.PhantomSounds = { phase = "calm", weight = 2, minDay = 1, major = false, cooldown = 50, duration = { 0, 0 }, run = function()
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
EVENTS.DoorsShift = { phase = "hunt", weight = 2, minDay = 2, major = false, cooldown = 90, duration = { 0, 0 }, run = function()
	-- doors far away from everyone slam on their own (and the creature hears it)
	S.HazardManager:SlamRandomDoors(3, 60)
end }
EVENTS.PAMusic = { phase = "calm", weight = 1, minDay = 1, major = false, cooldown = 180, duration = { 18, 26 }, condition = function()
	return MatchState.get("PowerOn") ~= false and MatchState.get("PAMusic") ~= true
end, run = function(d)
	-- the PA starts playing a warped jingle: masks a little of your noise
	MatchState.set("PAMusic", true)
	EventManager:Broadcast("PAMusic", { duration = d })
	task.delay(d, function()
		MatchState.set("PAMusic", false)
	end)
end }
EVENTS.Malfunction = { phase = "hunt", weight = 2, minDay = 2, major = false, cooldown = 150, duration = { 50, 70 }, condition = function()
	return malfunction == nil
end, run = function(d)
	EventManager:Malfunction(d)
end }
EVENTS.Anomaly = { phase = "hunt", weight = 1, minDay = 2, major = false, cooldown = 120, duration = { 0, 0 }, run = function()
	-- a tall silhouette at the end of an aisle (client-side visual only)
	EventManager:Broadcast("Anomaly", {})
end }
-- EQUIPMENT FAULT (V12 7.1): a cooler / freezer near the crew clanks, its
-- compressor stalls and its light stutters for a while. A real mechanical
-- noise (the creature may come to check it), never a blocked path.
EVENTS.EquipmentFault = { phase = "any", weight = 3, minDay = 1, major = false, cooldown = 70, duration = { 10, 18 }, run = function(d)
	local players = S.GameManager:GetAlivePlayers()
	if #players == 0 then
		return
	end
	local root = S.CharacterService:GetRoot(players[rng:NextInteger(1, #players)])
	if not root then
		return
	end
	-- the nearest refrigeration unit within reach of that player
	local best, bestDistance = nil, 90
	for _, light in CollectionService:GetTagged("LightFixture") do
		if light:IsA("BasePart") and light.Name == "FridgeLight" then
			local dist = (light.Position - root.Position).Magnitude
			if dist < bestDistance and dist > 12 then
				best, bestDistance = light, dist
			end
		end
	end
	if not best then
		return
	end
	local unit = best :: BasePart
	AudioPlayer.playAt("CartBump", unit.Position, 0.45) -- a dull metal clank
	S.NoiseManager:Emit(unit.Position, 0.28, nil, "Event")
	local wasFlickering = unit:GetAttribute("Flicker") == true
	unit:SetAttribute("Flicker", true)
	EventManager:Broadcast("EquipmentFault", { position = unit.Position, duration = d })
	task.delay(d, function()
		if unit.Parent then
			unit:SetAttribute("Flicker", wasFlickering) -- back to how the shift set it up
		end
	end)
end }

-- rarity tiers (V12 7.4)
for name, def in EVENTS do
	def.tier = def.tier or (if name == "Anomaly" or name == "Restless" or name == "PowerOutage" then "rare" elseif name == "Alarm" or name == "DoorsShift" or name == "PAMusic" or name == "Malfunction" then "uncommon" else "common")
end
-- V12 11.1: random lights going out section by section is NOT a mechanic of
-- this game (the scripted blackout of a shift stays). Short flickers stay.
EVENTS.LightsSweep.condition = function()
	return false
end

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
		local stageNow = S.RoundManager:GetStage()
		local phaseOk = true
		if currentMode and currentMode.phased then
			local hunting = stageNow == "Hunt" or stageNow == "Escape"
			phaseOk = (def.phase ~= "hunt" or hunting) and stageNow ~= "Preparation"
			if name == "PowerOutage" or name == "LightsSweep" then
				phaseOk = false -- Chapter 1 has ONE blackout: the scripted one
			end
		elseif currentMode and currentMode.randomOutages == false and name == "PowerOutage" then
			phaseOk = false
		end
		local tierOk = def.tier ~= "rare" or (d.raresLeft or 0) > 0
		if d.day >= def.minDay and fresh and budget and phaseOk and tierOk and (def.condition == nil or def.condition()) then
			local weight = def.weight * (if def.tier == "uncommon" then 0.7 elseif def.tier == "rare" then 0.45 else 1)
			total += weight
			table.insert(candidates, { name = name, weight = weight })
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
		if def.tier == "rare" then
			d.raresLeft = math.max(0, (d.raresLeft or 1) - 1)
		end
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
	if malfunction then
		malfunction.prompt:Destroy()
		malfunction.register:SetAttribute("Malfunction", nil)
		malfunction = nil
	end
	if alarmPromptRef then
		alarmPromptRef.Enabled = false
	end
	lightingBase = "Normal"
	lightFlags.outage, lightFlags.final, lightFlags.hunt, lightFlags.tension, lightFlags.alert = nil, false, false, false, false
	permanentBlackout = false
	tensionToken += 1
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
	-- task marker: visible through walls while the power is out
	local marker = Instance.new("BillboardGui")
	marker.Name = "BreakerTaskMarker"
	marker.Size = UDim2.fromOffset(220, 46)
	marker.StudsOffsetWorldSpace = Vector3.new(0, 4, 0)
	marker.AlwaysOnTop = true
	marker.LightInfluence = 0
	marker.MaxDistance = math.huge
	marker.Enabled = false
	marker.Parent = breaker
	local markerLabel = Instance.new("TextLabel")
	markerLabel.Size = UDim2.fromScale(1, 1)
	markerLabel.BackgroundColor3 = Color3.fromRGB(40, 30, 5)
	markerLabel.BackgroundTransparency = 0.25
	markerLabel.TextColor3 = Color3.fromRGB(255, 210, 70)
	markerLabel.Font = Enum.Font.GothamBlack
	markerLabel.TextScaled = true
	markerLabel.Text = "MAIN BREAKER"
	markerLabel.Parent = marker
	breakerMarker = marker
	S.ClassService:FastHold(prompt, "technician", 0.8, function(player)
		if not S.GameManager:IsPlayerActive(player) or player:GetAttribute("Hidden") or MatchState.get("PowerOn") ~= false then
			return
		end
		-- the breaker is LOUD: a calculated risk (technicians know the trick)
		S.NoiseManager:Emit(breaker.Position, 0.55 * S.ClassService:Mod(player, "breakerNoise", 1), player, "Interact")
		AudioPlayer.play("PowerUp", breaker)
		self:RestorePower(player)
	end)
	-- Technician only: silence the alarm from the breaker panel
	local alarmPrompt = Instance.new("ProximityPrompt")
	alarmPrompt.Name = "AlarmPrompt"
	alarmPrompt.ActionText = "Silence alarm"
	alarmPrompt.ObjectText = "Technician"
	alarmPrompt.KeyboardKeyCode = Enum.KeyCode.R
	alarmPrompt.HoldDuration = 1.2
	alarmPrompt.MaxActivationDistance = 8
	alarmPrompt.RequiresLineOfSight = false
	alarmPrompt.Style = Enum.ProximityPromptStyle.Custom
	alarmPrompt.Exclusivity = Enum.ProximityPromptExclusivity.OnePerButton
	alarmPrompt.Enabled = false
	alarmPrompt.Parent = breaker
	alarmPromptRef = alarmPrompt
	alarmPrompt.Triggered:Connect(function(player)
		if not S.GameManager:IsPlayerActive(player) or player:GetAttribute("Hidden") then
			return
		end
		if not S.ClassService:Mod(player, "technician", false) then
			Net.fireClient("Notify", player, "Only a Technician knows how to silence the alarm.", "info", 2.5)
			return
		end
		self:SilenceAlarm(player)
	end)
end

return EventManager
