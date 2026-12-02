--!strict
-- ItemService: shift tools bought with SHAPLIKI (ItemConfig).
--
-- Shop  ("ItemShop" RemoteFunction): price and balance are read on the
--        server; the client only names the item. Per-player request lock
--        against double clicks / repeated requests.
-- Use   ("UseItem" RemoteEvent): during a live shift only, per-shift limit,
--        cooldown, the stock is taken from the profile on the server.
--
-- NOISE BOMB: thrown along the player's aim (clamped, raycast so it lands
-- in front of walls, never through them). After the fuse it makes real
-- sound events through NoiseManager:Emit(..., "Decoy") - the creature hears
-- it exactly like any other sound (distance, walls, rooms, its own
-- localisation error) and decides by itself; it is never sent there directly.

local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local ItemConfig = require(Shared.Config.ItemConfig)
local Net = require(Shared.Util.Net)
local AudioPlayer = require(Shared.Util.AudioPlayer)
local MatchState = require(script.Parent.MatchState)

local ItemService = {}
local S: any

local busy: { [Player]: boolean } = {}
local usedThisShift: { [Player]: { [string]: number } } = {}
local lastUse: { [Player]: { [string]: number } } = {}
local live: { Instance } = {}

local function now(): number
	return os.clock()
end

function ItemService:Buy(player: Player, itemId: any): any
	local item = ItemConfig.get(itemId)
	if busy[player] then
		return { ok = false, message = "Please wait" }
	end
	busy[player] = true
	local result
	local ok, err = pcall(function()
		if not S.DataManager:IsReady(player) or not S.DataManager:Get(player) then
			result = { ok = false, message = "Your profile is still loading" }
			return
		end
		local profile = S.DataManager:Get(player)
		local owned = S.DataManager:ItemCount(player, itemId)
		local can, why = ItemConfig.canBuy(item, profile.shapliki or 0, owned)
		if not can then
			result = { ok = false, message = why }
			return
		end
		local def = item :: ItemConfig.Item
		if not S.DataManager:SpendShapliki(player, def.cost) then
			result = { ok = false, message = "Not enough shapliki" }
			return
		end
		local count = S.DataManager:ChangeItem(player, def.id, 1)
		result = { ok = true, message = "Bought: " .. def.name, balance = S.DataManager:Get(player).shapliki, owned = count }
		return nil
	end)
	busy[player] = nil
	if not ok then
		warn("[ItemService] buy failed: " .. tostring(err))
		return { ok = false, message = "Purchase failed" }
	end
	return result
end

local function buildBomb(position: Vector3): BasePart
	local can = Instance.new("Part")
	can.Name = "NoiseBomb"
	can.Shape = Enum.PartType.Cylinder
	can.Size = Vector3.new(0.9, 0.7, 0.7)
	can.CFrame = CFrame.new(position) * CFrame.Angles(0, 0, math.pi / 2)
	can.Material = Enum.Material.Metal
	can.Color = Color3.fromRGB(200, 60, 45)
	can.Anchored = true
	can.CanCollide = false
	can.CanQuery = false
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 180, 60)
	light.Range = 6
	light.Brightness = 1.2
	light.Parent = can
	can.Parent = workspace
	table.insert(live, can)
	return can
end

-- where a throw lands: along the aim, stopped by walls (server raycast)
function ItemService:LandingPoint(origin: Vector3, aim: Vector3, distance: number, exclude: { Instance }): Vector3
	local flat = Vector3.new(aim.X, 0, aim.Z)
	if flat.Magnitude < 0.01 then
		flat = Vector3.new(0, 0, -1)
	end
	flat = flat.Unit
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = exclude
	local start = origin + Vector3.new(0, 1.5, 0)
	local hit = workspace:Raycast(start, flat * distance, params)
	local spot = if hit then hit.Position - flat * 1.5 else start + flat * distance
	-- drop it onto the floor
	local down = workspace:Raycast(spot, Vector3.new(0, -12, 0), params)
	return if down then down.Position + Vector3.new(0, 0.4, 0) else Vector3.new(spot.X, origin.Y - 2.5, spot.Z)
end

