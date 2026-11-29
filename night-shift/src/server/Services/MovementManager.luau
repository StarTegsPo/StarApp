--!strict
-- MovementManager: server-authoritative movement speeds + stamina.
-- The client only tells the server which mode it WANTS (Sneak / Walk / Run);
-- the server decides the WalkSpeed (stamina, pushing a cart, hidden, dead).
-- Holding Run long enough turns into a Sprint (fastest + loudest).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local GameConfig = require(Shared.Config.GameConfig)
local Net = require(Shared.Util.Net)

local MovementManager = {}
local S: any

local MODES = { Sneak = true, Walk = true, Run = true }
local M = GameConfig.Movement

type MoveState = { mode: string, runSince: number?, stamina: number, exhausted: boolean }
local states: { [Player]: MoveState } = {}

local function get(player: Player): MoveState
	local st = states[player]
	if not st then
		st = { mode = "Walk", runSince = nil, stamina = M.StaminaMax, exhausted = false }
		states[player] = st
	end
	return st
end

function MovementManager:ResetStamina(player: Player)
	local st = get(player)
	st.stamina = M.StaminaMax
	st.exhausted = false
	st.mode = "Walk"
	st.runSince = nil
	player:SetAttribute("Stamina", M.StaminaMax)
	player:SetAttribute("MoveMode", "Walk")
end

local accumulator = 0
local function step(dt: number)
	local t = os.clock()
	for _, player in Players:GetPlayers() do
		local humanoid = S.CharacterService:GetHumanoid(player)
		if not humanoid then
			continue
		end
		local st = get(player)
		local inMatch = S.GameManager:IsInMatch(player)
		local speed = M.Walk
		local moveMode = st.mode
		local root = S.CharacterService:GetRoot(player)
		local moving = false
		if root then
			local v = root.AssemblyLinearVelocity
			moving = Vector3.new(v.X, 0, v.Z).Magnitude > 2
		end
		if not inMatch then
			-- lobby: relaxed movement, no stamina
			speed = if st.mode == "Run" then 20 elseif st.mode == "Sneak" then M.Sneak else 14
		elseif player:GetAttribute("Hidden") or not player:GetAttribute("Alive") then
			speed = 0
		else
			if st.mode == "Sneak" then
				speed = M.Sneak
				st.runSince = nil
			elseif st.mode == "Run" and not st.exhausted and moving then
				st.runSince = st.runSince or t
				if t - (st.runSince :: number) >= M.SprintAfter then
					speed = M.Sprint
					moveMode = "Sprint"
					st.stamina -= M.SprintDrain * dt * S.ClassService:Mod(player, "staminaDrain", 1)
				else
					speed = M.Run
					st.stamina -= M.RunDrain * dt * S.ClassService:Mod(player, "staminaDrain", 1)
				end
				if st.stamina <= 0 then
					st.stamina = 0
					st.exhausted = true
					Net.fireClient("Notify", player, "You're out of breath...", "warning", 2)
				end
			else
				speed = M.Walk
				if st.mode == "Run" and st.exhausted then
					moveMode = "Exhausted"
				elseif st.mode ~= "Run" then
					st.runSince = nil
				end
			end
			if moveMode ~= "Sprint" and (st.mode ~= "Run" or st.exhausted or not moving) then
				st.stamina = math.min(M.StaminaMax, st.stamina + M.StaminaRegen * dt * (if st.mode == "Sneak" then 1.3 else 1) * S.ClassService:Mod(player, "staminaRegen", 1) * S.UpgradeService:Mod("staminaRegen", 1))
			end
			if st.exhausted and st.stamina >= M.ExhaustedThreshold then
				st.exhausted = false
			end
			if player:GetAttribute("Pushing") then
				local load = player:GetAttribute("CartLoad") or 0
				speed *= M.PushMultiplier * (1 - 0.18 * load) * S.ClassService:Mod(player, "cartSpeed", 1)
			end
			if S.MatchState.get("Phase") ~= "Day" then
				speed = math.min(speed, M.Walk)
			end
		end
		if math.abs(humanoid.WalkSpeed - speed) > 0.01 then
			humanoid.WalkSpeed = speed
		end
		local roundedStamina = math.floor(st.stamina + 0.5)
		if player:GetAttribute("Stamina") ~= roundedStamina then
			player:SetAttribute("Stamina", roundedStamina)
		end
		if player:GetAttribute("MoveMode") ~= moveMode then
			player:SetAttribute("MoveMode", moveMode)
		end
	end
end

function MovementManager:Init(services)
	S = services
end

function MovementManager:Start()
	Net.on("SetMovement", function(player, mode)
		if type(mode) ~= "string" or not MODES[mode] then
			return
		end
		local st = get(player)
		if st.mode ~= mode then
			st.mode = mode
			if mode ~= "Run" then
				st.runSince = nil
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
	end)
	RunService.Heartbeat:Connect(function(dt)
		accumulator += dt
		if accumulator >= 0.1 then
			local elapsed = accumulator
			accumulator = 0
			step(elapsed)
		end
	end)
end

return MovementManager
