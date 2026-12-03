--!strict
-- CharacterService: manual character spawning (Players.CharacterAutoLoads is off).
-- Characters are loaded only when the game needs them: in the lobby, at the
-- start of a day, or when a player falls out of the world.

local Players = game:GetService("Players")
local GameConfig = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Config.GameConfig)

local CharacterService = {}
local S: any

local spawning: { [Player]: boolean } = {}

local function setCollisionGroup(character: Model)
	for _, d in character:GetDescendants() do
		if d:IsA("BasePart") then
			d.CollisionGroup = "Player"
		end
	end
	character.DescendantAdded:Connect(function(d)
		if d:IsA("BasePart") then
			d.CollisionGroup = "Player"
		end
	end)
end

function CharacterService:Init(services)
	S = services
end

function CharacterService:Start()
	Players.PlayerRemoving:Connect(function(player)
		spawning[player] = nil
	end)
end

-- Loads a fresh character and places it at `cframe`. Yields. Returns the character or nil.
function CharacterService:Spawn(player: Player, cframe: CFrame): Model?
	if not player.Parent or spawning[player] then
		return nil
	end
	spawning[player] = true
	local ok, err = pcall(function()
		player:LoadCharacter()
	end)
	spawning[player] = nil
	if not ok then
		warn("[CharacterService] LoadCharacter failed for " .. player.Name .. ": " .. tostring(err))
		return nil
	end
	local character = player.Character
	if not character then
		return nil
	end
	local root = character:WaitForChild("HumanoidRootPart", 5) :: BasePart?
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not root or not humanoid then
		return nil
	end
	setCollisionGroup(character)
	humanoid.BreakJointsOnDeath = false
	-- no jumping in NIGHT SHIFT (GameConfig.Movement.JumpPower = 0): power 0
	-- also hides the mobile jump button; the state is disabled on both sides
	humanoid.UseJumpPower = true
	humanoid.JumpPower = GameConfig.Movement.JumpPower
	if GameConfig.Movement.JumpPower <= 0 then
		humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, false)
	end
	-- never let Roblox respawn logic / fall damage interfere; lives are handled by HealthManager
	humanoid.MaxHealth = 100
	humanoid.Health = 100
	S.NoiseManager:IgnoreMovement(player)
	character:PivotTo(cframe)
	-- falling out of the map is not a death: put the player back
	humanoid.Died:Connect(function()
		task.wait(1.5)
		if player.Parent and player.Character == character then
			if S.GameManager:IsInMatch(player) and player:GetAttribute("Alive") then
				S.GameManager:RespawnInStore(player)
			elseif not S.GameManager:IsInMatch(player) then
				S.GameManager:SendToLobby(player)
			end
		end
	end)
	return character
end

function CharacterService:Despawn(player: Player)
	local character = player.Character
	if character then
		player.Character = nil
		character:Destroy()
	end
end

function CharacterService:GetRoot(player: Player): BasePart?
	local character = player.Character
	if not character then
		return nil
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root
	end
	return nil
end

function CharacterService:GetHumanoid(player: Player): Humanoid?
	local character = player.Character
	if not character then
		return nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.Health > 0 then
		return humanoid
	end
	return nil
end

return CharacterService
