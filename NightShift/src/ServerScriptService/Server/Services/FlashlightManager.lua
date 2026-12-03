--!strict
-- FlashlightManager: every player has a flashlight with a limited battery.
-- The light is a server SpotLight on the head (other players see it); the
-- owner's client replaces it locally with a camera-aimed light.
-- The creature mostly hunts by ear; in a blackout a lit flashlight makes you
-- visible from farther away (MonsterConfig.Vision.FlashlightRange). Clicking it makes a tiny sound,
-- and batteries are scarce (spawned in the staff wing / back rooms).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local GameConfig = require(Shared.Config.GameConfig)
local NoiseConfig = require(Shared.Config.NoiseConfig)
local Net = require(Shared.Util.Net)
local AudioPlayer = require(Shared.Util.AudioPlayer)
local ProductModels = require(script.Parent.Parent.World.ProductModels)

local FlashlightManager = {}
local S: any

local F = GameConfig.Flashlight
local battery: { [Player]: number } = {}
local isOn: { [Player]: boolean } = {}
local batteryFolder: Folder? = nil
local rng = Random.new()

local function lightFor(player: Player): SpotLight?
	local character = player.Character
	local head = character and character:FindFirstChild("Head")
	if not head then
		return nil
	end
	local light = head:FindFirstChild("Flashlight")
	if light and light:IsA("SpotLight") then
		return light
	end
	local spot = Instance.new("SpotLight")
	spot.Name = "Flashlight"
	spot.Face = Enum.NormalId.Front
	spot.Range = F.Range
	spot.Angle = F.Angle
	spot.Brightness = F.Brightness
	spot.Color = Color3.fromRGB(255, 244, 220)
	spot.Shadows = true
	spot.Enabled = false
	spot.Parent = head
	return spot
end

local function apply(player: Player)
	local on = isOn[player] == true
	player:SetAttribute("Flashlight", on)
	local light = lightFor(player)
	if light then
		light.Enabled = on
		local beam = player:GetAttribute("BeamColor")
		if typeof(beam) == "Color3" then
			light.Color = beam
		end
	end
end

function FlashlightManager:Toggle(player: Player)
	if not S.GameManager:IsPlayerActive(player) then
		return
	end
	if not isOn[player] and (battery[player] or 0) <= 0 then
		Net.fireClient("Notify", player, "Flashlight battery is dead. Find batteries!", "warning", 2.5)
		return
	end
	isOn[player] = not isOn[player]
	apply(player)
	local root = S.CharacterService:GetRoot(player)
	if root then
		AudioPlayer.play("FlashlightClick", root)
		S.NoiseManager:Emit(root.Position, NoiseConfig.Impulses.FlashlightClick, player, "Interact")
	end
end

function FlashlightManager:ForceOff(player: Player)
	isOn[player] = false
	apply(player)
end

function FlashlightManager:Reset(player: Player)
	battery[player] = 100
	isOn[player] = false
	player:SetAttribute("Battery", 100)
	apply(player)
end

function FlashlightManager:AddBattery(player: Player, amount: number)
	battery[player] = math.min(100, (battery[player] or 0) + amount)
	player:SetAttribute("Battery", math.floor(battery[player]))
end

function FlashlightManager:SpawnBatteries(count: number)
	self:ClearBatteries()
	local spawns = table.clone(S.Layout.batterySpawns)
	for _ = 1, math.min(count, #spawns) do
		local index = rng:NextInteger(1, #spawns)
		local cf = table.remove(spawns, index) :: CFrame
		local model = ProductModels.battery(CFrame.new(cf.Position.X, 0.1, cf.Position.Z), batteryFolder)
		CollectionService:AddTag(model, "Battery")
		local prompt = Instance.new("ProximityPrompt")
		prompt.ActionText = "Take battery"
		prompt.ObjectText = "Battery"
		prompt.HoldDuration = 0.2
		prompt.MaxActivationDistance = 8
		prompt.RequiresLineOfSight = false
		prompt.Style = Enum.ProximityPromptStyle.Custom
		prompt.Exclusivity = Enum.ProximityPromptExclusivity.OnePerButton
		prompt.Parent = model.PrimaryPart
		local taken = false
		prompt.Triggered:Connect(function(player)
			if taken or not S.GameManager:IsPlayerActive(player) or player:GetAttribute("Hidden") then
				return
			end
			local root = S.CharacterService:GetRoot(player)
			if not root or (root.Position - (model.PrimaryPart :: BasePart).Position).Magnitude > 11 then
				return
			end
			taken = true
			self:AddBattery(player, F.BatteryPickupAmount)
			AudioPlayer.play("BatteryPickup", root)
			S.NoiseManager:Emit(root.Position, NoiseConfig.Impulses.BatteryPickup, player, "Interact")
			Net.fireClient("Notify", player, "+" .. F.BatteryPickupAmount .. "% flashlight battery", "success", 2)
			model:Destroy()
		end)
	end
end

function FlashlightManager:ClearBatteries()
	if batteryFolder then
		batteryFolder:ClearAllChildren()
	end
end

function FlashlightManager:Init(services)
	S = services
end

function FlashlightManager:Start()
	local f = Instance.new("Folder")
	f.Name = "Batteries"
	f.Parent = workspace
	batteryFolder = f
	Net.on("ToggleFlashlight", function(player)
		self:Toggle(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		battery[player] = nil
		isOn[player] = nil
	end)
	Players.PlayerAdded:Connect(function(player)
		player.CharacterAdded:Connect(function()
			task.defer(apply, player)
		end)
	end)
	-- drain / recharge once per second
	task.spawn(function()
		while true do
			local dt = task.wait(1)
			for _, player in Players:GetPlayers() do
				if battery[player] == nil then
					continue
				end
				if isOn[player] then
					battery[player] = math.max(0, battery[player] - F.DrainPerSecond * dt * S.ClassService:Mod(player, "batteryDrain", 1))
					if battery[player] <= 0 then
						isOn[player] = false
						apply(player)
						Net.fireClient("Notify", player, "Your flashlight died.", "warning", 2)
					end
				else
					battery[player] = math.min(100, battery[player] + F.RechargePerSecond * dt)
				end
				local rounded = math.floor(battery[player])
				if player:GetAttribute("Battery") ~= rounded then
					player:SetAttribute("Battery", rounded)
				end
			end
		end
	end)
end

return FlashlightManager
