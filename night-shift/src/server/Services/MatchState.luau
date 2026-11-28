--!strict
-- MatchState: replicated match state stored as attributes on
-- ReplicatedStorage.MatchState (cheap, automatic replication to every client).
--
-- Attributes:
--   Phase          "Lobby" | "Intro" | "Day" | "Results" | "Victory" | "Defeat"
--   Day, MaxDays, Quota, Collected, TimeLeft, DayTime, Difficulty
--   Required       JSON [{id, need, have, carried}]
--   QuotaComplete, Frenzy, PowerOn, Alarm, MonsterState, PlayersAlive, PlayersTotal

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MatchState = {}

local folder: Folder = (function()
	local existing = ReplicatedStorage:FindFirstChild("MatchState")
	if existing and existing:IsA("Folder") then
		return existing
	end
	local f = Instance.new("Folder")
	f.Name = "MatchState"
	f.Parent = ReplicatedStorage
	return f
end)()

local DEFAULTS = {
	Phase = "Lobby",
	Day = 0,
	MaxDays = 5,
	Quota = 0,
	Collected = 0,
	TimeLeft = 0,
	DayTime = 0,
	Difficulty = "Normal",
	Required = "[]",
	QuotaComplete = false,
	Frenzy = false,
	PowerOn = true,
	Alarm = false,
	MonsterState = "PATROL",
	PlayersAlive = 0,
	PlayersTotal = 0,
	MatchActive = false,
	PAMusic = false,
	InCart = 0,
	Objective = "",
	LightingState = "Normal",
	Escape = false,
	Tension = 0,
}

function MatchState.folder(): Folder
	return folder
end

function MatchState.set(key: string, value: any)
	if folder:GetAttribute(key) ~= value then
		folder:SetAttribute(key, value)
	end
end

function MatchState.get(key: string): any
	return folder:GetAttribute(key)
end

function MatchState.setRequired(list: { any })
	MatchState.set("Required", HttpService:JSONEncode(list))
end

function MatchState.reset()
	for key, value in DEFAULTS do
		folder:SetAttribute(key, value)
	end
end

MatchState.reset()

return MatchState
