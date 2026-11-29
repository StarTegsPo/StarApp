--!strict
-- UpgradeService: between-shift team upgrades (offer -> vote -> apply).

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local UpgradeConfig = require(Shared.Config.UpgradeConfig)
local Net = require(Shared.Util.Net)
local MatchState = require(script.Parent.MatchState)

local UpgradeService = {}
local S: any

local rng = Random.new()
local chosen: { string } = {}
local offer: { string } = {}
local votes: { [Player]: string } = {}
local voting = false

function UpgradeService:Reset()
	chosen, offer, votes, voting = {}, {}, {}, false
	MatchState.set("UpgradeMarkerRange", 1)
	MatchState.set("Upgrades", "")
end

function UpgradeService:Mod(key: string, default: number): number
	return UpgradeConfig.combine(chosen, key, default)
end

-- offer 3 upgrades the crew doesn't have yet
function UpgradeService:Offer(count: number?): { any }
	local pool = {}
	for _, u in UpgradeConfig.List do
		if not table.find(chosen, u.id) then
			table.insert(pool, u.id)
		end
	end
	offer, votes, voting = {}, {}, true
	for _ = 1, math.min(count or 3, #pool) do
		table.insert(offer, table.remove(pool, rng:NextInteger(1, #pool)) :: string)
	end
	local list = {}
	for _, id in offer do
		local u = UpgradeConfig.ById[id]
		table.insert(list, { id = u.id, name = u.name, description = u.description })
	end
	return list
end

function UpgradeService:Vote(player: Player, id: any)
	if voting and type(id) == "string" and table.find(offer, id) and S.GameManager:IsInMatch(player) then
		votes[player] = id
	end
end

function UpgradeService:Resolve(): any?
	voting = false
	local winner = UpgradeConfig.tally(offer, votes)
	offer, votes = {}, {}
	if not winner then
		return nil
	end
	table.insert(chosen, winner)
	MatchState.set("UpgradeMarkerRange", self:Mod("markerRange", 1))
	MatchState.set("Upgrades", table.concat(chosen, ","))
	return UpgradeConfig.ById[winner]
end

function UpgradeService:Init(services)
	S = services
end

function UpgradeService:Start()
	Net.on("VoteUpgrade", function(player, id)
		self:Vote(player, id)
	end)
	self:Reset()
end

return UpgradeService
