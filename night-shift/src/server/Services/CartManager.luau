--!strict
-- CartManager: physical shopping carts.
--
-- * Push: AlignPosition + AlignOrientation attach the cart handle in front of
--   the player. The pusher gets network ownership => smooth on their screen.
-- * Release: Q / prompt again / getting hit / hiding. A released cart keeps
--   its momentum (you can shove it away as a distraction!).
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
local Builder = require(script.Parent.Parent.World.Builder)
local MapLayout = require(Shared.Config.MapLayout)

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

local function gripAttachment(player: Player): Attachment?
	local root = S.CharacterService:GetRoot(player)
	if not root then
		return nil
	end
	local grip = root:FindFirstChild("CartGrip")
	if grip and grip:IsA("Attachment") then
		return grip
	end
	local attachment = Instance.new("Attachment")
	attachment.Name = "CartGrip"
	-- handle sits in front of the player's hips
	attachment.CFrame = CFrame.new(0, -1.9, -2.0)
	attachment.Parent = root
	return attachment
end

local function updatePrompts(cart: CartState)
	cart.pushPrompt.ActionText = if cart.pusher then "Release" else "Push"
	cart.pushPrompt.ObjectText = "Cart " .. tostring(cart.model:GetAttribute("CartIndex"))
	cart.loadPrompt.ObjectText = string.format("%d items inside", #cart.contents)
end

function CartManager:Release(cart: CartState)
	local pusher = cart.pusher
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

function CartManager:Push(player: Player, cart: CartState)
	if cart.pusher == player then
		self:Release(cart)
		return
	end
	if cart.pusher then
		Net.fireClient("Notify", player, cart.pusher.DisplayName .. " is pushing this cart", "info", 2)
		return
	end
	if not S.GameManager:IsPlayerActive(player) or player:GetAttribute("Hidden") then
		return
	end
	local root = S.CharacterService:GetRoot(player)
	if not root or (root.Position - cart.base.Position).Magnitude > 10 then
		return
	end
	self:ReleaseByPlayer(player)
	local grip = gripAttachment(player)
	if not grip then
		return
	end
	-- face the cart the same way as the player before attaching (no violent spin)
	local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	if look.Magnitude > 0.1 then
		local target = root.CFrame * grip.CFrame * CFrame.new(0, 0, -3.2)
		cart.model:PivotTo(CFrame.lookAt(Vector3.new(target.X, cart.base.Position.Y, target.Z), Vector3.new(target.X, cart.base.Position.Y, target.Z) + look))
	end
	cart.pusher = player
	cart.lastValid = nil -- the server just moved it in front of the player
	pushing[player] = cart
	player:SetAttribute("Pushing", true)
	player:SetAttribute("CartLoad", self:LoadFactor(cart))
	cart.alignPosition.Attachment1 = grip
	cart.alignOrientation.Attachment1 = grip
	cart.upright.Enabled = false
	cart.alignPosition.Enabled = true
	cart.alignOrientation.Enabled = true
	pcall(function()
		cart.base:SetNetworkOwner(player)
	end)
	updatePrompts(cart)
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
	pushPrompt.ActionText = "Push"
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
	if not cart or not model.Parent or #cart.contents >= GameConfig.CartCapacity then
		return false
	end
	table.insert(cart.contents, productId)
	model:SetAttribute("Items", #cart.contents)
	CartManager:UpdateWeight(cart)
	-- small visual stand-in welded into the basket
	local product = ProductConfig.get(productId)
	local contentsFolder = model:FindFirstChild("Contents")
	if product and contentsFolder then
		local n = #cart.contents
		local col = (n - 1) % 3
		local row = ((n - 1) // 3) % 5
		local layer = (n - 1) // 15
		local size = Vector3.new(math.min(product.size.X, 0.95), math.min(product.size.Y, 0.9), math.min(product.size.Z, 0.9))
		local cf = cart.base.CFrame * CFrame.new(-1 + col, 2.4 + layer * 0.9 + size.Y / 2, -2 + row * 1) * CFrame.Angles(0, rng:NextNumber(-0.4, 0.4), 0)
		local item = Builder.part({
			Name = productId,
			Size = size,
			CFrame = cf,
			Color = product.color,
			Anchored = false,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			Massless = true,
			CastShadow = false,
			Parent = contentsFolder,
		})
		item.CollisionGroup = "Cart"
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = cart.base
		weld.Part1 = item
		weld.Parent = item
	end
	updatePrompts(cart)
	return true
end

-- A loaded cart is heavier: slower to push, sluggish to steer, louder to roll.
function CartManager:LoadFactor(cart: CartState): number
	return math.clamp(#cart.contents / 12, 0, 1)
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
	return (cart.base.CFrame * CFrame.new(0, 3, 0)).Position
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
	self:Push(player, cart)
	return cart.model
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
			self:Push(player, cart)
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
		if base.CFrame.UpVector.Y < 0.5 then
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
			if not root or not S.GameManager:IsPlayerActive(pusher) or (root.Position - base.Position).Magnitude > 11 then
				CartManager:Release(cart)
				pusher = nil
			end
		end
		-- server-side movement validation (the pusher owns the cart's physics):
		-- positions are sampled every tick; impossible jumps, leaving the store or
		-- drifting away from the pusher reset the cart to its last valid position
		local position = base.Position
		local lastValid = cart.lastValid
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
		if speed > 34 then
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
		-- crash detection: a fast cart that suddenly stops hit something
		if cart.prevSpeed > 6 and decel > 5 and os.clock() - cart.lastBump > 0.6 then
			local pusherMoving = true
			if pusher then
				local root = S.CharacterService:GetRoot(pusher)
				local rv = if root then root.AssemblyLinearVelocity else Vector3.zero
				pusherMoving = Vector3.new(rv.X, 0, rv.Z).Magnitude > 6
			end
			if pusherMoving then
				cart.lastBump = os.clock()
				local t = math.clamp((decel - 5) / 18, 0, 1)
				local loudness = NoiseConfig.Impulses.CartBumpMin + (NoiseConfig.Impulses.CartBumpMax - NoiseConfig.Impulses.CartBumpMin) * t
				S.NoiseManager:Emit(base.Position, loudness, noiseOwner, "Cart")
				AudioPlayer.play("CartBump", base, 1 + t * 0.5)
				if noiseOwner then
					Net.fireClient("Notify", noiseOwner, "CRASH! That was loud - it heard you.", "danger", 2)
				end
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
		if speed > 3 and noiseOwner then
			S.NoiseManager:AddContinuous(noiseOwner, NoiseConfig.Impulses.CartRolling * (1 + load * 0.6) * math.clamp(speed / 18, 0, 1.4) * S.ClassService:Mod(noiseOwner, "cartNoise", 1) * S.UpgradeService:Mod("cartNoise", 1))
		elseif speed > 6 then
			-- an unattended rolling cart is noise without an owner
			if rng:NextNumber() < dt * 2 then
				S.NoiseManager:Emit(base.Position, NoiseConfig.Impulses.CartRolling * math.clamp(speed / 18, 0, 1.4), nil, "Event")
			end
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
		if action == "Release" then
			self:ReleaseByPlayer(player)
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
