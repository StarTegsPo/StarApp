--!strict
-- ProductManager: daily shopping list, random product spawning, pickups,
-- carrying, dropping and loading products into carts.
--
-- Anti-duplication: every product instance has a UID and a server-side
-- state ("Available" -> "Claimed" -> gone). A pickup request first flips the
-- state synchronously, so two simultaneous requests can never both succeed.
-- Counts are only ever changed by the server.

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local GameConfig = require(Shared.Config.GameConfig)
local ProductConfig = require(Shared.Config.ProductConfig)
local NoiseConfig = require(Shared.Config.NoiseConfig)
local Quota = require(Shared.Util.Quota)
local Net = require(Shared.Util.Net)
local AudioPlayer = require(Shared.Util.AudioPlayer)
local MatchState = require(script.Parent.MatchState)
local MapLayout = require(Shared.Config.MapLayout)
local ProductModels = require(script.Parent.Parent.World.ProductModels)

local ProductManager = {}
local S: any

type ProductRecord = { uid: string, id: string, model: Model, state: string, needed: boolean, home: CFrame }

local rng = Random.new()
local folder: Folder? = nil
-- Needed products live in ONE model so a single client Highlight can outline
-- all of them at once (Roblox renders max ~31 Highlight instances).
local neededModel: Model? = nil
local otherModel: Model? = nil
local records: { [string]: ProductRecord } = {}
local required: { Quota.Entry } = {}
local requiredById: { [string]: number } = {}
local carted: { [string]: number } = {} -- inside carts (NOT counted until scanned)
local delivered: { [string]: number } = {} -- scanned at a checkout lane (counts toward the quota)
local carried: { [Player]: { string } } = {} -- product ids in hands
local pickedBy: { [Player]: number } = {} -- stats for results
local pending: { [string]: number } = {} -- flying toward a cart right now
local quotaComplete = false
local uidCounter = 0

local function nextUid(): string
	uidCounter += 1
	return "P" .. tostring(uidCounter)
end

local function carriedCount(id: string): number
	local total = 0
	for _, list in carried do
		for _, pid in list do
			if pid == id then
				total += 1
			end
		end
	end
	return total
end

function ProductManager:RemainingNeed(id: string): number
	local need = requiredById[id] or 0
	return need - (delivered[id] or 0) - (carted[id] or 0) - carriedCount(id) - (pending[id] or 0)
end

-- scanned products (what the quota counts)
function ProductManager:CollectedTotal(): number
	local total = 0
	for _, entry in required do
		total += math.min(delivered[entry.id] or 0, entry.need)
	end
	return total
end

-- needed products currently sitting in carts (still have to be scanned)
function ProductManager:InCartTotal(): number
	local total = 0
	for _, entry in required do
		total += math.min(carted[entry.id] or 0, math.max(0, entry.need - (delivered[entry.id] or 0)))
	end
	return total
end

-- bookkeeping: a needed product was placed inside a cart
function ProductManager:RegisterCarted(productId: string)
	carted[productId] = (carted[productId] or 0) + 1
end

-- A cart reached a checkout lane: one product is scanned. Returns true if it counted.
function ProductManager:Deliver(productId: string, byPlayer: Player?): boolean
	if (carted[productId] or 0) <= 0 then
		return false
	end
	carted[productId] -= 1
	delivered[productId] = (delivered[productId] or 0) + 1
	if byPlayer then
		S.GameManager:RecordStat(byPlayer, "scanned", 1)
		-- stock catalogue collection (server-side unlock, once)
		if S.DataManager:Unlock(byPlayer, "prod_" .. productId) then
			Net.fireClient("Notify", byPlayer, "New in your catalogue: " .. (if ProductConfig.ById[productId] then ProductConfig.ById[productId].displayName else productId), "reward", 3)
		end
	end
	ProductManager:Publish()
	return true
end

-- Scan the items a player is carrying directly at a register
function ProductManager:DeliverCarried(player: Player): number
	local hands = carried[player]
	if not hands or #hands == 0 then
		return 0
	end
	local count = #hands
	for _, id in hands do
		delivered[id] = (delivered[id] or 0) + 1
	end
	carried[player] = {}
	ProductManager:Publish()
	return count
