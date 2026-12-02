--!strict
-- ClassService: the equipped class (bought + equipped in the shop) and
-- class-specific server logic.
-- Other systems call ClassService:Mod(player, key, default).

local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local ClassConfig = require(Shared.Config.ClassConfig)
local ShopConfig = require(Shared.Config.ShopConfig)
local MapLayout = require(Shared.Config.MapLayout)
local Net = require(Shared.Util.Net)

local ClassService = {}
local S: any

function ClassService:Get(player: Player): string
	local id = player:GetAttribute("Class")
	return if ClassConfig.isValid(id) then id else "Universal"
end

function ClassService:Mod(player: Player, key: string, default: any): any
	return ClassConfig.mod(self:Get(player), key, default)
end

function ClassService:Select(player: Player, classId: any)
	if not ClassConfig.isValid(classId) then
		return
	end
	if S.GameManager:IsInMatch(player) then
		Net.fireClient("Notify", player, "You can't change class during a shift.", "info", 2)
		return
	end
	if not S.DataManager:IsReady(player) then
		Net.fireClient("Notify", player, "Your profile is still loading.", "info", 2)
		return
	end
	-- classes are bought in the shop: equipping goes through the inventory
	S.ShopService:Action(player, "Equip", ShopConfig.classItemId(classId))
end

-- called by ShopService after a class was bought / equipped
function ClassService:Apply(player: Player, classId: string)
	if not ClassConfig.isValid(classId) or not S.DataManager:Owns(player, ShopConfig.classItemId(classId)) then
		return
	end
	player:SetAttribute("Class", classId)
	S.DataManager:SetClass(player, classId)
	S.LobbyManager:MarkDirty()
end

-- Observer intel: what the creature is doing and roughly where. Distance is
-- rounded and direction coarse, so it informs decisions without giving a radar.
local STATE_TEXT = {
	IDLE = "is standing still",
	PATROL = "is patrolling",
	LISTENING = "has stopped to listen",
	INVESTIGATE = "is investigating a sound",
	SEARCHING = "is searching",
	CHASE = "is HUNTING someone",
	ATTACK = "is attacking",
	RECOVER = "is recovering",
	RETURN = "is wandering off",
	LOSING_TARGET = "lost its prey",
	SUSPICIOUS = "heard something faint",
}

local function compass(delta: Vector3): string
	local angle = math.deg(math.atan2(delta.X, -delta.Z)) % 360
	local names = { "N", "NE", "E", "SE", "S", "SW", "W", "NW" }
	return names[(math.floor((angle + 22.5) / 45) % 8) + 1]
end

function ClassService:IntelFor(player: Player): string
	local position = S.MonsterAI:GetPosition()
	local root = S.CharacterService:GetRoot(player)
	if not position or not root then
		return ""
	end
	local zone = MapLayout.zoneAt(position)
	local delta = position - root.Position
	local distance = math.floor(delta.Magnitude / 3.57 / 10 + 0.5) * 10 -- metres, rounded to 10
	return string.format("IT %s · %s · ~%dm %s", STATE_TEXT[S.MonsterAI:GetState()] or "is somewhere", if zone then zone.displayName else "?", distance, compass(delta))
end

-- Class-aware hold time on ONE prompt: everyone completes it after the
-- normal HoldDuration; players with `modKey` complete it after `fastSeconds`.
-- Runs on the server (PromptButtonHoldBegan/Ended), so it can't be spoofed.
function ClassService:FastHold(prompt: ProximityPrompt, modKey: string, fastSeconds: number, callback: (Player) -> ())
	local holding: { [Player]: number } = {}
	prompt.PromptButtonHoldBegan:Connect(function(player)
		if not self:Mod(player, modKey, false) then
			return
		end
		local token = os.clock()
		holding[player] = token
		task.delay(fastSeconds, function()
			if holding[player] == token then
				holding[player] = nil
				callback(player)
			end
		end)
	end)
	prompt.PromptButtonHoldEnded:Connect(function(player)
		holding[player] = nil
	end)
	prompt.Triggered:Connect(function(player)
		if holding[player] == nil and self:Mod(player, modKey, false) then
			return -- already completed by the fast path
		end
		holding[player] = nil
		callback(player)
	end)
end

function ClassService:Init(services)
	S = services
end

function ClassService:Start()
	Net.on("SelectClass", function(player, classId)
		self:Select(player, classId)
	end)
	-- restore the saved class only once the REAL profile is loaded
	S.DataManager.ProfileReady:Connect(function(player, _state)
		local profile = S.DataManager:Get(player)
		local classId = if profile and ClassConfig.isValid(profile.class) then profile.class else "Universal"
		if not S.DataManager:Owns(player, ShopConfig.classItemId(classId)) then
			classId = "Universal" -- old saves: a class picked for free before classes were sold
		end
		player:SetAttribute("Class", classId)
		S.LobbyManager:MarkDirty()
	end)
	Players.PlayerAdded:Connect(function(player)
		player:SetAttribute("Class", "Universal") -- placeholder until the profile is ready
	end)
	task.spawn(function()
		while true do
			task.wait(2.5)
			if S.MonsterAI:IsActive() then
				for _, player in S.GameManager:GetAlivePlayers() do
					if self:Mod(player, "intel", false) then
						player:SetAttribute("Intel", self:IntelFor(player))
					end
				end
			end
		end
	end)
end

return ClassService
