--!strict
-- ProductMarkers: visual markers above products that are still needed.
--   * BillboardGui with a red diamond, the product name and distance
--   * ONE Highlight outlines ALL needed products at once (server keeps them in
--     ActiveProducts.Needed); carts get a blue outline for loaded, unscanned goods
-- Products that are not on the list (decoys) get no marker.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local UIConfig = require(Shared.Config.UIConfig)
local ProductConfig = require(Shared.Config.ProductConfig)
local ClassConfig = require(Shared.Config.ClassConfig)
local Net = require(Shared.Util.Net)
local ClientState = require(script.Parent.Parent.ClientState)
local Components = require(script.Parent.Parent.UI.Components)

local C = UIConfig.Colors
local F = UIConfig.Fonts
local create = Components.create

local ProductMarkers = {}
local S: any

local MARKER_RANGE = 75 -- Nightmare only: everywhere else markers have no distance limit

-- Below Nightmare the crew sees every needed product from the spawn: the
-- outline shows through shelves and markers are visible at any distance.
local function fullIntel(): boolean
	return ClientState.match("Difficulty") ~= "Nightmare"
end

type Marker = { model: Model, gui: BillboardGui, distance: TextLabel, diamond: Frame, phase: number }
local markers: { [Model]: Marker } = {}
local neededHighlight: Highlight? = nil
local cartHighlights: { [Model]: Highlight } = {}
local pulseUntil = 0
local fade = 0 -- 0..1 animated visibility of the outlines

local function addCartHighlight(cart: Instance)
	if not cart:IsA("Model") or cartHighlights[cart] then
		return
	end
	task.spawn(function()
		local contents = cart:WaitForChild("Contents", 10)
		if not contents or not cart.Parent then
			return
		end
		local h = Instance.new("Highlight")
		h.Name = "CartContents"
		h.Adornee = contents
		h.FillTransparency = 1
		h.OutlineColor = Color3.fromRGB(140, 190, 255) -- "in a cart - scan it at a checkout"
		h.OutlineTransparency = 1
		h.DepthMode = Enum.HighlightDepthMode.Occluded
		h.Parent = workspace.CurrentCamera
		cartHighlights[cart :: Model] = h
		cart.Destroying:Connect(function()
			h:Destroy()
			cartHighlights[cart :: Model] = nil
		end)
	end)
end

-- called every frame: smooth fade in/out, pulse on task changes
local function animateHighlights(dt: number)
	local settings = ClientState.get("settings")
	local wanted = ClientState.inMatch() and ClientState.isAlive() and ClientState.match("Phase") == "Day" and (settings == nil or settings.productHighlights ~= false)
	fade += ((if wanted then 1 else 0) - fade) * math.clamp(dt * 4, 0, 1)
	local pulse = if os.clock() < pulseUntil then 0.5 else 0
	if neededHighlight then
		neededHighlight.Enabled = fade > 0.02
		neededHighlight.OutlineTransparency = 1 - fade * (0.85 + pulse * 0.15)
		neededHighlight.FillTransparency = 1 - fade * (0.12 + pulse * 0.3)
		-- the Scout class sees the outlines through shelves
		neededHighlight.DepthMode = if fullIntel() or ClassConfig.mod(Players.LocalPlayer:GetAttribute("Class"), "xray", false) then Enum.HighlightDepthMode.AlwaysOnTop else Enum.HighlightDepthMode.Occluded
	end
	for _, h in cartHighlights do
		h.Enabled = fade > 0.02
		h.OutlineTransparency = 1 - fade * 0.7
	end
end

local function makeMarker(model: Model)
	if markers[model] then
		return
	end
	local handle = model.PrimaryPart or model:FindFirstChild("Handle")
	if not handle or not handle:IsA("BasePart") then
		return
	end
	local playerGui = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	if not playerGui then
		return
	end
	local product = ProductConfig.get(model:GetAttribute("ProductId") or "")
	local gui = create("BillboardGui", {
		Name = "ProductMarker",
		Adornee = handle,
		Size = UDim2.fromOffset(120, 54),
		StudsOffsetWorldSpace = Vector3.new(0, 2.2, 0),
		AlwaysOnTop = true,
		MaxDistance = MARKER_RANGE,
		LightInfluence = 0,
		ResetOnSpawn = false,
		Enabled = false,
		Parent = playerGui,
	})
	local diamond = create("Frame", { Size = UDim2.fromOffset(12, 12), Position = UDim2.new(0.5, 0, 0, 8), AnchorPoint = Vector2.new(0.5, 0.5), Rotation = 45, BackgroundColor3 = C.RedBright, BorderSizePixel = 0, Parent = gui })
	Components.stroke(C.White, 1, 0.3).Parent = diamond
	Components.label({ Text = string.upper(if product then product.displayName else "PRODUCT"), Font = F.Bold, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Center, TextStrokeTransparency = 0.4, Size = UDim2.new(1, 0, 0, 16), Position = UDim2.fromOffset(0, 18), Parent = gui })
	local distance = Components.label({ Text = "", Font = F.Mono, TextSize = 11, TextColor3 = C.TextDim, TextXAlignment = Enum.TextXAlignment.Center, TextStrokeTransparency = 0.5, Size = UDim2.new(1, 0, 0, 14), Position = UDim2.fromOffset(0, 34), Parent = gui })
	markers[model] = { model = model, gui = gui, distance = distance, diamond = diamond, phase = handle.Position.X }
