--!strict
-- ShiftDirector: makes every shift different, on top of the existing event
-- engine (EventManager keeps running the timed events inside a day).
--
--   * conditions voted by the crew in the lobby (ShiftConditions, at most 2)
--     stay active for the whole run
--   * every day it may roll ONE incident (seeded, compatible with the
--     voted conditions): a validated layout change, a broken freezer, a
--     restless creature...
--   * it exposes the combined effect values to the other systems
--     (Value(key, default)) - quota, time, lights, noise, hearing...
--   * storm weather: the server owns the thunder (it masks the crew's noise
--     for a moment, so it must be authoritative)
--   * everything it creates is removed at the end of the day
--
-- MatchState: Conditions (JSON list of today's ids), Weather, NoMusic, Seed

local Players = game:GetService("Players")
local HttpService = game:GetService("HttpService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local ShiftConditions = require(Shared.Config.ShiftConditions)
local MapLayout = require(Shared.Config.MapLayout)
local Net = require(Shared.Util.Net)
local AudioPlayer = require(Shared.Util.AudioPlayer)
local MatchState = require(script.Parent.MatchState)
local MapVariation = require(script.Parent.Parent.World.MapVariation)
local RoomDressing = require(script.Parent.Parent.World.RoomDressing)
local CollectionService = game:GetService("CollectionService")

local ShiftDirector = {}
local S: any

local voted: { string } = {} -- for the whole run
local today: { string } = {} -- voted + today's incident
local incident: string? = nil
local seed = 0
local dayToken = 0
local dayFolder: Folder? = nil
local thunderMaskUntil = 0
local maskZones: { { position: Vector3, radius: number, multiplier: number } } = {}

local function now(): number
	return os.clock()
end

local function publish()
	MatchState.set("Conditions", HttpService:JSONEncode(today))
	MatchState.set("Weather", ShiftConditions.value(today, "weather", "Clear"))
	MatchState.set("NoMusic", ShiftConditions.value(today, "noMusic", false) == true)
	MatchState.set("Seed", seed)
end

-- called by GameManager when a run starts
function ShiftDirector:SetConditions(list: any, runSeed: number?)
	voted = ShiftConditions.sanitize(list)
	today = table.clone(voted)
	incident = nil
	seed = runSeed or math.floor(os.clock() * 1000) % 2147483
	publish()
	if #voted > 0 then
		local names = {}
		for _, id in voted do
			table.insert(names, (ShiftConditions.get(id) :: any).name)
		end
		print("[ShiftDirector] run conditions: " .. table.concat(names, ", ") .. " (seed " .. seed .. ")")
	end
end

function ShiftDirector:GetConditions(): { string }
	return table.clone(voted)
end

function ShiftDirector:GetToday(): { string }
	return table.clone(today)
end

function ShiftDirector:GetIncident(): string?
	return incident
end

function ShiftDirector:GetSeed(): number
	return seed
end

function ShiftDirector:Value(key: string, default: any): any
	return ShiftConditions.value(today, key, default)
end

function ShiftDirector:RewardBonus(): number
	return ShiftConditions.rewardBonus(today)
end

-- multiplier on a player's movement noise at a position (thunder, freezer hum)
function ShiftDirector:NoiseMask(position: Vector3?): number
	local multiplier = 1
	if now() < thunderMaskUntil then
		multiplier *= 0.45
	end
	if position then
		for _, zone in maskZones do
			if (zone.position - position).Magnitude <= zone.radius then
				multiplier *= zone.multiplier
			end
		end
	end
	return multiplier
end

----------------------------------------------------------------------
-- day lifecycle
----------------------------------------------------------------------
-- before the day's systems start (quota / time / batteries read Value())
function ShiftDirector:BeginDay(dayIndex: number, difficulty: any)
	self:EndDay()
	dayToken += 1
	local rng = Random.new(seed + dayIndex * 7919)
	incident = ShiftConditions.rollIncident(voted, dayIndex, rng:NextNumber(), rng:NextNumber())
	-- Nightmare's director: incidents every day (still compatible, still fair)
	if not incident and difficulty and difficulty.advanced then
		incident = ShiftConditions.rollIncident(voted, dayIndex, 0, rng:NextNumber())
	end
	today = table.clone(voted)
	if incident then
		table.insert(today, incident)
	end
	publish()
end

local function folder(): Folder
	if dayFolder and dayFolder.Parent then
		return dayFolder
	end
	local f = Instance.new("Folder")
	f.Name = "ShiftVariation"
	f.Parent = workspace
	dayFolder = f
	return f
end

local function nightDelivery(dayIndex: number, token: number)
	local layout = S.Layout
	local store = workspace:FindFirstChild("Supermarket")
	if not store then
		return
	end
	local ok, err = pcall(function()
		local started = os.clock()
		local boxes = MapVariation.collectBoxes(store)
		local req = MapVariation.requirements(layout, workspace:FindFirstChild("ProductSpawns"))
		local protected = {
			{ lo = Vector3.new(-80, 0, 400), hi = Vector3.new(80, 10, 500) }, -- exit + spawn
			{ lo = Vector3.new(MapLayout.CheckoutZone.min.X, 0, MapLayout.CheckoutZone.min.Y), hi = Vector3.new(MapLayout.CheckoutZone.max.X, 10, MapLayout.CheckoutZone.max.Y) },
		}
		local kept, log = MapVariation.plan(seed + dayIndex, MapVariation.candidates(layout), boxes, req, 6, protected, function()
			task.wait() -- one validation per frame: no server hitch
		end)
		if dayToken ~= token then
			return -- the day ended meanwhile
		end
		local rng = Random.new(seed + dayIndex)
		for _, c in kept do
			MapVariation.buildStack(folder(), c, rng)
		end
		print(string.format("[ShiftDirector] night delivery: %d stacks placed (seed %d, %.0f ms, %d checks)", #kept, seed + dayIndex, (os.clock() - started) * 1000, #log))
	end)
	if not ok then
		-- safe default: no variation at all
		warn("[ShiftDirector] layout variation failed, using the default store: " .. tostring(err))
		if dayFolder then
			dayFolder:ClearAllChildren()
		end
	end
end

local function freezerFailure(token: number)
	-- the loudest spot of the cold wing: a rattling compressor unit
	local zone = nil
	for _, z in MapLayout.Zones do
		if z.id == "ColdWing" then
			zone = z
		end
	end
	if not zone then
		return
	end
	local rng = Random.new(seed + 31)
	local position = Vector3.new((zone.min.X + zone.max.X) / 2 + 8, 3, rng:NextNumber(zone.min.Y + 60, zone.max.Y - 60))
	local unit = Instance.new("Part")
	unit.Name = "BrokenCompressor"
	unit.Size = Vector3.new(3, 4, 3)
	unit.CFrame = CFrame.new(position)
	unit.Material = Enum.Material.DiamondPlate
	unit.Color = Color3.fromRGB(120, 130, 140)
	unit.Anchored = true
	unit.CanCollide = false -- decoration: must not block the corridor
	unit.Parent = folder()
	local steam = Instance.new("ParticleEmitter")
	steam.Name = "Steam"
	steam.Rate = 6
	steam.Lifetime = NumberRange.new(2, 3.5)
	steam.Speed = NumberRange.new(1.5, 3)
	steam.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 5) })
	steam.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 1) })
	steam.Color = ColorSequence.new(Color3.fromRGB(220, 230, 240))
	steam.Parent = unit
	CollectionService:AddTag(steam, "QualityParticles") -- off on Low graphics
	-- the hum: a spatial ambience source played by the clients' AmbienceController
	local hum = RoomDressing.emitter(folder(), position + Vector3.new(0, 2, 0), "FridgeHum", 45)
	hum:SetAttribute("Volume", 1.6)
	-- the hum covers footsteps near it...
	table.insert(maskZones, { position = position, radius = 28, multiplier = 0.6 })
	-- ...and it is a REAL sound: the creature hears the clatter and keeps
	-- checking on it (mechanical, repetitive: it gets used to it)
	task.spawn(function()
		while dayToken == token and unit.Parent do
			task.wait(rng:NextNumber(9, 15))
			if dayToken ~= token or not unit.Parent then
				break
			end
			if MatchState.get("Phase") == "Day" then
				S.NoiseManager:Emit(position, 0.38, nil, "Mechanical")
				AudioPlayer.play("CanCrash", unit, 0.25)
			end
		end
	end)
