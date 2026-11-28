--!strict
-- ProductMarkers: visual markers above products that are still needed.
--   * BillboardGui with a red diamond, the product name and distance
--   * Highlight (outline glow) on the closest needed products
--     (Roblox renders a limited number of Highlights, so only HIGHLIGHT_BUDGET)
-- Products that are not on the list (decoys) get no marker.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local UIConfig = require(Shared.Config.UIConfig)
local ProductConfig = require(Shared.Config.ProductConfig)
local Net = require(Shared.Util.Net)
local ClientState = require(script.Parent.Parent.ClientState)
local Components = require(script.Parent.Parent.UI.Components)

local C = UIConfig.Colors
local F = UIConfig.Fonts
local create = Components.create

local ProductMarkers = {}
local S: any

local HIGHLIGHT_BUDGET = 6
local HIGHLIGHT_RANGE = 45
local MARKER_RANGE = 75

type Marker = { model: Model, gui: BillboardGui, distance: TextLabel, diamond: Frame, phase: number }
local markers: { [Model]: Marker } = {}
local highlights: { Highlight } = {}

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
	local candidates = {}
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
		marker.gui.Enabled = inGame and needed and d <= MARKER_RANGE
		if marker.gui.Enabled then
			marker.distance.Text = string.format("%dm", math.floor(d / 3.57)) -- 1 m ~ 3.57 studs
			if d <= HIGHLIGHT_RANGE then
				table.insert(candidates, { model = model, d = d })
			end
		end
	end
	table.sort(candidates, function(a, b)
		return a.d < b.d
	end)
	for i, highlight in highlights do
		local entry = candidates[i]
		highlight.Adornee = if entry then entry.model else nil
		highlight.Enabled = entry ~= nil
	end
end

function ProductMarkers:Init(services)
	S = services
end

function ProductMarkers:Start()
	for i = 1, HIGHLIGHT_BUDGET do
		local highlight = Instance.new("Highlight")
		highlight.Name = "ProductHighlight" .. i
		highlight.FillColor = C.RedBright
		highlight.FillTransparency = 0.75
		highlight.OutlineColor = Color3.fromRGB(255, 220, 210)
		highlight.OutlineTransparency = 0.1
		highlight.DepthMode = Enum.HighlightDepthMode.Occluded
		highlight.Enabled = false
		highlight.Parent = workspace.CurrentCamera
		highlights[i] = highlight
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