end

local function removeMarker(model: Instance)
	local marker = markers[model :: Model]
	if marker then
		marker.gui:Destroy()
		markers[model :: Model] = nil
	end
end

local function update()
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local inGame = ClientState.inMatch() and ClientState.isAlive() and ClientState.match("Phase") == "Day"
	local origin = camera.CFrame.Position
	for model, marker in markers do
		if not model.Parent then
			removeMarker(model)
			continue
		end
		local needed = model:GetAttribute("Needed") == true
		local handle = marker.gui.Adornee :: BasePart?
		if not handle then
			continue
		end
		local d = (handle.Position - origin).Magnitude
		local range = if fullIntel() then math.huge else MARKER_RANGE * ClassConfig.mod(Players.LocalPlayer:GetAttribute("Class"), "markerRange", 1) * (ClientState.match("UpgradeMarkerRange") or 1)
		marker.gui.MaxDistance = range
		marker.gui.Enabled = inGame and needed and d <= range
		if marker.gui.Enabled then
			marker.distance.Text = string.format("%dm", math.floor(d / 3.57)) -- 1 m ~ 3.57 studs
			-- far markers shrink a little so a full list never covers the screen
			local scale = math.clamp(1.15 - d / 900, 0.6, 1)
			marker.gui.Size = UDim2.fromOffset(120 * scale, 54 * scale)
		end
	end
end

function ProductMarkers:Init(services)
	S = services
end

function ProductMarkers:Start()
	-- ONE highlight outlines every needed product at once (they all live in
	-- ActiveProducts.Needed on the server); a second colour per cart shows
	-- products already loaded but not scanned yet.
	neededHighlight = Instance.new("Highlight")
	neededHighlight.Name = "NeededProducts"
	neededHighlight.FillColor = C.RedBright
	neededHighlight.FillTransparency = 1
	neededHighlight.OutlineColor = Color3.fromRGB(255, 225, 215)
	neededHighlight.OutlineTransparency = 1
	neededHighlight.DepthMode = Enum.HighlightDepthMode.Occluded
	neededHighlight.Parent = workspace.CurrentCamera
	task.spawn(function()
		local folder = workspace:WaitForChild("ActiveProducts", 60)
		local needed = folder and folder:WaitForChild("Needed", 30)
		if needed and neededHighlight then
			neededHighlight.Adornee = needed
			-- pulse when the set of needed products changes (task updated)
			needed.ChildRemoved:Connect(function()
				pulseUntil = os.clock() + 0.6
			end)
		end
	end)
	CollectionService:GetInstanceAddedSignal("Cart"):Connect(addCartHighlight)
	for _, cart in CollectionService:GetTagged("Cart") do
		addCartHighlight(cart)
	end
	CollectionService:GetInstanceAddedSignal("Product"):Connect(function(model)
		if model:IsA("Model") then
			task.defer(makeMarker, model)
		end
	end)
	CollectionService:GetInstanceRemovedSignal("Product"):Connect(removeMarker)
	for _, model in CollectionService:GetTagged("Product") do
		if model:IsA("Model") then
			makeMarker(model)
		end
	end
	local accumulator = 0
	RunService.Heartbeat:Connect(function(dt)
		accumulator += dt
		if accumulator >= 0.2 then
			accumulator = 0
			update()
		end
		animateHighlights(dt)
		-- one loop animates every visible marker (no per-marker threads)
		local t = os.clock()
		for _, marker in markers do
			if marker.gui.Enabled then
				marker.diamond.Position = UDim2.new(0.5, 0, 0, 8 + math.sin(t * 3 + marker.phase) * 3)
			end
		end
	end)
	Net.listen("PickupFx", function(productId)
		local product = ProductConfig.get(productId)
		if product then
			S.UIController.HUD.toast("+ " .. product.displayName, "success", 1.6)
		end
	end)
end

return ProductMarkers