local function useNoiseBomb(player: Player, item: ItemConfig.Item, aim: Vector3)
	local root = S.CharacterService:GetRoot(player)
	if not root then
		return false
	end
	local exclude: { Instance } = {}
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(exclude, p.Character)
		end
	end
	for _, name in { "Carts", "Monster", "ActiveProducts" } do
		local f = workspace:FindFirstChild(name)
		if f then
			table.insert(exclude, f)
		end
	end
	local landing = ItemService:LandingPoint(root.Position, aim, item.throwDistance or 30, exclude)
	-- the throw itself is a soft sound at the thrower (a fair cost)
	S.NoiseManager:Emit(root.Position, 0.12, player, "Body")
	local bomb = buildBomb(landing)
	AudioPlayer.play("DropItem", bomb, 0.6)
	task.spawn(function()
		task.wait(item.fuse or 1.5)
		for _ = 1, item.pulses or 3 do
			if not bomb.Parent or MatchState.get("Phase") ~= "Day" then
				break
			end
			-- a real sound event with no player source: it can make the
			-- creature investigate, never chase a player
			S.NoiseManager:Emit(bomb.Position, item.loudness or 0.6, nil, "Decoy")
			AudioPlayer.play("NoiseBomb", bomb, 1)
			S.EventManager:Broadcast("NoiseBomb", { position = bomb.Position })
			task.wait(item.pulseGap or 1.4)
		end
		task.wait(2)
		if bomb.Parent then
			bomb:Destroy()
		end
		local i = table.find(live, bomb)
		if i then
			table.remove(live, i)
		end
	end)
	return true
end

function ItemService:Use(player: Player, itemId: any, aim: any): (boolean, string?)
	local item = ItemConfig.get(itemId)
	if not item then
		return false, "Unknown item"
	end
	if not S.GameManager:IsPlayerActive(player) or MatchState.get("Phase") ~= "Day" or player:GetAttribute("Hidden") then
		return false, "You can't use that now"
	end
	if typeof(aim) ~= "Vector3" or aim.Magnitude ~= aim.Magnitude then
		aim = Vector3.new(0, 0, -1)
	end
	usedThisShift[player] = usedThisShift[player] or {}
	lastUse[player] = lastUse[player] or {}
	local used = usedThisShift[player][item.id] or 0
	local last = lastUse[player][item.id] or -math.huge
	local can, why = ItemConfig.canUse(item, S.DataManager:ItemCount(player, item.id), used, now(), last)
	if not can then
		return false, why
	end
	-- take it first (a crash during the effect never duplicates an item)
	S.DataManager:ChangeItem(player, item.id, -1)
	usedThisShift[player][item.id] = used + 1
	lastUse[player][item.id] = now()
	local ok = false
	if item.id == "NoiseBomb" then
		ok = useNoiseBomb(player, item, aim)
	end
	if not ok then
		-- nothing happened: give it back
		S.DataManager:ChangeItem(player, item.id, 1)
		usedThisShift[player][item.id] = used
		return false, "Couldn't use it here"
	end
	S.DataManager:AddStat(player, "noiseBombs", 1)
	player:SetAttribute("ItemUses_" .. item.id, used + 1)
	return true, nil
end

-- end of each shift (day): limits reset, thrown items removed
function ItemService:ResetShift()
	usedThisShift = {}
	lastUse = {}
	for _, inst in live do
		if inst.Parent then
			inst:Destroy()
		end
	end
	live = {}
	for _, p in Players:GetPlayers() do
		for _, id in ItemConfig.Order do
			p:SetAttribute("ItemUses_" .. id, 0)
		end
	end
end

function ItemService:Init(services)
	S = services
end

function ItemService:Start()
	Net.handle("ItemShop", function(player, action, itemId)
		if action == "Buy" then
			return self:Buy(player, itemId)
		end
		return { ok = false, message = "Unknown action" }
	end)
	Net.on("UseItem", function(player, itemId, aim)
		local ok, why = self:Use(player, itemId, aim)
		if not ok and why then
			Net.fireClient("Notify", player, why, "error", 2.5)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		busy[player] = nil
		usedThisShift[player] = nil
		lastUse[player] = nil
	end)
end

return ItemService