end

function ProductManager:QuotaTotal(): number
	return Quota.total(required)
end

function ProductManager:IsQuotaComplete(): boolean
	return quotaComplete
end

function ProductManager:PickedBy(player: Player): number
	return pickedBy[player] or 0
end

local function updatePrompts()
	for _, record in records do
		if record.state == "Available" then
			local stillNeeded = record.needed and ProductManager:RemainingNeed(record.id) > 0
			record.model:SetAttribute("Needed", stillNeeded)
			local container = if stillNeeded then neededModel else otherModel
			if container and record.model.Parent ~= container then
				record.model.Parent = container
			end
			local handle = record.model.PrimaryPart
			local prompt = handle and handle:FindFirstChildOfClass("ProximityPrompt")
			if prompt then
				prompt.Enabled = stillNeeded
			end
		end
	end
end

local function publish()
	ProductManager:Publish()
end

function ProductManager:Publish()
	local list = {}
	for _, entry in required do
		table.insert(list, {
			id = entry.id,
			need = entry.need,
			have = math.min(delivered[entry.id] or 0, entry.need),
			cart = carted[entry.id] or 0,
			carried = carriedCount(entry.id),
		})
	end
	MatchState.setRequired(list)
	MatchState.set("Quota", ProductManager:QuotaTotal())
	MatchState.set("Collected", ProductManager:CollectedTotal())
	MatchState.set("InCart", ProductManager:InCartTotal())
	-- objective tracker: always tell the crew what to do next
	local quota = ProductManager:QuotaTotal()
	local collected = ProductManager:CollectedTotal()
	local inCart = ProductManager:InCartTotal()
	local objective
	if #required == 0 then
		objective = ""
	elseif collected >= quota then
		objective = "Everyone to the SAFE ZONE by the exit"
	elseif collected + inCart >= quota then
		objective = "Push the cart into a CHECKOUT LANE to scan the products"
	elseif collected + inCart > 0 then
		objective = string.format("Find %d more product%s · scan them at a checkout", quota - collected - inCart, if quota - collected - inCart == 1 then "" else "s")
	else
		objective = "Find the products on your list and load them into a cart"
	end
	MatchState.set("Objective", objective)
	for _, player in Players:GetPlayers() do
		local hands = carried[player]
		player:SetAttribute("CarryCount", if hands then #hands else 0)
		player:SetAttribute("Carrying", if hands and #hands > 0 then HttpService:JSONEncode(hands) else "")
	end
	local complete = #required > 0 and ProductManager:CollectedTotal() >= ProductManager:QuotaTotal()
	if complete and not quotaComplete then
		quotaComplete = true
		MatchState.set("QuotaComplete", true)
		S.RoundManager:OnQuotaComplete()
	end
	updatePrompts()
end

----------------------------------------------------------------------
-- spawning
----------------------------------------------------------------------
local excludeWarehouse = false -- Chapter 1: the warehouse is sealed

-- Customer-facing zones: listed products belong on the shelves of their
-- department on the shop floor. Back-of-house spawn points (bakery / meat prep,
-- cold-wing stock rooms, staff storage) are only a fallback so a quota can
-- never become impossible; decoys may still use them.
local SHOP_FLOOR = { SalesFloor = true, FrontEnd = true }

local function spawnPoints(department: string, floorOnly: boolean?): { Attachment }
	local root = workspace:FindFirstChild("ProductSpawns")
	local anchor = root and root:FindFirstChild(department)
	if not anchor then
		return {}
	end
	local list = {}
	for _, child in anchor:GetChildren() do
		if child:IsA("Attachment") then
			local zone = if excludeWarehouse or floorOnly then MapLayout.zoneAt(child.WorldPosition) else nil
			if excludeWarehouse and zone and zone.id == "Warehouse" then
				continue
			end
			if floorOnly and not (zone and SHOP_FLOOR[zone.id]) then
				continue
			end
			table.insert(list, child)
		end
	end
	return list
end

local usedSpawns: { [Attachment]: boolean } = {}
-- bumped by Clear(): work that outlives a day (a product still flying into a
-- cart) checks it so it never touches the next day's store
local generation = 0

local function freeCount(department: string): number
	local n = 0
	for _, attachment in spawnPoints(department) do
		if not usedSpawns[attachment] then
			n += 1
		end
	end
	return n
end

local function takeSpawn(department: string, allowStock: boolean, floorOnly: boolean?): Attachment?
	local candidates = spawnPoints(department, floorOnly)
	if allowStock and not floorOnly and rng:NextNumber() < 0.28 then
		local stock = spawnPoints("Any")
		if #stock > 0 then
			candidates = stock
		end
	end
	for _ = 1, 40 do
		if #candidates == 0 then
			break
		end
		local attachment = candidates[rng:NextInteger(1, #candidates)]
		if not usedSpawns[attachment] then
			usedSpawns[attachment] = true
			return attachment
		end
	end
	-- fallback: any free attachment of the department (same zone rule)
	for _, attachment in spawnPoints(department, floorOnly) do
		if not usedSpawns[attachment] then
			usedSpawns[attachment] = true
			return attachment
		end
	end
	return nil
end

local function createProduct(product: ProductConfig.Product, cf: CFrame, needed: boolean): ProductRecord
	local model = ProductModels.build(product, cf, if needed then neededModel else otherModel)
	local uid = nextUid()
	model.Name = product.id .. "_" .. uid
	model:SetAttribute("UID", uid)
	model:SetAttribute("Needed", needed)
	model:SetAttribute("DisplayName", product.displayName)
	CollectionService:AddTag(model, "Product")
	local record: ProductRecord = { uid = uid, id = product.id, model = model, state = "Available", needed = needed, home = cf }
	records[uid] = record
	if needed then
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "TakePrompt"
		prompt.ActionText = "Take"
		prompt.ObjectText = product.displayName
		prompt.HoldDuration = 0.3
		prompt.MaxActivationDistance = 8
		prompt.RequiresLineOfSight = false -- the engine check is blocked by the shelf board above; the server checks for the shelf back instead
		prompt.KeyboardKeyCode = Enum.KeyCode.E
		prompt.Style = Enum.ProximityPromptStyle.Custom
		prompt.Exclusivity = Enum.ProximityPromptExclusivity.OnePerButton
		prompt.Parent = model.PrimaryPart
		prompt.Triggered:Connect(function(player)
			ProductManager:TryPickup(player, uid)
		end)
	end
	return record
end

-- A free shelf spot for something that is not a product (batteries, snacks).
-- Uses the same spot registry, so it never overlaps a product.
function ProductManager:TakeShelfSpot(): Attachment?
	local root = workspace:FindFirstChild("ProductSpawns")
	if not root then
		return nil
	end
	local departments = {}
	for _, child in root:GetChildren() do
		if child.Name ~= "Any" then
			table.insert(departments, child.Name)
		end
	end
	for _ = 1, 12 do
		if #departments == 0 then
			return nil
		end
		local dept = departments[rng:NextInteger(1, #departments)]
		if freeCount(dept) > 0 then
			return takeSpawn(dept, false)
		end
	end
	return nil
end

function ProductManager:Clear()
	for _, record in records do
		if record.model then
			record.model:Destroy()
		end
	end
	records = {}
	usedSpawns = {}
	generation += 1
	if neededModel and otherModel then
		neededModel:ClearAllChildren()
		otherModel:ClearAllChildren()
	elseif folder then
		folder:ClearAllChildren()
	end
end

function ProductManager:StartDay(totalQuota: number, sealWarehouse: boolean?)
	self:Clear()
	excludeWarehouse = sealWarehouse == true
	carted = {}
	delivered = {}
	carried = {}
	pickedBy = {}
	pending = {}
	quotaComplete = false
	MatchState.set("QuotaComplete", false)
	-- only products whose department actually has spawn points may be on the list
	local ids = {}
	for _, product in ProductConfig.List do
		if #spawnPoints(product.department) >= 4 then
			table.insert(ids, product.id)
		else
			warn("[ProductManager] skipping " .. product.id .. ": department " .. product.department .. " has no spawn points")
		end
	end
	required = Quota.generate(totalQuota, ids, rng, nil)
	local function place(product: ProductConfig.Product, count: number, allowStock: boolean): number
		local placed = 0
		for _ = 1, count do
			-- 1) a shelf of its own department on the shop floor, 2) any spot of
			-- its department (back rooms), 3) general stock - logged loudly
			local attachment = takeSpawn(product.department, false, true)
			if not attachment then
				attachment = takeSpawn(product.department, allowStock) or takeSpawn("Any", false)
				if attachment then
					warn(string.format("[ProductManager] %s: shop-floor shelves of %s are full, placed off the floor", product.id, product.department))
				end
			end
			if not attachment then
				break
			end
			createProduct(product, attachment.WorldCFrame, true)
			placed += 1
		end
		return placed
	end
	-- 1) guarantee the required copies of every entry; if a type runs out of
	--    space, the missing amount moves to another type that has room, so the
	--    TOTAL shown to the players always equals the real requirement
	local i = 1
	while i <= #required do
		local entry = required[i]
		local product = ProductConfig.get(entry.id) :: ProductConfig.Product
		local placed = place(product, entry.need, true)
		if placed < entry.need then
			local missing = entry.need - placed
			entry.need = placed
			local replacement: ProductConfig.Product? = nil
			for _, candidate in ProductConfig.List do
				local inList = false
				for _, e in required do
					if e.id == candidate.id then
						inList = true
					end
				end
				if not inList and freeCount(candidate.department) >= missing then
					replacement = candidate
					break
				end
			end
			if replacement then
				warn(string.format("[ProductManager] %s had no room for %d more; replaced by %s", entry.id, missing, replacement.id))
				table.insert(required, { id = replacement.id, need = missing })
			else
				warn(string.format("[ProductManager] CRITICAL: could not place %d x %s anywhere", missing, entry.id))
			end
		end
		i += 1
	end
	for idx = #required, 1, -1 do
		if required[idx].need <= 0 then
			table.remove(required, idx)
		end
	end
	table.sort(required, function(a, b)
		return a.id < b.id
	end)
	requiredById = {}
	for _, entry in required do
		requiredById[entry.id] = entry.need
	end
	-- 2) optional spare copies (off by default: exactly the listed amount of
	--    needed products exists in the store, e.g. 8 on day 1)
	if GameConfig.ExtraProductRatio > 0 then
		for _, entry in required do
			local product = ProductConfig.get(entry.id) :: ProductConfig.Product
			place(product, math.ceil(entry.need * GameConfig.ExtraProductRatio), true)
		end
	end
	-- decoys: products that are NOT on the list (no prompt, no marker)
	for _ = 1, GameConfig.DecoyProducts do
		local product = ProductConfig.List[rng:NextInteger(1, #ProductConfig.List)]
		if not requiredById[product.id] then
			local attachment = takeSpawn(product.department, false)
			if attachment then
				createProduct(product, attachment.WorldCFrame, false)
			end
		end
	end
	publish()
	return required
end

-- Self-check used before a round and in tests: every required product has at
-- least `need` collectable copies in the world.
function ProductManager:VerifySpawned(): { string }
	local problems = {}
	local available: { [string]: number } = {}
	for _, record in records do
		if record.needed and record.state == "Available" then
			available[record.id] = (available[record.id] or 0) + 1
		end
	end
	for _, entry in required do
		if (available[entry.id] or 0) < entry.need then
			table.insert(problems, string.format("%s: %d placed, %d needed", entry.id, available[entry.id] or 0, entry.need))
		end
	end
	return problems
end

-- During a shift: is every listed product still obtainable? (on a shelf, in a
-- cart, flying into a cart, or already scanned). Used by DiagnosticsService.
function ProductManager:VerifyObtainable(): { string }
	local problems = {}
	local available: { [string]: number } = {}
	for _, record in records do
		if record.needed and record.state == "Available" then
			available[record.id] = (available[record.id] or 0) + 1
		end
	end
	for _, entry in required do
		local missing = self:RemainingNeed(entry.id) - (available[entry.id] or 0)
		if missing > 0 then
			table.insert(problems, string.format("%s: %d copies missing from the store", entry.id, missing))
		end
	end
	return problems
end

function ProductManager:EndDay()
	self:Clear()
	carried = {}
	publish()
end

----------------------------------------------------------------------
-- pickup / carry / drop
----------------------------------------------------------------------
local function animateTo(model: Model, goal: () -> Vector3?, onDone: () -> ())
	local handle = model.PrimaryPart
	if not handle then
		onDone()
		return
	end
	for _, d in model:GetDescendants() do
		if d:IsA("ProximityPrompt") then
			d.Enabled = false
		end
	end
	handle.Anchored = true
	handle.CanCollide = false
	local destination = goal() or handle.Position
	local tween = TweenService:Create(handle, TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
		CFrame = CFrame.new(destination) * handle.CFrame.Rotation * CFrame.Angles(0, math.pi, 0),
	})
	tween:Play()
	tween.Completed:Once(function()
		onDone()
	end)
end

-- Is the product really within reach, not behind a shelf / wall? A ray from
-- the player's head to the product may only stop right at the product (it
-- may graze the shelf board the product stands on).
local losParams = RaycastParams.new()
losParams.FilterType = Enum.RaycastFilterType.Exclude
local function canReach(player: Player, root: BasePart, handle: BasePart): boolean
	local ignore: { Instance } = {}
	for _, other in Players:GetPlayers() do
		if other.Character then
			table.insert(ignore, other.Character)
		end
	end
	for _, name in { "ActiveProducts", "Carts", "Monster", "Batteries", "Pickups" } do
		local f = workspace:FindFirstChild(name)
		if f then
			table.insert(ignore, f)
		end
	end
	-- only a shelf's BACK panel or a wall between you and the product means
	-- "through the shelf"; the shelf boards above / below the product never do
	local eye = root.Position + Vector3.new(0, 1.6, 0)
	for _ = 1, 6 do
		losParams.FilterDescendantsInstances = ignore
		local direction = handle.Position - eye
		local hit = workspace:Raycast(eye, direction, losParams)
		if not hit then
			return true
		end
		local part = hit.Instance
		if part.Name == "Back" or part.Name == "Wall" or (part.CanCollide and part.Size.Y >= 9 and part.Size.X * part.Size.Z > 6) then
			return false
		end
		table.insert(ignore, part)
	end
	return true
end
ProductManager.CanReach = canReach

function ProductManager:TryPickup(player: Player, uid: string)
	local record = records[uid]
	if not record or record.state ~= "Available" or not record.needed then
		return
	end
	if not S.GameManager:IsPlayerActive(player) or player:GetAttribute("Hidden") then
		return
	end
	if not S.RoundManager:CanShop() then
		Net.fireClient("Notify", player, "The shift hasn't started yet.", "info", 2)
		return
	end
	local root = S.CharacterService:GetRoot(player)
	local handle = record.model.PrimaryPart
	if not root or not handle then
		return
	end
	if (root.Position - handle.Position).Magnitude > GameConfig.PickupRange then
		return -- too far (exploit or lag)
	end
	if not canReach(player, root, handle) then
		Net.fireClient("Notify", player, "You can't reach it through the shelf - walk around.", "info", 2)
		return
	end
	if self:RemainingNeed(record.id) <= 0 then
		Net.fireClient("Notify", player, "The team already has enough " .. record.id, "info", 2)
		return
	end
	-- choose destination: nearby cart first, then hands
	-- products go straight into YOUR cart (no hand inventory, 5 per cart)
	local cart = S.CartManager:CartFor(player, GameConfig.CartAutoLoadRange)
	if not cart then
		Net.fireClient("Notify", player, "Grab your cart (E) - products go straight into it.", "warning", 2.5)
		AudioPlayer.play("UIError", root)
		return
	end
	if not S.CartManager:Reserve(cart) then
		Net.fireClient("Notify", player, string.format("Your cart is full (%d/%d) - scan it at the checkout by the exit.", GameConfig.CartCapacity, GameConfig.CartCapacity), "warning", 3)
		AudioPlayer.play("UIError", root)
		return
	end
	-- claim synchronously (anti duplication)
	record.state = "Claimed"
	records[uid] = nil
	pickedBy[player] = (pickedBy[player] or 0) + 1
	S.DataManager:AddStat(player, "productsCollected", 1)
	S.GameManager:RecordStat(player, "products", 1)
	AudioPlayer.play("PickupItem", handle)
	S.NoiseManager:Emit(handle.Position, NoiseConfig.Impulses.ItemPickup, player, "Interact")
	Net.fireClient("PickupFx", player, record.id)
	pending[record.id] = (pending[record.id] or 0) + 1
	local pickupGeneration = generation
	local shelfCFrame = record.home
	-- the product flies off the shelf and drops into the basket
	animateTo(record.model, function()
		return S.CartManager:BasketPosition(cart)
	end, function()
		pending[record.id] = math.max(0, (pending[record.id] or 0) - 1)
		record.model:Destroy()
		if S.CartManager:AddItem(cart, record.id) then
			ProductManager:RegisterCarted(record.id)
			S.NoiseManager:Emit(S.CartManager:BasketPosition(cart) or root.Position, NoiseConfig.Impulses.CartLoad, player, "Cart")
		elseif pickupGeneration == generation then
			-- the cart vanished mid-flight but the day goes on: the product is
			-- still needed, so it goes back where it was taken from (before
			-- this fix it was destroyed and the quota became impossible)
			warn("[ProductManager] cart gone while loading " .. record.id .. "; returning it to the shelf")
			local product = ProductConfig.get(record.id)
			if product then
				createProduct(product, shelfCFrame, true)
			end
		end
		publish()
	end)
end

-- Load everything a player carries into a cart.
function ProductManager:LoadIntoCart(player: Player, cart: Model): number
	local hands = carried[player]
	if not hands or #hands == 0 then
		return 0
	end
	local loaded = 0
	while #hands > 0 do
		local id = hands[#hands]
		if not S.CartManager:AddItem(cart, id) then
			break
		end
		table.remove(hands)
		ProductManager:RegisterCarted(id)
		loaded += 1
	end
	if loaded > 0 then
		local position = S.CartManager:BasketPosition(cart)
		if position then
			S.NoiseManager:Emit(position, NoiseConfig.Impulses.CartLoad, player, "Cart")
			AudioPlayer.playAt("CartLoad", position)
		end
	end
	publish()
	return loaded
end

local function dropOne(player: Player, id: string, position: Vector3, velocity: Vector3)
	local product = ProductConfig.get(id)
	if not product then
		return
	end
	local record = createProduct(product, CFrame.new(position), true)
	local handle = record.model.PrimaryPart :: BasePart
	handle.Anchored = false
	handle.CanCollide = true
	handle.AssemblyLinearVelocity = velocity
	-- the impact makes noise where it lands
	local loudness = math.max(0.35, NoiseConfig.Impulses.ItemDrop * (0.6 + product.weight * 0.6))
	task.delay(0.45, function()
		if handle.Parent then
			S.NoiseManager:Emit(handle.Position, loudness, player, "Drop")
			AudioPlayer.play("DropItem", handle, 0.5 + product.weight)
		end
	end)
	-- settle: anchor again after it stops so it is cheap and stable
	task.delay(3, function()
		if handle.Parent and record.state == "Available" then
			handle.Anchored = true
			handle.CanCollide = false
		end
	end)
end

-- Throw / drop the last carried item (G). A great distraction tool.
function ProductManager:DropOne(player: Player)
	if not S.GameManager:IsPlayerActive(player) or player:GetAttribute("Hidden") then
		return
	end
	local hands = carried[player]
	if not hands or #hands == 0 then
		return
	end
	local root = S.CharacterService:GetRoot(player)
	if not root then
		return
	end
	local id = table.remove(hands) :: string
	local look = root.CFrame.LookVector
	dropOne(player, id, root.Position + look * 2.5 + Vector3.new(0, 1.5, 0), look * 26 + Vector3.new(0, 14, 0))
	publish()
end

function ProductManager:DropAll(player: Player)
	local hands = carried[player]
	if not hands or #hands == 0 then
		return
	end
	local root = S.CharacterService:GetRoot(player)
	local position = if root then root.Position else nil
	for _, id in hands do
		if position then
			local spread = Vector3.new(rng:NextNumber(-12, 12), rng:NextNumber(8, 14), rng:NextNumber(-12, 12))
			dropOne(player, id, position + Vector3.new(0, 1.5, 0), spread)
		end
	end
	carried[player] = {}
	publish()
end

-- A listed product that left a cart without being scanned goes back on a
-- free shelf spot (never duplicated: the cart count is decreased first).
function ProductManager:ReturnToShelf(id: string): boolean
	local product = ProductConfig.get(id)
	if not product or (carted[id] or 0) <= 0 then
		return false
	end
	carted[id] -= 1
	local attachment = takeSpawn(product.department, false, true) or takeSpawn(product.department, true) or takeSpawn("Any", false)
	if attachment then
		createProduct(product, attachment.WorldCFrame, true)
	else
		warn("[ProductManager] no free shelf spot to return " .. id)
	end
	publish()
	return attachment ~= nil
end

function ProductManager:OnCartContentsLost(contents: { string })
	for _, id in contents do
		carted[id] = math.max(0, (carted[id] or 0) - 1)
	end
	publish()
end

function ProductManager:CarriedBy(player: Player): number
	local hands = carried[player]
	return if hands then #hands else 0
end

function ProductManager:RemovePlayer(player: Player)
	self:DropAll(player)
	carried[player] = nil
	publish()
end

function ProductManager:GetRequired(): { Quota.Entry }
	return required
end

function ProductManager:Init(services)
	S = services
end

function ProductManager:Start()
	-- every register can scan what a player carries in their hands
	for _, register in S.Layout.registers or {} do
		local counter = register:FindFirstChild("Counter") :: BasePart?
		if counter then
			local prompt = Instance.new("ProximityPrompt")
			prompt.Name = "ScanPrompt"
			prompt.Enabled = GameConfig.HandCarry -- carts are scanned by rolling them into the lane
			prompt.ActionText = "Scan items"
			prompt.ObjectText = "Checkout"
			prompt.KeyboardKeyCode = Enum.KeyCode.R
			prompt.HoldDuration = 0.5
			prompt.MaxActivationDistance = 9
			prompt.RequiresLineOfSight = false
			prompt.Style = Enum.ProximityPromptStyle.Custom
			prompt.Exclusivity = Enum.ProximityPromptExclusivity.OnePerButton
			prompt.Parent = counter
			prompt.Triggered:Connect(function(player)
				if not S.GameManager:IsPlayerActive(player) or player:GetAttribute("Hidden") then
					return
				end
				local root = S.CharacterService:GetRoot(player)
				if not root or (root.Position - counter.Position).Magnitude > 14 then
					return
				end
				local count = self:DeliverCarried(player)
				if count == 0 then
					Net.fireClient("Notify", player, "Nothing to scan. Bring products (or push a cart into the lane).", "info", 2.5)
					return
				end
				for i = 1, count do
					task.delay((i - 1) * 0.35, function()
						AudioPlayer.play("Scan", counter)
						S.NoiseManager:Emit(counter.Position, 0.17, player, "Interact")
					end)
				end
			end)
		end
	end
	local existing = workspace:FindFirstChild("ActiveProducts")
	if existing then
		existing:Destroy()
	end
	local f = Instance.new("Folder")
	f.Name = "ActiveProducts"
	f.Parent = workspace
	folder = f
	local n = Instance.new("Model")
	n.Name = "Needed"
	n.Parent = f
	neededModel = n
	local o = Instance.new("Model")
	o.Name = "Other"
	o.Parent = f
	otherModel = o
	Net.on("DropItem", function(player)
		self:DropOne(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		carried[player] = nil
		pickedBy[player] = nil
	end)
end

return ProductManager
