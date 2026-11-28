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
		AudioPlayer.play("MonsterScreech", nil, 0.7)
		AudioPlayer.play("DamageLocal", nil, 1.2)
		task.wait(2.4)
	else
		task.wait(1)
	end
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
