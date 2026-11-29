--!strict
-- DeathController: the death sequence of the local player.
--   1. camera cuts to the creature, close, from where you stood
--   2. slow push-in with a red tint and the screech (sound/camera, no gore)
--   3. cut to black -> DeathScreen (cause, stats, spectate / lobby)
-- Guarded: plays once per death even if several events arrive, and is safe
-- when several crew members die at the same moment (each client runs its own).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local Net = require(Shared.Util.Net)
local AudioPlayer = require(Shared.Util.AudioPlayer)
local ClientState = require(script.Parent.Parent.ClientState)

local DeathController = {}
local S: any

local player = Players.LocalPlayer
local playing = false

local function findMonsterHead(): BasePart?
	local folder = workspace:FindFirstChild("Monster")
	local model = folder and folder:FindFirstChildWhichIsA("Model")
	local head = model and model:FindFirstChild("Head")
	return if head and head:IsA("BasePart") then head else nil
end

-- SCREAMER: the creature's real face (a clone of the live model in a
-- ViewportFrame) slams into the whole screen with a scream and red flashes.
local function jumpscare(duration: number)
	local folder = workspace:FindFirstChild("Monster")
	local model = folder and folder:FindFirstChildWhichIsA("Model")
	local gui = Instance.new("ScreenGui")
	gui.Name = "Jumpscare"
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 200
	gui.ResetOnSpawn = false
	local black = Instance.new("Frame")
	black.Size = UDim2.fromScale(1, 1)
	black.BackgroundColor3 = Color3.new(0, 0, 0)
	black.BorderSizePixel = 0
	black.Parent = gui
	local viewport = Instance.new("ViewportFrame")
	viewport.Size = UDim2.fromScale(1.3, 1.3)
	viewport.Position = UDim2.fromScale(0.5, 0.5)
	viewport.AnchorPoint = Vector2.new(0.5, 0.5)
	viewport.BackgroundTransparency = 1
	viewport.Ambient = Color3.fromRGB(150, 60, 55)
	viewport.LightColor = Color3.fromRGB(255, 120, 100)
	viewport.LightDirection = Vector3.new(0, -0.4, -1)
	viewport.Parent = black
	local cam = Instance.new("Camera")
	cam.FieldOfView = 55
	cam.Parent = viewport
	viewport.CurrentCamera = cam
	local face: BasePart? = nil
	if model then
		local ok, copy = pcall(function()
			local wasArchivable = model.Archivable
			model.Archivable = true
			local c = model:Clone()
			model.Archivable = wasArchivable
			return c
		end)
		if ok and copy then
			for _, d in copy:GetDescendants() do
				if d:IsA("Script") or d:IsA("LocalScript") or d:IsA("Sound") then
					d:Destroy()
				end
			end
			copy.Parent = viewport
			local h = copy:FindFirstChild("Head", true)
			face = if h and h:IsA("BasePart") then h else nil
		end
	end
	local flash = Instance.new("Frame")
	flash.Size = UDim2.fromScale(1, 1)
	flash.BackgroundColor3 = Color3.fromRGB(200, 0, 0)
	flash.BackgroundTransparency = 0.6
	flash.BorderSizePixel = 0
	flash.ZIndex = 3
	flash.Parent = black
	if not face then
		-- no model to show: a hard red/black strobe with the creature's name
		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 1
		label.Text = "IT HEARD YOU"
		label.TextScaled = true
		label.Font = Enum.Font.GothamBlack
		label.TextColor3 = Color3.fromRGB(255, 40, 40)
		label.ZIndex = 4
		label.Parent = black
	end
	gui.Parent = player:WaitForChild("PlayerGui")
	-- full-volume scream, 2D (it is right in your face)
	AudioPlayer.play("MonsterScreech", nil, 1.6)
	AudioPlayer.play("JumpscareHit", nil, 1.4)
	local started = os.clock()
	while os.clock() - started < duration do
		local t = os.clock() - started
		local lunge = math.clamp(t / 0.18, 0, 1) -- it lunges at the camera in 0.18 s
		if face then
			local f = face.CFrame
			local distance = 6 - 4.2 * lunge
			local jitter = Vector3.new(math.noise(t * 40, 1), math.noise(t * 40, 2), 0) * 0.25
			cam.CFrame = CFrame.lookAt((f * CFrame.new(0, -0.4, -distance)).Position + jitter, f.Position + Vector3.new(0, -0.3, 0))
		end
		viewport.Position = UDim2.new(0.5, math.random(-14, 14), 0.5, math.random(-14, 14))
		flash.BackgroundTransparency = if math.floor(t * 14) % 2 == 0 then 0.45 else 0.9
		RunService.RenderStepped:Wait()
	end
	gui:Destroy()
end

local function survivors(): number
	local count = 0
	for _, other in Players:GetPlayers() do
		if other ~= player and other:GetAttribute("InMatch") and other:GetAttribute("Alive") then
			count += 1
		end
	end
	return count
end

function DeathController:Play(info: any)
	if playing then
		return
	end
	playing = true
	ClientState.set("deathCinematic", true)
	local camera = workspace.CurrentCamera
	local head = findMonsterHead()
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local tint = Instance.new("ColorCorrectionEffect")
	tint.Name = "DeathTint"
	tint.TintColor = Color3.fromRGB(255, 160, 150)
	tint.Saturation = -0.4
	tint.Contrast = 0.25
	tint.Parent = Lighting
	if camera and head and root then
		camera.CameraType = Enum.CameraType.Scriptable
		local eye = root.Position + Vector3.new(0, 1.2, 0)
		local started = os.clock()
		local connection
		connection = RunService.RenderStepped:Connect(function()
			local t = os.clock() - started
			local target = head.Position
			local dir = (target - eye)
			local push = math.clamp(t / 2.2, 0, 1)
			local position = eye + dir * (0.35 * push)
			local shake = Vector3.new(math.noise(t * 25, 1), math.noise(t * 25, 2), 0) * 0.15 * (1 - push * 0.5)
			camera.CFrame = CFrame.lookAt(position + shake, target)
			camera.FieldOfView = 70 - push * 22
			if t > 2.4 then
				connection:Disconnect()
			end
		end)
		AudioPlayer.play("MonsterGrowl", nil, 0.8)
		task.wait(1.1)
	else
		task.wait(0.3)
	end
	-- the screamer (can be turned off in Settings: "Jumpscares")
	local settings = ClientState.get("settings")
	if not (type(settings) == "table" and settings.jumpscares == false) then
		jumpscare(1.3)
	end
	AudioPlayer.play("DamageLocal", nil, 1.2)
	S.UIController.Transition.blink(0.9)
	task.wait(0.6)
	tint:Destroy()
	if camera then
		camera.FieldOfView = 70
	end
	ClientState.set("deathCinematic", false)
	S.UIController:ShowDeathScreen(info, survivors())
	playing = false
end

function DeathController:Init(services)
	S = services
end

function DeathController:Start()
	Net.listen("Died", function(info)
		task.spawn(function()
			self:Play(info)
		end)
	end)
	player:GetAttributeChangedSignal("InMatch"):Connect(function()
		if not player:GetAttribute("InMatch") then
			S.UIController:HideDeathScreen()
		end
	end)
end

return DeathController
