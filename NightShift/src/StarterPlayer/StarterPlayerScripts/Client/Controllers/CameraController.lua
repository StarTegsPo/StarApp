--!strict
-- CameraController:
--   * main-menu cinematic (slow drift in front of the store facade)
--   * first-person head bob scaled by speed (sneak/walk/run/sprint)
--   * camera shake: damage, nearby monster footsteps, chase
--   * FOV: user setting + sprint widening + fear "tunnel" when it is close
--   * knockback impulse when hit

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local MapLayout = require(Shared.Config.MapLayout)
local Net = require(Shared.Util.Net)
local ClientState = require(script.Parent.Parent.ClientState)

local CameraController = {}

local player = Players.LocalPlayer
local shake = 0 -- trauma 0..1
local bobTime = 0
local currentFov = 75
local menuTime = 0
local UserInputService = game:GetService("UserInputService")
local peekYaw, peekPitch = 0, 0
local wasHidden = false
local touchDelta = Vector2.zero

-- Inside a locker / stall / box fort the view is limited to what you could
-- see through the gaps: small yaw / pitch range around the spot's facing.
local function updateHiddenCamera(camera: Camera, dt: number)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end
	if not wasHidden then
		wasHidden = true
		peekYaw, peekPitch = 0, 0
		camera.CameraType = Enum.CameraType.Scriptable
	end
	UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
	local settings = ClientState.get("settings")
	local delta = UserInputService:GetMouseDelta() + touchDelta
	touchDelta = Vector2.zero
	local sens = 0.0035 * (settings.sensitivity or 1)
	peekYaw = math.clamp(peekYaw - delta.X * sens, -math.rad(55), math.rad(55))
	peekPitch = math.clamp(peekPitch - delta.Y * sens, -math.rad(25), math.rad(20))
	local breathing = math.sin(os.clock() * 1.6) * 0.02
	local eye = root.CFrame * CFrame.new(0, 1.55 + breathing, -0.2)
	local goal = eye * CFrame.Angles(0, peekYaw, 0) * CFrame.Angles(peekPitch, 0, 0)
	camera.CFrame = camera.CFrame:Lerp(goal, math.clamp(dt * 12, 0, 1))
	camera.FieldOfView += ((settings.fieldOfView - 8) - camera.FieldOfView) * math.clamp(dt * 4, 0, 1)
end

function CameraController:AddShake(amount: number)
	shake = math.clamp(shake + amount, 0, 1)
end

function CameraController:Init() end

local function settings()
	return ClientState.get("settings")
end

local function updateMenuCamera(camera: Camera, dt: number)
	menuTime += dt
	local o = MapLayout.LobbyOrigin
	local position = o + Vector3.new(-38 + math.sin(menuTime * 0.06) * 18, 9 + math.sin(menuTime * 0.11) * 1.5, 34 + math.cos(menuTime * 0.05) * 8)
	local focus = o + Vector3.new(math.sin(menuTime * 0.04) * 10, 17, -150)
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = camera.CFrame:Lerp(CFrame.lookAt(position, focus), math.clamp(dt * 2, 0, 1))
	camera.FieldOfView = 62
end

local function onRender(dt: number)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local screen = ClientState.get("screen")
	if screen == "Menu" then
		updateMenuCamera(camera, dt)
		return
	end
	if player:GetAttribute("Hidden") and ClientState.inMatch() then
		updateHiddenCamera(camera, dt)
		return
	elseif wasHidden then
		-- leaving the hiding spot: hand the camera back to the character
		wasHidden = false
		camera.CameraType = Enum.CameraType.Custom
		local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			camera.CameraSubject = humanoid
		end
	end
	if camera.CameraType == Enum.CameraType.Scriptable and screen ~= "Spectate" then
		camera.CameraType = Enum.CameraType.Custom
		local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			camera.CameraSubject = humanoid
		end
	end
	local s = settings()
	local effects = s.cameraEffects
	-- FOV
	local targetFov = s.fieldOfView
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local speed = 0
	if root then
		local v = root.AssemblyLinearVelocity
		speed = Vector3.new(v.X, 0, v.Z).Magnitude
	end
	if effects and ClientState.inMatch() then
		if player:GetAttribute("MoveMode") == "Sprint" and speed > 18 then
			targetFov += 7
		end
		targetFov -= (ClientState.get("danger") or 0) * 8
	end
	currentFov += (targetFov - currentFov) * math.clamp(dt * 5, 0, 1)
	camera.FieldOfView = currentFov
	if not ClientState.inMatch() or not ClientState.isAlive() then
		shake = math.max(0, shake - dt)
		return
	end
	-- head bob (first person)
	local offset = CFrame.identity
	if s.headBob and root and not player:GetAttribute("Hidden") then
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local grounded = humanoid and humanoid.FloorMaterial ~= Enum.Material.Air
		if grounded and speed > 1 then
			bobTime += dt * (4 + speed * 0.42)
			-- fatigue (MovementManager): a slightly heavier, wider sway - never more
			local fatigue = (player:GetAttribute("Fatigue") :: number?) or 0
			local amplitude = math.clamp(speed / 22, 0, 1) * 0.22 * (1 + fatigue * 0.35)
			offset = CFrame.new(math.cos(bobTime) * amplitude * 0.6, math.abs(math.sin(bobTime)) * amplitude, 0) * CFrame.Angles(0, 0, math.cos(bobTime) * amplitude * 0.05)
		else
			bobTime = 0
		end
	end
	-- danger rumble
	local danger = ClientState.get("danger") or 0
	if effects and danger > 0.55 then
		shake = math.max(shake, (danger - 0.55) * 0.5)
	end
	if effects and shake > 0 then
		local t = os.clock() * 28
		local power = shake * shake
		-- position + roll only: pitch/yaw offsets would feed back into the
		-- camera module's look vector and make the aim drift
		offset *= CFrame.new(math.noise(t, 1) * power * 0.7, math.noise(t, 2) * power * 0.7, 0) * CFrame.Angles(0, 0, math.noise(t, 5) * power * 0.1)
	end
	shake = math.max(0, shake - dt * 1.4)
	camera.CFrame *= offset
end

function CameraController:Start()
	RunService:BindToRenderStep("NightShiftCamera", Enum.RenderPriority.Camera.Value + 1, onRender)
	UserInputService.TouchMoved:Connect(function(touch, processed)
		if not processed and player:GetAttribute("Hidden") then
			touchDelta += Vector2.new(touch.Delta.X, touch.Delta.Y) * 1.6
		end
	end)
	Net.listen("Damage", function(_lives, _max, knockback)
		self:AddShake(0.9)
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root and typeof(knockback) == "Vector3" then
			root.AssemblyLinearVelocity += knockback * 42 + Vector3.new(0, 18, 0)
		end
	end)
	Net.listen("Died", function()
		-- the client owns its character: collapse it locally (replicates to others)
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			humanoid:ChangeState(Enum.HumanoidStateType.Physics)
			local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root then
				root.AssemblyAngularVelocity = Vector3.new(math.random() * 4 - 2, 0, 3)
			end
		end
		self:AddShake(0.6)
	end)
	Net.listen("MatchEvent", function(name)
		if name == "MonsterChase" then
			self:AddShake(0.35)
		elseif name == "PowerOutage" or name == "StorageNoise" then
			self:AddShake(0.25)
		end
	end)
	ClientState.Changed:Connect(function(key, value)
		if key == "noiseSpike" and type(value) == "number" and value > 50 then
			self:AddShake(0.12)
		end
	end)
end

return CameraController
