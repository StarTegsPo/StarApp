--!strict
-- CartManager: physical shopping carts.
--
-- * Every crew member starts the shift with their OWN cart held in their
--   hands: it is welded to the character (no lag, no wobble) a few studs in
--   front of them, low enough not to block the view.
-- * Release: Q / getting caught / hiding. Grab it again with E. A released
--   cart is a normal physics object again.
-- * An always-on "Upright" AlignOrientation keeps carts from tipping over.
-- * Noise: rolling squeak (continuous, scales with speed) and crashes
--   (sudden deceleration) are registered in NoiseManager.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local GameConfig = require(Shared.Config.GameConfig)
local NoiseConfig = require(Shared.Config.NoiseConfig)
local ProductConfig = require(Shared.Config.ProductConfig)
local Net = require(Shared.Util.Net)
local AudioPlayer = require(Shared.Util.AudioPlayer)
local Props = require(script.Parent.Parent.World.Props)
local ProductModels = require(script.Parent.Parent.World.ProductModels)
local Builder = require(script.Parent.Parent.World.Builder)
local MapLayout = require(Shared.Config.MapLayout)
local ShopConfig = require(Shared.Config.ShopConfig)

local SCAN_INTERVAL = 0.55 -- seconds per scanned product
local SCAN_NOISE = 0.17 -- each beep is a small sound event at the register

local CartManager = {}
local S: any

type CartState = {
	model: Model,
	base: BasePart,
	spawn: CFrame,
	pusher: Player?,
	lastPusher: Player?,
	lastPushTime: number,
	contents: { string },
	prevSpeed: number,
	lastBump: number,
	lastScan: number,
	lastValid: Vector3?, -- last server-validated position
	tippedSince: number?,
	alignPosition: AlignPosition,
	alignOrientation: AlignOrientation,
	upright: AlignOrientation,
	pushPrompt: ProximityPrompt,
	loadPrompt: ProximityPrompt,
	weld: Weld?, -- set while held in a player's hands
	reserved: number, -- products flying into the basket right now
	recentSpeed: number?, -- held carts: decaying max speed (crash detection)
}

local folder: Folder? = nil
local carts: { CartState } = {}
local pushing: { [Player]: CartState } = {}
local rng = Random.new()

local function stateOf(model: Model): CartState?
	for _, cart in carts do
		if cart.model == model then
			return cart
		end
	end
	return nil
end


----------------------------------------------------------------------
-- cosmetic cart skins (ShopConfig kind "CartSkin"): colours / material only,
-- never size, collision, speed or capacity
----------------------------------------------------------------------
local WIRE_PARTS = { Rail = true, RailLow = true, Bar = true, Leg = true, RailEnd = true, BasketBottom = true, Tray = true, HandleArm = true, Frame = true }
local ACCENT_PARTS = { Handle = true, SeatFlap = true, Plate = true }

local function applySkin(model: Model, skinId: string?)
	local item = ShopConfig.ById[skinId or ""] or ShopConfig.ById[ShopConfig.Defaults.CartSkin]
	if not item or model:GetAttribute("Skin") == item.id then
		return
	end
	model:SetAttribute("Skin", item.id)
	for _, d in model:GetChildren() do
		if d:IsA("BasePart") then
			if WIRE_PARTS[d.Name] and item.color then
				d.Color = if d.Name == "Frame" then item.color:Lerp(Color3.new(0, 0, 0), 0.25) else item.color
				d.Material = item.material or (if d.Name == "BasketBottom" or d.Name == "Tray" then Enum.Material.DiamondPlate else Enum.Material.Metal)
			elseif ACCENT_PARTS[d.Name] and item.accent then
				d.Color = item.accent
			end
		end
	end
end

local function skinOf(player: Player?): string?
	local id = player and player:GetAttribute("CartSkin")
	return if type(id) == "string" then id else nil
end