end

local function storm(token: number)
	local rng = Random.new(seed + 77)
	task.spawn(function()
		while dayToken == token do
			task.wait(rng:NextNumber(24, 48))
			if dayToken ~= token then
				break
			end
			if MatchState.get("Phase") == "Day" and MatchState.get("PowerOn") ~= false then
				thunderMaskUntil = now() + 3
				S.EventManager:Broadcast("Thunder", { mask = 3 })
			end
		end
	end)
end

-- after the store is reset for the day, before the crew is placed
function ShiftDirector:ApplyWorld(dayIndex: number)
	local token = dayToken
	if incident == "NightDelivery" then
		-- generated in the background during the intro (black screen)
		task.spawn(nightDelivery, dayIndex, token)
	elseif incident == "FreezerFailure" then
		freezerFailure(token)
	end
	if ShiftConditions.value(today, "weather", "Clear") == "Storm" then
		storm(token)
	end
end

-- when the shift goes live (Phase = Day)
function ShiftDirector:StartDay(players: { Player })
	if incident == "Restless" then
		S.MonsterAI:SetModifier("restless", true)
	end
	if incident then
		local c = ShiftConditions.get(incident) :: any
		task.delay(4, function()
			Net.fireClients("Notify", S.GameManager:GetMatchPlayers(), "TONIGHT: " .. c.name .. " - " .. c.short, "event", 6)
		end)
	end
	local _ = players
end

function ShiftDirector:EndDay()
	dayToken += 1
	if incident == "Restless" and S and S.MonsterAI then
		S.MonsterAI:SetModifier("restless", false)
	end
	maskZones = {}
	thunderMaskUntil = 0
	if dayFolder then
		dayFolder:Destroy()
		dayFolder = nil
	end
end

-- end of the run
function ShiftDirector:Reset()
	self:EndDay()
	voted, today, incident = {}, {}, nil
	MatchState.set("Conditions", "[]")
	MatchState.set("Weather", "Clear")
	MatchState.set("NoMusic", false)
end

function ShiftDirector:Init(services)
	S = services
end

function ShiftDirector:Start()
	local _ = Players
end

return ShiftDirector
