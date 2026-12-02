--!strict
-- ShopService: buy / equip cosmetics with Night Tokens (server-validated).

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local ShopConfig = require(Shared.Config.ShopConfig)
local Net = require(Shared.Util.Net)

local ShopService = {}
local S: any

function ShopService:Action(player: Player, action: any, itemId: any): { ok: boolean, message: string }
	if type(action) ~= "string" or type(itemId) ~= "string" then
		return { ok = false, message = "Bad request" }
	end
	local item = ShopConfig.ById[itemId]
	if not item then
		return { ok = false, message = "Unknown item" }
	end
	if not S.DataManager:IsReady(player) then
		return { ok = false, message = "Your profile is still loading" }
	end
	if item.kind == "Class" and S.GameManager:IsInMatch(player) then
		return { ok = false, message = "You can't change class during a shift." }
	end
	if action == "Buy" then
		if S.DataManager:Owns(player, itemId) then
			return { ok = false, message = "You already own " .. item.name }
		end
		if item.price < 0 then
			return { ok = false, message = "This item can't be bought" }
		end
		if not S.DataManager:SpendTokens(player, item.price) then
			return { ok = false, message = "Not enough tokens" }
		end
		S.DataManager:GrantItem(player, itemId)
		S.DataManager:Equip(player, itemId)
	elseif action == "Equip" then
		if not S.DataManager:Equip(player, itemId) then
			return { ok = false, message = "You don't own " .. item.name }
		end
	else
		return { ok = false, message = "Bad request" }
	end
	self:ApplyCosmetics(player)
	if item.kind == "Class" and item.classId then
		S.ClassService:Apply(player, item.classId)
	end
	Net.fireClient("ProfileUpdate", player, S.DataManager:PublicProfile(player))
	return { ok = true, message = (if action == "Buy" then "Bought " else "Equipped ") .. item.name }
end

-- replicate equipped cosmetics as attributes (flashlight colour is read by
-- FlashlightManager on the server and by the owner's camera light)
function ShopService:ApplyCosmetics(player: Player)
	local beam = ShopConfig.ById[S.DataManager:Equipped(player, "Flashlight")]
	player:SetAttribute("BeamColor", if beam and beam.color then beam.color else Color3.fromRGB(255, 244, 220))
	player:SetAttribute("CartSkin", S.DataManager:Equipped(player, "CartSkin"))
	if S.CartManager and S.CartManager.ApplySkinFor then
		S.CartManager:ApplySkinFor(player)
	end
end

function ShopService:Init(services)
	S = services
end

function ShopService:Start()
	Net.handle("ShopAction", function(player, action, itemId)
		return self:Action(player, action, itemId)
	end)
	-- cosmetics come from the REAL profile: apply once it is ready
	S.DataManager.ProfileReady:Connect(function(player)
		if player.Parent then
			self:ApplyCosmetics(player)
		end
	end)
end

return ShopService
