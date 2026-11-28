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
local scheduled: { { time: number, kind: string } } = {}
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
	self:Broadcast("PowerRestored", { by = if byPlayer then byPlayer.DisplayName else nil })
	if byPlayer then
		Net.fireClients("Notify", S.GameManager:GetMatchPlayers(), byPlayer.DisplayName .. " restored the power", "success", 3)
	end
end

function EventManager:Flicker()
	local fixtures = S.Layout.lightFixtures
	if #fixtures == 0 then
		return
	end
	local center = fixtures[rng:NextInteger(1, #fixtures)].Position
	self:Broadcast("Flicker", { center = center, radius = 130, duration = rng:NextNumber(6, 12) })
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
	local closed = S.HazardManager:CloseRandomShutters(dayConfig.closedPassages)
	if closed > 0 then
		task.delay(3, function()
			Net.fireClients("Notify", S.GameManager:GetMatchPlayers(), closed .. " passage(s) have been sealed tonight. Find another way.", "info", 4)
		end)
	end
	-- pool of possible events grows with the day
	local pool = { "Flicker", "StorageNoise", "Intercom" }
	if dayIndex >= 2 then
		table.insert(pool, "PowerOutage")
		table.insert(pool, "Alarm")
	end
	if dayIndex >= 4 then
		table.insert(pool, "PowerOutage")
		table.insert(pool, "StorageNoise")
	end
	scheduled = {}
	local count = dayConfig.events + 1 -- +1 flavor intercom
	local window = math.max(60, dayLength - 90)
	for i = 1, count do
		local kind = if i == count then "Intercom" else pool[rng:NextInteger(1, #pool)]
		table.insert(scheduled, { time = 45 + rng:NextNumber(0, window), kind = kind })
	end
	table.sort(scheduled, function(a, b)
		return a.time < b.time
	end)
end

-- called every second by RoundManager with the elapsed day time
function EventManager:Tick(elapsed: number)
	if not running then
		return
	end
	while scheduled[1] and scheduled[1].time <= elapsed do
		local event = table.remove(scheduled, 1) :: { time: number, kind: string }
		local ok, err = pcall(function()
			if event.kind == "PowerOutage" then
				self:PowerOutage(rng:NextNumber(35, 55))
			elseif event.kind == "Flicker" then
				self:Flicker()
			elseif event.kind == "StorageNoise" then
				self:StorageNoise()
			elseif event.kind == "Alarm" then
				self:Alarm(rng:NextNumber(12, 18))
			elseif event.kind == "Intercom" then
				self:Intercom()
			end
		end)
		if not ok then
			warn("[EventManager] event failed: " .. tostring(err))
		end
	end
end

function EventManager:StopDay()
	running = false
	scheduled = {}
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
		if not S.GameManager:IsPlayerActive(player) then
			return
		end
		-- the breaker is LOUD: a calculated risk
		S.NoiseManager:Emit(breaker.Position, 0.55, player, "Interact")
		AudioPlayer.play("PowerUp", breaker)
		self:RestorePower(player)
	end)
end

return EventManager
