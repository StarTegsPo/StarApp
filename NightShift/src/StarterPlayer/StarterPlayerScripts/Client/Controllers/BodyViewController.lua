--!strict
-- BodyViewController: in the locked first-person view of a shift you see your
-- own ARMS and LEGS (looking down at your feet / hands on the cart handle).
-- Roblox's camera hides the whole character in first person by writing
-- LocalTransparencyModifier = 1 every frame; this runs right after the camera
-- and shows the limbs again. Head, torso and accessories stay hidden so
-- nothing blocks the view. Client-only and visual-only.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer

local BodyViewController = {}
local S: any

local LIMBS = {
	LeftUpperArm = true, LeftLowerArm = true, LeftHand = true,
	RightUpperArm = true, RightLowerArm = true, RightHand = true,
	LeftUpperLeg = true, LeftLowerLeg = true, LeftFoot = true,
	RightUpperLeg = true, RightLowerLeg = true, RightFoot = true,
	-- R6 avatars
	["Left Arm"] = true, ["Right Arm"] = true, ["Left Leg"] = true, ["Right Leg"] = true,
}

local function enabled(): boolean
	local settings = S and S.SettingsController and S.SettingsController.Get and S.SettingsController:Get() or nil
	if type(settings) == "table" and settings.showBody == false then
		return false
	end
	return player.CameraMode == Enum.CameraMode.LockFirstPerson
end

local function update()
	local character = player.Character
	if not character or not enabled() then
		return
	end
	local camera = workspace.CurrentCamera
	local head = character:FindFirstChild("Head")
	-- only while the camera is really inside the head (first person)
	if not camera or not head or not head:IsA("BasePart") or (camera.CFrame.Position - head.Position).Magnitude > 2 then
		return
	end
	for _, part in character:GetChildren() do
		if part:IsA("BasePart") and LIMBS[part.Name] then
			part.LocalTransparencyModifier = 0
		end
	end
end

function BodyViewController:Init(registry)
	S = registry
end

-- no jumping: the client simulates its own character, so the Jumping state
-- is disabled here too (the server sets JumpPower = 0 as well)
local function disableJump(character: Model)
	local humanoid = character:WaitForChild("Humanoid", 10)
	if humanoid and humanoid:IsA("Humanoid") then
		humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, false)
		humanoid.JumpPower = 0
	end
end

function BodyViewController:Start()
	RunService:BindToRenderStep("NightShiftBodyView", Enum.RenderPriority.Camera.Value + 2, update)
	player.CharacterAdded:Connect(disableJump)
	if player.Character then
		task.spawn(disableJump, player.Character)
	end
end

return BodyViewController
