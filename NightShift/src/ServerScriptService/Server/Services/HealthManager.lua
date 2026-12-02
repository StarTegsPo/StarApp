--!strict
-- HealthManager: lives (not hit points). Each player has GameConfig.StartingLives.
-- A monster hit removes exactly one life, grants a short invulnerability window,
-- makes the victim drop everything they carry and scream (noise!).
-- At 0 lives the player dies and becomes a spectator.

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local GameConfig = require(Shared.Config.GameConfig)
local NoiseConfig = require(Shared.Config.NoiseConfig)
local Net = require(Shared.Util.Net)
local AudioPlayer = require(Shared.Util.AudioPlayer)

local HealthManager = {}
local S: any

local invulnerableUntil: { [Player]: number } = {}
local livesLostThisDay: { [Player]: number } = {}

function HealthManager:Init(services)
	S = services
end

function HealthManager:Start() end

function HealthManager:Setup(player: Player, lives: number)
	player:SetAttribute("MaxLives", lives)
	player:SetAttribute("Lives", lives)
	player:SetAttribute("Alive", true)
	player:SetAttribute("Spectating", false)
	invulnerableUntil[player] = 0
	livesLostThisDay[player] = 0
end

function HealthManager:Clear(player: Player)
	player:SetAttribute("Lives", nil)
	player:SetAttribute("MaxLives", nil)
	player:SetAttribute("Alive", nil)
	player:SetAttribute("Spectating", nil)
	invulnerableUntil[player] = nil
	livesLostThisDay[player] = nil
end

function HealthManager:IsInvulnerable(player: Player): boolean
	return os.clock() < (invulnerableUntil[player] or 0)
end

function HealthManager:GrantInvulnerability(player: Player, seconds: number)
	invulnerableUntil[player] = math.max(invulnerableUntil[player] or 0, os.clock() + seconds)
end

function HealthManager:GetLives(player: Player): number
	return player:GetAttribute("Lives") or 0
end

function HealthManager:LivesLostToday(player: Player): number
	return livesLostThisDay[player] or 0
end

function HealthManager:ResetDayCounters()
	for player in livesLostThisDay do
		livesLostThisDay[player] = 0
	end
end

-- Returns true when the hit landed.
function HealthManager:Damage(player: Player, source: string, fromPosition: Vector3?): boolean
	if not player:GetAttribute("Alive") or self:IsInvulnerable(player) then
		return false
	end
	local lives = math.max(0, self:GetLives(player) - 1)
	player:SetAttribute("Lives", lives)
	livesLostThisDay[player] = (livesLostThisDay[player] or 0) + 1
	invulnerableUntil[player] = os.clock() + GameConfig.InvulnerableAfterHit
	S.DataManager:AddStat(player, "livesLost", 1)

	local root = S.CharacterService:GetRoot(player)
	if root then
		-- the scream is loud: it can draw the monster back
		S.NoiseManager:Emit(root.Position, NoiseConfig.Impulses.Damage, player, "Body")
		AudioPlayer.play("Damage", root)
	end
	S.CartManager:ReleaseByPlayer(player)
	S.ProductManager:DropAll(player)
	local knockback = if root and fromPosition then (root.Position - fromPosition) * Vector3.new(1, 0, 1) else Vector3.zero
	Net.fireClient("Damage", player, lives, player:GetAttribute("MaxLives") or GameConfig.StartingLives, if knockback.Magnitude > 0.1 then knockback.Unit else Vector3.zero)

	local others = {}
	for _, p in S.GameManager:GetMatchPlayers() do
		if p ~= player then
			table.insert(others, p)
		end
	end
	if lives <= 0 then
		self:Kill(player, if source == "Monster" then "Caught by The Stocker" else source, fromPosition)
		Net.fireClients("Notify", others, player.DisplayName .. " didn't make it...", "danger", 4)
	else
		Net.fireClients("Notify", others, player.DisplayName .. " was caught! (" .. lives .. " lives left)", "warning", 3)
		if GameConfig.RespawnOnHit and source == "Monster" then
			-- caught but not dead: black-out, wake up at the entrance, cart comes along
			Net.fireClient("Transition", player, "CAUGHT", string.format("Back at the entrance · %d lives left", lives), GameConfig.RespawnDelay + 0.6)
			S.MonsterAI:ForgetPlayer(player)
			task.delay(GameConfig.RespawnDelay, function()
				if player.Parent and player:GetAttribute("Alive") and S.GameManager:IsInMatch(player) then
					S.HidingManager:ForceExit(player, "reset")
					S.GameManager:RespawnInStore(player)
					S.FlashlightManager:Reset(player)
					S.MovementManager:ResetStamina(player)
					invulnerableUntil[player] = os.clock() + GameConfig.InvulnerableAfterHit
					task.wait(0.3)
					S.CartManager:ReturnOwnedCart(player)
				end
			end)
		end
	end
	if source == "Monster" then
		S.GameManager:RecordStat(player, "hits", 1)
	end
	return true
end

function HealthManager:Kill(player: Player, cause: string?, fromPosition: Vector3?)
	if not player:GetAttribute("Alive") then
		return -- already dead: never run the death sequence twice
	end
	player:SetAttribute("Lives", 0)
	player:SetAttribute("Alive", false)
	player:SetAttribute("Spectating", true)
	S.DataManager:AddStat(player, "deaths", 1)
	S.HidingManager:ForceExit(player, "death")
	S.FlashlightManager:ForceOff(player)
	S.MonsterAI:ForgetPlayer(player)
	Net.fireClient("Died", player, {
		cause = cause or "The Stocker",
		monsterPosition = fromPosition,
		day = S.MatchState.get("Day"),
		livesLost = player:GetAttribute("MaxLives") or 5,
		products = S.ProductManager:PickedBy(player),
	})
	local root = S.CharacterService:GetRoot(player)
	if root then
		AudioPlayer.play("Death", root)
	end
	-- leave the body for a moment, then remove the character (spectator mode)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		-- the client owns its character physics: it plays the collapse itself (CameraController)
		humanoid.WalkSpeed = 0
		humanoid.JumpPower = 0
	end
	task.delay(2.5, function()
		if player.Parent and player.Character == character and not player:GetAttribute("Alive") then
			S.CharacterService:Despawn(player)
		end
	end)
	S.GameManager:OnPlayerDied(player)
end

-- Between days: heal survivors, revive the dead.
function HealthManager:ApplyDayRecovery(player: Player, difficulty: any)
	local maxLives = player:GetAttribute("MaxLives") or GameConfig.StartingLives
	if player:GetAttribute("Alive") then
		local lives = math.min(maxLives, self:GetLives(player) + difficulty.livesRestoredPerDay)
		player:SetAttribute("Lives", lives)
	elseif difficulty.reviveLives > 0 then
		player:SetAttribute("Alive", true)
		player:SetAttribute("Spectating", false)
		player:SetAttribute("Lives", math.min(maxLives, difficulty.reviveLives))
	end
	invulnerableUntil[player] = 0
end

return HealthManager
