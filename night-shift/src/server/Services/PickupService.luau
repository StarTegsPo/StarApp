--!strict
-- PickupService: things on the shelves that are not on the shopping list.
--   * Batteries  - lying between the products, so a dying flashlight is never
--                  a long walk to the back rooms
--   * Spicy chips - a rare bag: eat it for a burst of speed (faster run and
--                  sprint, stamina refills and regenerates much faster)
-- Spots come from ProductManager:TakeShelfSpot, so nothing overlaps a product.

local CollectionService = game:GetService("CollectionService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local GameConfig = require(Shared.Config.GameConfig)
local NoiseConfig = require(Shared.Config.NoiseConfig)
local Net = require(Shared.Util.Net)
local AudioPlayer = require(Shared.Util.AudioPlayer)

local ProductModels = require(script.Parent.Parent.World.ProductModels)

local PickupService = {}
local S: any

local folder: Folder? = nil

local CHIPS = {
	id = "SpicyChips",
	displayName = "Spicy Chips",
	department = "Snacks",
	shape = "bag",
	color = Color3.fromRGB(255, 80, 10),
	accent = Color3.fromRGB(40, 0, 0),
	size = Vector3.new(1.1, 1.4, 0.55),
	weight = 0.15,
	icon = "HOT",
}
PickupService.ChipsDef = CHIPS

local function getFolder(): Folder
	if folder and folder.Parent then
		return folder
	end
	local f = workspace:FindFirstChild("Pickups") :: Folder?
	if not f then
		local created = Instance.new("Folder")
		created.Name = "Pickups"
		created.Parent = workspace
		f = created
	end
	folder = f
	return f :: Folder
end

local function prompt(model: Model, action: string, object: string, onTaken: (Player, BasePart) -> ())
	local handle = model.PrimaryPart :: BasePart
	local p = Instance.new("ProximityPrompt")
	p.ActionText = action
	p.ObjectText = object
	p.HoldDuration = 0.2
	p.MaxActivationDistance = 8
	p.RequiresLineOfSight = false -- see ProductManager.CanReach
	p.Style = Enum.ProximityPromptStyle.Custom
	p.Exclusivity = Enum.ProximityPromptExclusivity.OnePerButton
	p.Parent = handle
	local taken = false
	p.Triggered:Connect(function(player)
		if taken or not S.GameManager:IsPlayerActive(player) or player:GetAttribute("Hidden") then
			return
		end
		local root = S.CharacterService:GetRoot(player)
		if not root or (root.Position - handle.Position).Magnitude > 11 then
			return
		end
		if S.ProductManager.CanReach and not S.ProductManager.CanReach(player, root, handle) then
			return
		end
		taken = true
		onTaken(player, root)
		model:Destroy()
	end)
end

-- the boost itself (read by MovementManager)
function PickupService:Boost(player: Player)
	local cfg = GameConfig.SpicyChips
	player:SetAttribute("BoostUntil", workspace:GetServerTimeNow() + cfg.Duration)
	if cfg.RefillStamina then
		S.MovementManager:RefillStamina(player)
	end
end

function PickupService:IsBoosted(player: Player): boolean
	local untilTime = player:GetAttribute("BoostUntil")
	return typeof(untilTime) == "number" and workspace:GetServerTimeNow() < untilTime
end

function PickupService:SpawnForDay(batteryMultiplier: number)
	self:Clear()
	local parent = getFolder()
	local batteries = math.max(2, math.floor(GameConfig.Flashlight.ShelfBatteries * (batteryMultiplier or 1) + 0.5))
	for _ = 1, batteries do
		local spot = S.ProductManager:TakeShelfSpot()
		if not spot then
			break
		end
		local model = ProductModels.battery(spot.WorldCFrame, parent)
		model.Name = "ShelfBattery"
		CollectionService:AddTag(model, "Battery")
		prompt(model, "Take battery", "Battery", function(player, root)
			local amount = GameConfig.Flashlight.BatteryPickupAmount
			S.FlashlightManager:AddBattery(player, amount)
			AudioPlayer.play("BatteryPickup", root)
			S.NoiseManager:Emit(root.Position, NoiseConfig.Impulses.BatteryPickup, player, "Interact")
			Net.fireClient("Notify", player, "+" .. amount .. "% flashlight battery", "success", 2)
		end)
	end
	for _ = 1, GameConfig.SpicyChips.PerShift do
		local spot = S.ProductManager:TakeShelfSpot()
		if not spot then
			break
		end
		local model = ProductModels.build(CHIPS :: any, spot.WorldCFrame, parent)
		model.Name = "SpicyChips"
		CollectionService:AddTag(model, "SpicyChips")
		local glow = Instance.new("PointLight")
		glow.Range = 7
		glow.Brightness = 0.8
		glow.Color = Color3.fromRGB(255, 110, 30)
		glow.Parent = model.PrimaryPart
		prompt(model, "Eat", "Spicy Chips", function(player, root)
			self:Boost(player)
			S.DataManager:AddStat(player, "chipsEaten", 1)
			AudioPlayer.play("PickupItem", root)
			S.NoiseManager:Emit(root.Position, NoiseConfig.Impulses.ItemPickup * 2, player, "Interact") -- the crunch
			Net.fireClient("Notify", player, string.format("SPICY! You run faster for %d s", GameConfig.SpicyChips.Duration), "success", 3)
		end)
	end
end

function PickupService:Clear()
	getFolder():ClearAllChildren()
end

function PickupService:Init(services)
	S = services
end

function PickupService:Start()
	getFolder()
end

return PickupService
