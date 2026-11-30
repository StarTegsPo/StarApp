--!strict
-- SignalService: quick team signals (DANGER / FOUND / HELP / DONE).
-- The server stamps the position (the sender's own position: nobody can
-- mark a spot they never were at), rate-limits (Net) and sends it ONLY to
-- the sender's crew. A signal is a gesture, not a shout: it is silent for
-- the creature. Voice chat stays Roblox's own system - nothing here records
-- or relays audio.

local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Net = require(Shared.Util.Net)
local MatchState = require(script.Parent.MatchState)

local SignalService = {}
local S: any

SignalService.Kinds = { Danger = true, Found = true, Help = true, Done = true }
local COOLDOWN = 2.5
local lastSent: { [Player]: number } = {}

function SignalService:Send(player: Player, kind: any): boolean
	if type(kind) ~= "string" or not SignalService.Kinds[kind] then
		return false
	end
	if not S.GameManager:IsPlayerActive(player) or MatchState.get("Phase") ~= "Day" then
		return false
	end
	local t = os.clock()
	if t - (lastSent[player] or -math.huge) < COOLDOWN then
		return false
	end
	local root = S.CharacterService:GetRoot(player)
	if not root then
		return false
	end
	lastSent[player] = t
	S.DataManager:AddStat(player, "signalsSent", 1)
	Net.fireClients("Signal", S.GameManager:GetMatchPlayers(), player.DisplayName, kind, root.Position)
	return true
end

function SignalService:Init(services)
	S = services
end

function SignalService:Start()
	Net.on("TeamSignal", function(player, kind)
		self:Send(player, kind)
	end)
	Players.PlayerRemoving:Connect(function(player)
		lastSent[player] = nil
	end)
end

return SignalService
