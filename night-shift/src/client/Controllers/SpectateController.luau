--!strict
-- SpectateController: after losing all lives the player watches the
-- surviving crew members (cycle with Q / E or the on-screen arrows).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local ClientState = require(script.Parent.Parent.ClientState)

local SpectateController = {}
local S: any

local player = Players.LocalPlayer
local index = 1
local active = false

local function candidates(): { Player }
	local list = {}
	for _, other in Players:GetPlayers() do
		if other ~= player and other:GetAttribute("InMatch") and other:GetAttribute("Alive") and other.Character and other.Character:FindFirstChildOfClass("Humanoid") then
			table.insert(list, other)
		end
	end
	table.sort(list, function(a, b)
		return a.UserId < b.UserId
	end)
	return list
end

local function apply()
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local list = candidates()
	if #list == 0 then
		S.UIController.HUD.setSpectating("No survivors to watch")
		return
	end
	index = ((index - 1) % #list) + 1
	local target = list[index]
	local humanoid = target.Character and target.Character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		camera.CameraType = Enum.CameraType.Custom
		camera.CameraSubject = humanoid
	end
	S.UIController.HUD.setSpectating(target.DisplayName)
end

function SpectateController:Cycle(direction: number)
	if not active then
		return
	end
	index += direction
	apply()
end

local function refresh()
	local shouldSpectate = ClientState.inMatch() and ClientState.isOut()
	if shouldSpectate and not active then
		active = true
		index = 1
		player.CameraMode = Enum.CameraMode.Classic
		player.CameraMaxZoomDistance = 18
		task.spawn(function()
			-- wait for the death cinematic to finish before taking the camera
			task.wait(1)
			while ClientState.get("deathCinematic") do
				task.wait(0.2)
			end
			apply()
		end)
	elseif not shouldSpectate and active then
		active = false
		player.CameraMaxZoomDistance = 14
		S.UIController.HUD.setSpectating(nil)
	end
end

function SpectateController:Init(services)
	S = services
end

function SpectateController:Start()
	player:GetAttributeChangedSignal("Alive"):Connect(refresh)
	player:GetAttributeChangedSignal("Lives"):Connect(refresh)
	player:GetAttributeChangedSignal("InMatch"):Connect(refresh)
	-- keep following if the watched player dies / leaves
	local accumulator = 0
	RunService.Heartbeat:Connect(function(dt)
		if not active then
			return
		end
		accumulator += dt
		if accumulator > 1 then
			accumulator = 0
			local camera = workspace.CurrentCamera
			local subject = camera and camera.CameraSubject
			local valid = subject and subject:IsA("Humanoid") and subject.Health > 0 and subject.Parent and Players:GetPlayerFromCharacter(subject.Parent :: Model) ~= nil
			if valid then
				local owner = Players:GetPlayerFromCharacter(subject.Parent :: Model)
				valid = owner ~= nil and owner ~= player and owner:GetAttribute("Alive") == true
			end
			if not valid then
				apply()
			end
		end
	end)
	refresh()
end

return SpectateController
