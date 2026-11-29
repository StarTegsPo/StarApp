--!strict
-- PlayerAnimator: procedural first-person body language for the local player
-- (no animation assets required; see ASSETS.md for optional upgrades).
--   sneak    -> camera lowers (crouch) and the walk animation slows down
--   fatigue  -> low stamina: heavy breathing sway, slower steps
--   landing  -> camera dips proportional to fall speed
--   pickup   -> quick reach-down dip when taking a product
--   pushing  -> camera leans slightly forward over the cart handle

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Net = require(Shared.Util.Net)
local AudioPlayer = require(Shared.Util.AudioPlayer)
local ClientState = require(script.Parent.Parent.ClientState)

local PlayerAnimator = {}

local player = Players.LocalPlayer
local offset = Vector3.zero
local dip = 0 -- transient downward dip (studs)
local fallSpeed = 0
local nextPant = 0
local connections: { RBXScriptConnection } = {}

local function hookCharacter(character: Model)
	for _, c in connections do
		c:Disconnect()
	end
	table.clear(connections)
	local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
	local root = character:WaitForChild("HumanoidRootPart", 10) :: BasePart?
	if not humanoid or not root then
		return
	end
	table.insert(connections, humanoid.StateChanged:Connect(function(_, new)
		if new == Enum.HumanoidStateType.Freefall then
			fallSpeed = 0
		elseif new == Enum.HumanoidStateType.Landed then
			dip = math.max(dip, math.clamp(fallSpeed / 60, 0.15, 1.2))
		end
	end))
	table.insert(connections, RunService.Heartbeat:Connect(function()
		fallSpeed = math.max(fallSpeed, -root.AssemblyLinearVelocity.Y)
	end))
end

function PlayerAnimator:Init() end

function PlayerAnimator:Start()
	player.CharacterAdded:Connect(hookCharacter)
	if player.Character then
		task.spawn(hookCharacter, player.Character)
	end
	Net.listen("PickupFx", function()
		dip = math.max(dip, 0.45)
	end)
	RunService.RenderStepped:Connect(function(dt)
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if not humanoid then
			return
		end
		local inMatch = ClientState.inMatch() and ClientState.isAlive()
		local mode = player:GetAttribute("MoveMode")
		local stamina = player:GetAttribute("Stamina") or 100
		local target = Vector3.zero
		if inMatch and not player:GetAttribute("Hidden") then
			if mode == "Sneak" then
				target += Vector3.new(0, -1.25, 0) -- crouched
			end
			if player:GetAttribute("Pushing") then
				target += Vector3.new(0, -0.25, -0.35) -- leaning over the handle
			end
			if stamina < 25 then
				local pant = math.sin(os.clock() * 6) * 0.08 * (1 - stamina / 25)
				target += Vector3.new(0, pant, 0)
				if os.clock() >= nextPant then
					nextPant = os.clock() + 1.4
					AudioPlayer.play("Breath", nil, 0.6 + (1 - stamina / 25) * 0.6)
				end
			end
		end
		dip = math.max(0, dip - dt * 2.4)
		offset = offset:Lerp(target - Vector3.new(0, dip, 0), math.clamp(dt * 9, 0, 1))
		humanoid.CameraOffset = offset
		-- note: step rate follows the server-set WalkSpeed through Roblox's default
		-- Animate script; dedicated crouch/tired animations need assets (ASSETS.md)
	end)
end

return PlayerAnimator