-- the owner's HUD shows how full their cart is (CartCount / CartCapacity)
local function updateOwnerCount(cart: CartState)
	local ownerId = cart.model:GetAttribute("Owner")
	local owner = if typeof(ownerId) == "number" then Players:GetPlayerByUserId(ownerId) else nil
	if owner then
		owner:SetAttribute("CartCount", #cart.contents + cart.reserved)
	end
end

local function updatePrompts(cart: CartState)
	cart.pushPrompt.ActionText = if cart.pusher then "Release" else "Grab"
	cart.pushPrompt.Enabled = cart.pusher == nil -- your own cart: Q to let go
	cart.pushPrompt.ObjectText = "Cart " .. tostring(cart.model:GetAttribute("CartIndex"))
	cart.loadPrompt.ObjectText = string.format("%d items inside", #cart.contents)
end

function CartManager:Release(cart: CartState)
	local pusher = cart.pusher
	if cart.weld then
		cart.weld:Destroy()
		cart.weld = nil
		cart.base.Massless = false
		local hull = cart.model:FindFirstChild("Hull")
		if hull and hull:IsA("BasePart") then
			hull.CanCollide = true
		end
	end
	cart.alignPosition.Enabled = false
	cart.alignOrientation.Enabled = false
	cart.upright.Enabled = true
	cart.alignPosition.Attachment1 = nil
	cart.alignOrientation.Attachment1 = nil
	if pusher then
		pushing[pusher] = nil
		pusher:SetAttribute("Pushing", false)
		pusher:SetAttribute("CartLoad", 0)
		cart.lastPusher = pusher
		cart.lastPushTime = os.clock()
	end
	cart.pusher = nil
	-- give physics back to the server after it settles (keeps crash detection authoritative)
	task.delay(1.5, function()
		if not cart.pusher and cart.base.Parent then
			pcall(function()
				cart.base:SetNetworkOwner(nil)
			end)
		end
	end)
	updatePrompts(cart)
end

function CartManager:ReleaseByPlayer(player: Player)
	local cart = pushing[player]
	if cart then
		self:Release(cart)
	end
end

-- force: the server hands the cart over (starter cart, respawn) - allowed
-- outside the active phase (e.g. during the shift intro)
function CartManager:Push(player: Player, cart: CartState, force: boolean?)
	if cart.pusher == player then
		return -- it stays in your hands
	end
	if cart.pusher then
		Net.fireClient("Notify", player, cart.pusher.DisplayName .. " is pushing this cart", "info", 2)
		return
	end
	local owner = cart.model:GetAttribute("Owner")
	if typeof(owner) == "number" and owner ~= player.UserId and Players:GetPlayerByUserId(owner) then
		Net.fireClient("Notify", player, "That's a teammate's cart.", "info", 2)
		return
	end
	if player:GetAttribute("Hidden") or not player:GetAttribute("Alive") then
		return
	end
	if not force and not S.GameManager:IsPlayerActive(player) then
		return
	end
	local root = S.CharacterService:GetRoot(player)
	if not root or (not force and (root.Position - cart.base.Position).Magnitude > 10) then
		return
	end
	self:ReleaseByPlayer(player)
	-- the cart is held in the hands: welded to the character, centred 3.4
	-- studs ahead, wheels on the floor (the root height is measured, avatars
	-- differ). Massless + no collision with players -> movement unaffected.
	local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	look = if look.Magnitude > 0.1 then look.Unit else Vector3.new(0, 0, -1)
	local rootHeight = 3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { player.Character :: Instance, cart.model }
	local down = workspace:Raycast(root.Position, Vector3.new(0, -12, 0), params)
	if down then
		rootHeight = math.clamp(root.Position.Y - down.Position.Y, 1.5, 6)
	end
	cart.alignPosition.Enabled = false
	cart.alignOrientation.Enabled = false
	cart.upright.Enabled = false
	cart.base.AssemblyLinearVelocity = Vector3.zero
	cart.base.AssemblyAngularVelocity = Vector3.zero
	local floorUnderRoot = root.Position.Y - rootHeight
	local front = root.Position + look * 3.4
	cart.model:PivotTo(CFrame.lookAt(Vector3.new(front.X, floorUnderRoot + 0.75, front.Z), Vector3.new(front.X, floorUnderRoot + 0.75, front.Z) + look))
	cart.base.Massless = true
	-- a held cart never physically scrapes shelves (that shoved the player
	-- sideways); crashes are detected geometrically instead (obstacleAhead)
	local hull = cart.model:FindFirstChild("Hull")
	if hull and hull:IsA("BasePart") then
		hull.CanCollide = false
	end
	local weld = Instance.new("Weld")
	weld.Name = "HandWeld"
	weld.Part0 = root
	weld.Part1 = cart.base
	weld.C0 = CFrame.new(0, 0.75 - rootHeight, -3.4)
	weld.C1 = CFrame.identity
	weld.Parent = cart.base
	cart.weld = weld
	cart.pusher = player
	cart.lastValid = nil
	pushing[player] = cart
	player:SetAttribute("Pushing", true)
	player:SetAttribute("CartLoad", self:LoadFactor(cart))
	cart.model:SetAttribute("Owner", cart.model:GetAttribute("Owner") or player.UserId)
	if cart.model:GetAttribute("Owner") == player.UserId then
		applySkin(cart.model, skinOf(player))
	end
	updatePrompts(cart)
end

-- re-paint the player's own cart (they equipped another skin)
function CartManager:ApplySkinFor(player: Player)
	for _, cart in carts do
		if cart.model:GetAttribute("Owner") == player.UserId and cart.model.Parent then
			applySkin(cart.model, skinOf(player))
		end
	end
end

local function createCart(index: number, cf: CFrame): CartState
	local model = Props.cart(folder :: Folder, cf, index)
	local base = model.PrimaryPart :: BasePart
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.CollisionGroup = "Cart"
		end
	end
	-- attachments
	local pushPoint = Instance.new("Attachment")
	pushPoint.Name = "PushPoint"
	pushPoint.CFrame = CFrame.new(0, 0, 3.2) -- handle side
	pushPoint.Parent = base
	local center = Instance.new("Attachment")
	center.Name = "Center"
	center.Parent = base
	local upAxis = Instance.new("Attachment")
	upAxis.Name = "UpAxis"
	upAxis.CFrame = CFrame.Angles(0, 0, math.rad(90)) -- attachment X axis -> world up
	upAxis.Parent = base

	local alignPosition = Instance.new("AlignPosition")
	alignPosition.Name = "PushAlign"
	alignPosition.Attachment0 = pushPoint
	alignPosition.MaxForce = 9000
	alignPosition.Responsiveness = 35
	alignPosition.Enabled = false
	alignPosition.Parent = base

	local alignOrientation = Instance.new("AlignOrientation")
	alignOrientation.Name = "PushOrient"
	alignOrientation.Attachment0 = center
	alignOrientation.MaxTorque = 30000
	alignOrientation.Responsiveness = 30
	alignOrientation.Enabled = false
	alignOrientation.Parent = base

	local upright = Instance.new("AlignOrientation")
	upright.Name = "Upright"
	upright.Mode = Enum.OrientationAlignmentMode.OneAttachment
	upright.Attachment0 = upAxis
	upright.AlignType = Enum.AlignType.PrimaryAxisParallel
	upright.PrimaryAxis = Vector3.yAxis
	upright.MaxTorque = 20000
	upright.Responsiveness = 25
	upright.Parent = base

	local handle = model:FindFirstChild("Handle") :: BasePart
	local pushPrompt = Instance.new("ProximityPrompt")
	pushPrompt.Name = "PushPrompt"
	pushPrompt.ActionText = "Grab"
	pushPrompt.KeyboardKeyCode = Enum.KeyCode.E
	pushPrompt.GamepadKeyCode = Enum.KeyCode.ButtonX
	pushPrompt.HoldDuration = 0
	pushPrompt.MaxActivationDistance = 7
	pushPrompt.RequiresLineOfSight = false
	pushPrompt.Style = Enum.ProximityPromptStyle.Custom
	pushPrompt.Exclusivity = Enum.ProximityPromptExclusivity.OnePerButton
	pushPrompt.Parent = handle

	local hull = model:FindFirstChild("Hull") :: BasePart
	local loadPrompt = Instance.new("ProximityPrompt")
	loadPrompt.Name = "LoadPrompt"
	loadPrompt.ActionText = "Load items"
	loadPrompt.KeyboardKeyCode = Enum.KeyCode.R
	loadPrompt.GamepadKeyCode = Enum.KeyCode.ButtonY
	loadPrompt.HoldDuration = 0.25
	loadPrompt.MaxActivationDistance = GameConfig.CartLoadRange
	loadPrompt.RequiresLineOfSight = false
	loadPrompt.Style = Enum.ProximityPromptStyle.Custom
	loadPrompt.Exclusivity = Enum.ProximityPromptExclusivity.OnePerButton
	loadPrompt.Parent = hull
	loadPrompt.Enabled = GameConfig.HandCarry -- no hand inventory: products go straight into the cart

	local cart: CartState = {
		model = model,
		base = base,
		spawn = cf,
		pusher = nil,
		lastPusher = nil,
		lastPushTime = 0,
		contents = {},
		prevSpeed = 0,
		lastBump = 0,
		lastScan = 0,
		lastValid = nil,
		tippedSince = nil,
		alignPosition = alignPosition,
		alignOrientation = alignOrientation,
		upright = upright,
		pushPrompt = pushPrompt,
		loadPrompt = loadPrompt,
		weld = nil,
		reserved = 0,
	}
	pushPrompt.Triggered:Connect(function(player)
		CartManager:Push(player, cart)
	end)
	loadPrompt.Triggered:Connect(function(player)
		if not S.GameManager:IsPlayerActive(player) or player:GetAttribute("Hidden") then
			return
		end
		local root = S.CharacterService:GetRoot(player)
		if not root or (root.Position - base.Position).Magnitude > GameConfig.CartLoadRange + 3 then
			return
		end
		local loaded = S.ProductManager:LoadIntoCart(player, model)
		if loaded == 0 then
			Net.fireClient("Notify", player, if S.ProductManager:CarriedBy(player) > 0 then "This cart is full" else "You are not carrying anything", "info", 2)
		end
	end)
	updatePrompts(cart)
	pcall(function()
		base:SetNetworkOwner(nil)
	end)
	return cart
end

----------------------------------------------------------------------
-- contents
----------------------------------------------------------------------
function CartManager:AddItem(model: Model, productId: string): boolean
	local cart = stateOf(model)
	if cart and cart.reserved > 0 then
		cart.reserved -= 1
	end
	if not cart or not model.Parent or #cart.contents >= GameConfig.CartCapacity then
		return false
	end
	table.insert(cart.contents, productId)
	model:SetAttribute("Items", #cart.contents)
	CartManager:UpdateWeight(cart)
	local product = ProductConfig.get(productId)
	local contentsFolder = model:FindFirstChild("Contents")
	if product and contentsFolder then
		local n = #cart.contents
		local slot = Props.CartSlots[((n - 1) % #Props.CartSlots) + 1]
		-- the REAL product model (same look as on the shelf), welded into the basket
		local slotCF = cart.base.CFrame * CFrame.new(0, -0.75, 0) * slot * CFrame.new(0, -0.55, 0) * CFrame.Angles(0, rng:NextNumber(-0.4, 0.4), 0)
		local ok, item = pcall(function()
			return ProductModels.build(product, slotCF, nil)
		end)
		if ok and item then
			item.Name = productId
			local handle = item.PrimaryPart
			for _, d in item:GetDescendants() do
				if d:IsA("BasePart") then
					d.Anchored = false
					d.CanCollide = false
					d.CanQuery = false
					d.CanTouch = false
					d.Massless = true
					d.CastShadow = false
					d.CollisionGroup = "Cart"
					-- detail parts are already welded to the handle (ProductModels);
					-- only a part without a handle weld goes straight onto the base
					if d ~= handle and not (handle and d:FindFirstChildWhichIsA("WeldConstraint")) then
						local weld = Instance.new("WeldConstraint")
						weld.Part0 = cart.base
						weld.Part1 = d
						weld.Parent = d
					end
				elseif d:IsA("ProximityPrompt") then
					d:Destroy()
				end
			end
			-- the handle hangs on a Weld (not a WeldConstraint): its C0 offset can be
			-- animated on the client (items hop when the cart crashes, see
			-- CartFeelController) without ever moving the server copy
			if handle then
				local basketWeld = Instance.new("Weld")
				basketWeld.Name = "BasketWeld"
				basketWeld.Part0 = cart.base
				basketWeld.Part1 = handle
				basketWeld.C0 = cart.base.CFrame:ToObjectSpace(handle.CFrame)
				basketWeld.C1 = CFrame.identity
				basketWeld.Parent = handle
			end
			item.Parent = contentsFolder
		end
	end
	updatePrompts(cart)
	updateOwnerCount(cart)
	return true
end

-- A loaded cart is heavier: slower to push, sluggish to steer, louder to roll.
function CartManager:LoadFactor(cart: CartState): number
	return math.clamp(#cart.contents / GameConfig.CartCapacity, 0, 1)
end

function CartManager:UpdateWeight(cart: CartState)
	local load = self:LoadFactor(cart)
	cart.alignPosition.Responsiveness = 35 - 14 * load
	cart.alignOrientation.Responsiveness = 30 - 12 * load
	if cart.pusher then
		cart.pusher:SetAttribute("CartLoad", load)
	end
end

-- Removes the most recently loaded product (for scanning). Returns its id.
function CartManager:RemoveItem(cart: CartState): string?
	local id = table.remove(cart.contents)
	if not id then
		return nil
	end
	cart.model:SetAttribute("Items", #cart.contents)
	local contentsFolder = cart.model:FindFirstChild("Contents")
	if contentsFolder then
		local children = contentsFolder:GetChildren()
		local last = children[#children]
		if last then
			last:Destroy()
		end
	end
	self:UpdateWeight(cart)
	updatePrompts(cart)
	updateOwnerCount(cart)
	return id
end

-- checkout screen reacts to a scan ("ITEM SCANNED" in green for a moment)
local flashTokens: { [Instance]: number } = {}
function CartManager:FlashRegister(position: Vector3)
	local best, bestDistance = nil, 30
	for _, register in S.Layout.registers or {} do
		local counter = register:FindFirstChild("Counter") :: BasePart?
		if counter and (counter.Position - position).Magnitude < bestDistance then
			best, bestDistance = register, (counter.Position - position).Magnitude
		end
	end
	local screen = best and best:FindFirstChild("Screen")
	local label = screen and screen:FindFirstChildWhichIsA("TextLabel", true)
	if not label then
		return
	end
	local token = (flashTokens[label] or 0) + 1
	flashTokens[label] = token
	label.Text = "ITEM SCANNED"
	label.TextColor3 = Color3.fromRGB(120, 255, 150)
	task.delay(0.45, function()
		if flashTokens[label] == token then
			label.Text = "LANE CLOSED"
			label.TextColor3 = Color3.fromRGB(200, 60, 50)
		end
	end)
end

function CartManager:BasketPosition(model: Model): Vector3?
	local cart = stateOf(model)
	if not cart or not cart.base.Parent then
		return nil
	end
	return (cart.base.CFrame * CFrame.new(0, 1.8, 0)).Position
end

-- The cart a player's pickups go into: the one in their hands, else their
-- own cart nearby, else any cart nearby with room.
function CartManager:CartFor(player: Player, range: number): Model?
	local held = pushing[player]
	if held then
		return held.model
	end
	local root = S.CharacterService:GetRoot(player)
	if not root then
		return nil
	end
	local best, bestDistance = nil, range
	for _, cart in carts do
		local d = (cart.base.Position - root.Position).Magnitude
		local own = cart.model:GetAttribute("Owner") == player.UserId
		if d <= range and (own or d < bestDistance) then
			best, bestDistance = cart.model, if own then -1 else d
		end
	end
	return best
end

-- reserve a basket slot for a product that is flying in (false = full)
function CartManager:Reserve(model: Model): boolean
	local cart = stateOf(model)
	if not cart or #cart.contents + cart.reserved >= GameConfig.CartCapacity then
		return false
	end
	cart.reserved += 1
	updateOwnerCount(cart)
	return true
end

function CartManager:FreeSlots(model: Model): number
	local cart = stateOf(model)
	return if cart then GameConfig.CartCapacity - #cart.contents - cart.reserved else 0
end

-- Nearest cart to a position (prefers the one the player is pushing).
function CartManager:NearestCart(position: Vector3, range: number, player: Player?): Model?
	if player and pushing[player] then
		local own = pushing[player]
		if #own.contents < GameConfig.CartCapacity then
			return own.model
		end
	end
	local best, bestDistance = nil, range
	for _, cart in carts do
		local d = (cart.base.Position - position).Magnitude
		if d <= bestDistance and #cart.contents < GameConfig.CartCapacity then
			best, bestDistance = cart.model, d
		end
	end
	return best
end

function CartManager:TotalItems(): number
	local total = 0
	for _, cart in carts do
		total += #cart.contents
	end
	return total
end

----------------------------------------------------------------------
-- lifecycle
----------------------------------------------------------------------
function CartManager:SpawnForDay(playerCount: number)
	self:Clear()
	local spawns = S.Layout.cartSpawns
	local count = math.clamp(playerCount + 1, 2, #spawns)
	for i = 1, count do
		table.insert(carts, createCart(i, spawns[i]))
	end
end

-- Starter cart: placed right in front of the player and attached at once.
function CartManager:GiveStarterCart(player: Player): Model?
	if pushing[player] or not folder then
		return if pushing[player] then pushing[player].model else nil
	end
	for _, existing in carts do
		if existing.model:GetAttribute("Owner") == player.UserId and existing.base.Parent then
			if existing.pusher then
				return nil -- a teammate holds it
			end
			-- never a second cart: bring the existing one (with its products)
			local root = S.CharacterService:GetRoot(player)
			if root then
				local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
				look = if look.Magnitude > 0.1 then look.Unit else Vector3.new(0, 0, -1)
				local at = root.Position + look * 4
				existing.model:PivotTo(CFrame.lookAt(Vector3.new(at.X, 0.1, at.Z), Vector3.new(at.X, 0.1, at.Z) + look))
			end
			self:Push(player, existing, true)
			return existing.model
		end
	end
	local root = S.CharacterService:GetRoot(player)
	if not root then
		return nil
	end
	local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	look = if look.Magnitude > 0.1 then look.Unit else Vector3.new(0, 0, -1)
	local at = root.Position + look * 4
	local cf = CFrame.lookAt(Vector3.new(at.X, 0.1, at.Z), Vector3.new(at.X, 0.1, at.Z) + look)
	local cart = createCart(#carts + 1, cf)
	cart.model:SetAttribute("Owner", player.UserId)
	table.insert(carts, cart)
	self:Push(player, cart, true)
	return cart.model
end

-- Safety net (DiagnosticsService): a player owning several carts keeps the
-- one in hands (or the fullest) - the others' products move into it first.
function CartManager:RemoveDuplicateCarts(player: Player): number
	local owned = {}
	for _, cart in carts do
		if cart.model:GetAttribute("Owner") == player.UserId then
			table.insert(owned, cart)
		end
	end
	if #owned <= 1 then
		return 0
	end
	table.sort(owned, function(a, b)
		if (a.pusher == player) ~= (b.pusher == player) then
			return a.pusher == player
		end
		return #a.contents > #b.contents
	end)
	local keep = owned[1]
	local removed = 0
	for i = 2, #owned do
		local extra = owned[i]
		for _, id in extra.contents do
			if #keep.contents < GameConfig.CartCapacity then
				self:AddItem(keep.model, id)
			else
				S.ProductManager:ReturnToShelf(id) -- never lose a listed product
			end
		end
		extra.contents = {}
		if extra.pusher then
			self:Release(extra)
		end
		extra.model:Destroy()
		local index = table.find(carts, extra)
		if index then
			table.remove(carts, index)
		end
		removed += 1
	end
	return removed
end

-- Grab your own cart again when it stands close by (after hiding).
function CartManager:RegrabIfNear(player: Player, range: number)
	if pushing[player] or not S.GameManager:IsPlayerActive(player) or player:GetAttribute("Hidden") then
		return
	end
	local root = S.CharacterService:GetRoot(player)
	if not root then
		return
	end
	for _, cart in carts do
		if cart.model:GetAttribute("Owner") == player.UserId and not cart.pusher and (cart.base.Position - root.Position).Magnitude <= range then
			self:Push(player, cart, true)
			return
		end
	end
end

-- After a respawn: bring the player's own cart (with its contents) back.
function CartManager:ReturnOwnedCart(player: Player): Model?
	if pushing[player] then
		return pushing[player].model
	end
	local root = S.CharacterService:GetRoot(player)
	if not root then
		return nil
	end
	for _, cart in carts do
		if cart.model:GetAttribute("Owner") == player.UserId and cart.base.Parent then
			if cart.pusher then
				return nil -- a teammate took it over
			end
			local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
			look = if look.Magnitude > 0.1 then look.Unit else Vector3.new(0, 0, -1)
			local at = root.Position + look * 4
			cart.base.AssemblyLinearVelocity = Vector3.zero
			cart.base.AssemblyAngularVelocity = Vector3.zero
			cart.model:PivotTo(CFrame.lookAt(Vector3.new(at.X, 0.1, at.Z), Vector3.new(at.X, 0.1, at.Z) + look))
			cart.lastValid = nil
			self:Push(player, cart, true)
			return cart.model
		end
	end
	return if GameConfig.StarterCart then self:GiveStarterCart(player) else nil
end

function CartManager:Clear()
	for player in pushing do
		player:SetAttribute("Pushing", false)
		player:SetAttribute("CartLoad", 0)
	end
	for _, cart in carts do
		for _, p in { cart.pusher, cart.lastPusher } do
			if p then
				p:SetAttribute("Pushing", false)
				p:SetAttribute("CartLoad", 0)
			end
		end
	end
	pushing = {}
	for _, cart in carts do
		cart.model:Destroy()
	end
	carts = {}
end

local function respawnCart(cart: CartState)
	if cart.pusher then
		CartManager:Release(cart)
	end
	cart.base.AssemblyLinearVelocity = Vector3.zero
	cart.base.AssemblyAngularVelocity = Vector3.zero
	cart.model:PivotTo(cart.spawn)
	cart.lastValid = nil
end

-- Is there a solid obstacle (shelf, wall, fridge...) in a thin box right in
-- front of the basket? Characters, carts, products and pickups don't count.
local overlap = OverlapParams.new()
overlap.FilterType = Enum.RaycastFilterType.Exclude
overlap.RespectCanCollide = true
local function obstacleAhead(cart: CartState, _pusher: Player): boolean
	local ignore: { Instance } = {}
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(ignore, p.Character)
		end
	end
	for _, name in { "Carts", "ActiveProducts", "Pickups", "Monster", "Batteries" } do
		local f = workspace:FindFirstChild(name)
		if f then
			table.insert(ignore, f)
		end
	end
	overlap.FilterDescendantsInstances = ignore
	-- basket front is ~1.95 studs ahead of the base centre; floor is 0.75 below
	local box = cart.base.CFrame * CFrame.new(0, 1.6, -2.3)
	local parts = workspace:GetPartBoundsInBox(box, Vector3.new(2.2, 1.2, 0.6), overlap)
	return #parts > 0
end

CartManager.ObstacleAhead = function(model: Model): boolean
	local cart = stateOf(model)
	return cart ~= nil and obstacleAhead(cart, (nil :: any))
end

local accumulator = 0
local function step(dt: number)
	for _, cart in carts do
		local base = cart.base
		if not base.Parent then
			continue
		end
		-- fell out of the map
		if base.Position.Y < -30 then
			respawnCart(cart)
			continue
		end
		-- tipped over for too long -> stand it back up
		if not cart.weld and base.CFrame.UpVector.Y < 0.5 then
			cart.tippedSince = cart.tippedSince or os.clock()
			if os.clock() - (cart.tippedSince :: number) > 2 then
				cart.tippedSince = nil
				local pos = base.Position
				local look = base.CFrame.LookVector * Vector3.new(1, 0, 1)
				if look.Magnitude < 0.1 then
					look = Vector3.new(0, 0, -1)
				end
				cart.model:PivotTo(CFrame.lookAt(pos + Vector3.new(0, 2, 0), pos + Vector3.new(0, 2, 0) + look))
				cart.lastValid = nil
			end
		else
			cart.tippedSince = nil
		end
		local pusher = cart.pusher
		-- auto release when the player is gone/far (stuck on a shelf corner)
		if pusher then
			local root = S.CharacterService:GetRoot(pusher)
			if not root or not S.GameManager:IsPlayerActive(pusher) or (not cart.weld and (root.Position - base.Position).Magnitude > 11) then
				CartManager:Release(cart)
				pusher = nil
			end
		end
		-- server-side movement validation (the pusher owns the cart's physics):
		-- positions are sampled every tick; impossible jumps, leaving the store or
		-- drifting away from the pusher reset the cart to its last valid position
		local position = base.Position
		local lastValid = cart.lastValid
		if cart.weld then
			lastValid = nil -- welded to a character: the character is what moves
		end
		if lastValid then
			local jump = (Vector3.new(position.X, 0, position.Z) - Vector3.new(lastValid.X, 0, lastValid.Z)).Magnitude
			local outside = math.abs(position.X) > 498 or math.abs(position.Z) > 498 or position.Y > 30
			if jump > 40 * math.max(dt, 0.1) + 4 or outside then
				warn("[CartManager] invalid cart movement - resetting " .. cart.model.Name)
				if cart.pusher then
					CartManager:Release(cart)
				end
				base.AssemblyLinearVelocity = Vector3.zero
				base.AssemblyAngularVelocity = Vector3.zero
				pcall(function()
					base:SetNetworkOwner(nil)
				end)
				cart.model:PivotTo(CFrame.new(lastValid + Vector3.new(0, 1, 0)) * base.CFrame.Rotation)
				position = lastValid
			end
		end
		cart.lastValid = position
		local v = base.AssemblyLinearVelocity
		local speed = Vector3.new(v.X, 0, v.Z).Magnitude
		-- the pusher owns the cart's physics: never accept impossible speeds
		-- (flinging exploit / physics glitch) - stop it and take ownership back
		if speed > 34 and not cart.weld then
			if cart.pusher then
				CartManager:Release(cart)
			end
			base.AssemblyLinearVelocity = Vector3.zero
			base.AssemblyAngularVelocity = Vector3.zero
			pcall(function()
				base:SetNetworkOwner(nil)
			end)
			speed = 0
		end
		local decel = (cart.prevSpeed - speed)
		local noiseOwner = pusher or (if os.clock() - cart.lastPushTime < 4 then cart.lastPusher else nil)
		-- crash detection
		local bumped = false
		local bumpStrength = 0
		if cart.weld and pusher then
			-- held cart: a REAL obstacle right in front of the basket while the
			-- player, already moving, keeps pushing into it (replicated speed
			-- jitter can never fake a crash any more)
			-- forward speed only (turning beside a shelf is not a crash)
			local look = base.CFrame.LookVector
			local forwardSpeed = math.max(0, v.X * look.X + v.Z * look.Z)
			cart.recentSpeed = math.max(forwardSpeed, (cart.recentSpeed or 0) - dt * 12)
			local humanoid = S.CharacterService:GetHumanoid(pusher)
			local flatLook = Vector3.new(look.X, 0, look.Z)
			local pushing = humanoid ~= nil and flatLook.Magnitude > 0.1 and humanoid.MoveDirection:Dot(flatLook.Unit) > 0.5
			if pushing and cart.recentSpeed > 7 and os.clock() - cart.lastBump > 1.2 then
				local hit = obstacleAhead(cart, pusher)
				if hit then
					bumped = true
					bumpStrength = math.clamp((cart.recentSpeed - 7) / 12, 0, 1)
				end
			end
		elseif cart.prevSpeed > 6 and decel > 5 and os.clock() - cart.lastBump > 0.6 then
			bumped = true -- a free-rolling cart that stopped dead
			bumpStrength = math.clamp((decel - 5) / 18, 0, 1)
		end
		if bumped then
			cart.lastBump = os.clock()
			local t = bumpStrength
			local loudness = NoiseConfig.Impulses.CartBumpMin + (NoiseConfig.Impulses.CartBumpMax - NoiseConfig.Impulses.CartBumpMin) * t
			S.NoiseManager:Emit(base.Position, loudness, noiseOwner, "Cart")
			AudioPlayer.play("CartBump", base, 0.8 + t * 0.6)
			if noiseOwner then
				Net.fireClient("Notify", noiseOwner, "CRASH! That was loud - it heard you.", "danger", 2)
			end
		end
		-- rolling squeak counts toward the owner's noise meter
		local load = CartManager:LoadFactor(cart)
		-- checkout lane: scan one product at a time while the cart stands in the lane
		if #cart.contents > 0 and speed < 7 and MapLayout.inCheckout(base.Position) and os.clock() - cart.lastScan >= SCAN_INTERVAL then
			cart.lastScan = os.clock()
			local id = CartManager:RemoveItem(cart)
			if id then
				local scanner = noiseOwner or cart.lastPusher
				if S.ProductManager:Deliver(id, scanner) then
					AudioPlayer.play("Scan", base)
					CartManager:FlashRegister(base.Position)
					S.NoiseManager:Emit(base.Position, SCAN_NOISE, scanner, "Interact")
				end
			end
		end
		-- rolling wheels: quiet continuous noise (NoiseConfig.Impulses.CartRolling)
		if NoiseConfig.Impulses.CartRolling > 0 and speed > 3 and noiseOwner then
			S.NoiseManager:AddContinuous(noiseOwner, NoiseConfig.Impulses.CartRolling * (1 + load * 0.6) * math.clamp(speed / 18, 0, 1.4) * S.ClassService:Mod(noiseOwner, "cartNoise", 1) * S.UpgradeService:Mod("cartNoise", 1))
		end
		cart.prevSpeed = speed
	end
end

function CartManager:Init(services)
	S = services
end

function CartManager:Start()
	local existing = workspace:FindFirstChild("Carts")
	if existing then
		existing:Destroy()
	end
	local f = Instance.new("Folder")
	f.Name = "Carts"
	f.Parent = workspace
	folder = f
	Net.on("CartAction", function(player, action)
		-- the cart can't be thrown away: the player only ever takes it BACK
		-- (after hiding / being caught it waits where you left it)
		if (action == "Toggle" or action == "Grab") and not pushing[player] then
			self:RegrabIfNear(player, 12)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		self:ReleaseByPlayer(player)
	end)
	RunService.Heartbeat:Connect(function(dt)
		accumulator += dt
		if accumulator >= 0.1 then
			local elapsed = accumulator
			accumulator = 0
			step(elapsed)
		end
	end)
end

return CartManager
