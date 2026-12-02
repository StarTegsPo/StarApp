--!strict
-- ProductModels: builds small physical product models from ProductConfig
-- definitions. Each model has an anchored "Handle" (collision + prompt) and
-- welded massless detail parts.

local Builder = require(script.Parent.Builder)
local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
local ProductConfig = require(Shared.Config.ProductConfig)

local ProductModels = {}

local function detail(model: Model, handle: BasePart, props: Builder.PartProps): BasePart
	props.Anchored = false
	props.Massless = true
	props.CanCollide = false
	props.CanQuery = false
	props.CanTouch = false
	props.CastShadow = false
	props.Parent = model
	local p = Builder.part(props)
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = handle
	weld.Part1 = p
	weld.Parent = p
	return p
end

local variantRng = Random.new()

local function tint(c: Color3, amount: number): Color3
	return c:Lerp(if amount > 0 then Color3.new(1, 1, 1) else Color3.new(0, 0, 0), math.abs(amount))
end

local function cylinderCF(at: CFrame): CFrame
	return at * CFrame.Angles(0, 0, math.pi / 2) -- Roblox cylinders run along X
end

-- `cf` is where the bottom center of the product should rest; cf.LookVector
-- is the side shown to the customer (label side).
-- The Handle keeps the product's exact config size/shape (prompt, highlight,
-- reach checks, tween); the welded massless details only add the look.
-- Every copy gets a small packaging variant (label shade, cap colour) so a
-- shelf of one product doesn't look cloned; the main colour stays the one
-- the HUD list shows.
function ProductModels.build(product: ProductConfig.Product, cf: CFrame, parent: Instance?): Model
	local model = Builder.model(product.id, nil)
	local size = product.size
	local shape = product.shape
	local handleSize = size
	local handleShape: Enum.PartType? = nil
	local handleCF = cf * CFrame.new(0, size.Y / 2, 0)
	if shape == "sphere" then
		handleShape = Enum.PartType.Ball
	elseif shape == "baguette" then
		handleShape = Enum.PartType.Cylinder -- lies flat: cylinder axis = X
	elseif shape == "can" or shape == "bottle" or shape == "jar" or shape == "flatcan" then
		handleShape = Enum.PartType.Cylinder
		handleSize = Vector3.new(size.Y, size.X, size.Z)
		handleCF = handleCF * CFrame.Angles(0, 0, math.pi / 2)
	end
	local rng = variantRng
	local accent = tint(product.accent, rng:NextNumber(-0.12, 0.12))
	local handle = Builder.part({
		Name = "Handle",
		Shape = handleShape,
		Size = handleSize,
		CFrame = handleCF,
		Color = product.color,
		Material = if shape == "can" or shape == "flatcan" then Enum.Material.Foil elseif shape == "bottle" then Enum.Material.Glass elseif shape == "loaf" or shape == "baguette" then Enum.Material.Sand else Enum.Material.SmoothPlastic,
		Transparency = if shape == "bottle" then 0.25 else 0,
		CanCollide = false,
		CanQuery = true,
		CastShadow = false,
		Parent = model,
	})
	handle.CollisionGroup = "Product"
	local top = cf * CFrame.new(0, size.Y, 0)
	local function d(props: Builder.PartProps): BasePart
		return detail(model, handle, props)
	end
	if shape == "jug" then
		-- gallon jug: rounded shoulders, neck + ribbed cap, a hollow grip loop, wrap label
		d({ Name = "Shoulder", Size = Vector3.new(size.X * 0.96, size.Y * 0.16, size.Z * 0.96), CFrame = cf * CFrame.new(0, size.Y * 0.94, 0), Color = product.color, Transparency = 0.05 })
		d({ Name = "Neck", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.3, size.X * 0.36, size.X * 0.36), CFrame = cylinderCF(top * CFrame.new(size.X * 0.2, 0.15, size.Z * 0.15)), Color = product.color })
		d({ Name = "Cap", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.16, size.X * 0.42, size.X * 0.42), CFrame = cylinderCF(top * CFrame.new(size.X * 0.2, 0.36, size.Z * 0.15)), Color = accent })
		d({ Name = "Grip", Size = Vector3.new(0.12, size.Y * 0.5, 0.12), CFrame = cf * CFrame.new(-size.X * 0.52, size.Y * 0.68, 0), Color = product.color })
		for _, gy in { 0.45, 0.92 } do
			d({ Name = "GripBridge", Size = Vector3.new(0.18, 0.1, 0.12), CFrame = cf * CFrame.new(-size.X * 0.47, size.Y * gy, 0), Color = product.color })
		end
		d({ Name = "Label", Size = Vector3.new(size.X + 0.02, size.Y * 0.32, size.Z + 0.02), CFrame = cf * CFrame.new(0, size.Y * 0.42, 0), Color = accent })
		d({ Name = "LabelStripe", Size = Vector3.new(size.X + 0.03, size.Y * 0.06, size.Z + 0.03), CFrame = cf * CFrame.new(0, size.Y * 0.6, 0), Color = Color3.fromRGB(250, 250, 250) })
	elseif shape == "eggbox" then
		for row = 0, 1 do
			for col = 0, 5 do
				d({ Name = "EggCup", Shape = Enum.PartType.Ball, Size = Vector3.one * 0.3, CFrame = top * CFrame.new(-size.X / 2 + 0.15 + col * (size.X - 0.3) / 5, 0.02, (row - 0.5) * 0.38), Color = accent })
			end
		end
		d({ Name = "Lid", Size = Vector3.new(size.X * 0.98, 0.06, size.Z * 0.96), CFrame = top * CFrame.new(0, 0.16, 0), Color = product.color, Transparency = 0.5 })
		d({ Name = "LidHinge", Size = Vector3.new(size.X * 0.98, 0.12, 0.06), CFrame = top * CFrame.new(0, 0.08, size.Z * 0.49), Color = product.color })
		d({ Name = "Sticker", Size = Vector3.new(size.X * 0.4, 0.04, size.Z * 0.4), CFrame = top * CFrame.new(-size.X * 0.2, 0.2, 0), Color = Color3.fromRGB(60, 120, 60) })
	elseif shape == "flatcan" then
		d({ Name = "Ring", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.04, size.X * 0.6, size.X * 0.6), CFrame = cylinderCF(top * CFrame.new(0, 0.02, 0)), Color = Color3.fromRGB(200, 202, 206) })
		d({ Name = "PullTab", Size = Vector3.new(0.22, 0.03, 0.1), CFrame = top * CFrame.new(size.X * 0.15, 0.04, 0), Color = Color3.fromRGB(200, 202, 206) })
		d({ Name = "Label", Shape = Enum.PartType.Cylinder, Size = Vector3.new(size.Y * 0.55, size.X + 0.02, size.Z + 0.02), CFrame = cylinderCF(cf * CFrame.new(0, size.Y * 0.5, 0)), Color = accent })
	elseif shape == "baguette" then
		d({ Name = "Bag", Size = Vector3.new(size.X * 0.6, size.Y + 0.05, size.Z + 0.05), CFrame = cf * CFrame.new(size.X * 0.15, size.Y / 2, 0), Color = Color3.fromRGB(235, 225, 205), Transparency = 0.25 })
		for i = -1, 1 do
			d({ Name = "Score", Size = Vector3.new(0.35, 0.04, 0.1), CFrame = top * CFrame.new(i * 0.6 - 0.3, -0.01, 0) * CFrame.Angles(0, 0.6, 0), Color = Color3.fromRGB(240, 210, 150) })
		end
	elseif shape == "carton" then
		-- gable-top carton: two roof slopes, a fin and a screw spout
		for _, side in { -1, 1 } do
			local w = Builder.wedge({ Name = "Roof", Size = Vector3.new(size.X, size.X * 0.4, size.Z * 0.5), CFrame = top * CFrame.new(0, size.X * 0.2, side * size.Z * 0.25) * CFrame.Angles(0, if side > 0 then 0 else math.pi, 0), Color = product.color, Anchored = false, Massless = true, Parent = model })
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = handle
			weld.Part1 = w
			weld.Parent = w
		end
		d({ Name = "Fin", Size = Vector3.new(size.X, 0.16, 0.05), CFrame = top * CFrame.new(0, size.X * 0.44, 0), Color = product.color })
		d({ Name = "Spout", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.12, 0.3, 0.3), CFrame = cylinderCF(top * CFrame.new(0, size.X * 0.25, -size.Z * 0.22)) * CFrame.Angles(0, 0, math.rad(-30)), Color = accent })
		d({ Name = "Label", Size = Vector3.new(size.X + 0.02, size.Y * 0.4, size.Z + 0.02), CFrame = cf * CFrame.new(0, size.Y * 0.45, 0), Color = accent })
		d({ Name = "Fruit", Shape = Enum.PartType.Ball, Size = Vector3.one * size.X * 0.32, CFrame = cf * CFrame.new(0, size.Y * 0.45, -size.Z * 0.5), Color = product.color })
	elseif shape == "bottle" then
		-- body, shoulder taper (ball), neck, cap and a wrap label
		d({ Name = "Shoulder", Shape = Enum.PartType.Ball, Size = Vector3.new(size.X, size.X * 0.9, size.Z), CFrame = cf * CFrame.new(0, size.Y * 0.8, 0), Color = product.color, Material = Enum.Material.Glass, Transparency = 0.25 })
		d({ Name = "Neck", Shape = Enum.PartType.Cylinder, Size = Vector3.new(size.Y * 0.16, size.X * 0.42, size.X * 0.42), CFrame = cylinderCF(top * CFrame.new(0, -size.Y * 0.06, 0)), Color = product.color, Material = Enum.Material.Glass, Transparency = 0.2 })
		d({ Name = "Cap", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.2, size.X * 0.48, size.X * 0.48), CFrame = cylinderCF(top * CFrame.new(0, 0.06, 0)), Color = accent })
		d({ Name = "Label", Shape = Enum.PartType.Cylinder, Size = Vector3.new(size.Y * 0.3, size.X + 0.04, size.Z + 0.04), CFrame = cylinderCF(cf * CFrame.new(0, size.Y * 0.42, 0)), Color = accent })
		d({ Name = "Base", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.08, size.X + 0.01, size.Z + 0.01), CFrame = cylinderCF(cf * CFrame.new(0, 0.04, 0)), Color = tint(product.color, -0.2), Transparency = 0.2 })
	elseif shape == "can" then
		d({ Name = "Label", Shape = Enum.PartType.Cylinder, Size = Vector3.new(size.Y * 0.72, size.X + 0.03, size.Z + 0.03), CFrame = cylinderCF(cf * CFrame.new(0, size.Y * 0.5, 0)), Color = product.color, Material = Enum.Material.SmoothPlastic })
		d({ Name = "LabelBand", Shape = Enum.PartType.Cylinder, Size = Vector3.new(size.Y * 0.2, size.X + 0.04, size.Z + 0.04), CFrame = cylinderCF(cf * CFrame.new(0, size.Y * 0.5, 0)), Color = accent })
		for _, y in { 0.03, size.Y - 0.03 } do
			d({ Name = "Rim", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.06, size.X + 0.04, size.Z + 0.04), CFrame = cylinderCF(cf * CFrame.new(0, y, 0)), Color = Color3.fromRGB(200, 202, 206), Material = Enum.Material.Metal })
		end
	elseif shape == "jar" then
		d({ Name = "Lid", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.18, size.X + 0.06, size.Z + 0.06), CFrame = cylinderCF(top * CFrame.new(0, 0.05, 0)), Color = accent, Material = Enum.Material.Metal })
		d({ Name = "Label", Shape = Enum.PartType.Cylinder, Size = Vector3.new(size.Y * 0.45, size.X + 0.03, size.Z + 0.03), CFrame = cylinderCF(cf * CFrame.new(0, size.Y * 0.45, 0)), Color = tint(accent, 0.55) })
		d({ Name = "LabelMark", Size = Vector3.new(size.X * 0.4, size.Y * 0.2, 0.03), CFrame = cf * CFrame.new(0, size.Y * 0.45, -size.Z * 0.51), Color = accent })
	elseif shape == "box" or shape == "bag" then
		local front = -size.Z / 2 - 0.016
		d({ Name = "Label", Size = Vector3.new(size.X * 0.74, size.Y * 0.42, 0.03), CFrame = cf * CFrame.new(0, size.Y * 0.56, front), Color = accent })
		d({ Name = "Logo", Size = Vector3.new(size.X * 0.4, size.Y * 0.12, 0.03), CFrame = cf * CFrame.new(-size.X * 0.12, size.Y * 0.84, front), Color = Color3.fromRGB(250, 250, 248) })
		d({ Name = "BackLabel", Size = Vector3.new(size.X * 0.74, size.Y * 0.42, 0.03), CFrame = cf * CFrame.new(0, size.Y * 0.56, -front), Color = tint(accent, 0.3) })
		if shape == "bag" then
			for _, y in { size.Y - 0.06, 0.06 } do
				d({ Name = "Seal", Size = Vector3.new(size.X + 0.02, 0.12, size.Z * 0.55), CFrame = cf * CFrame.new(0, y, 0), Color = tint(product.color, -0.25) })
			end
		else
			d({ Name = "Window", Size = Vector3.new(size.X * 0.3, size.Y * 0.18, 0.03), CFrame = cf * CFrame.new(size.X * 0.2, size.Y * 0.22, front), Color = tint(product.color, 0.4) })
		end
	elseif shape == "tray" then
		d({ Name = "Rim", Size = Vector3.new(size.X, 0.06, size.Z), CFrame = cf * CFrame.new(0, size.Y * 0.55, 0), Color = Color3.fromRGB(240, 240, 238) })
		d({ Name = "Meat", Size = Vector3.new(size.X * 0.8, size.Y * 0.45, size.Z * 0.72), CFrame = cf * CFrame.new(0, size.Y * 0.7, 0), Color = product.color, Material = Enum.Material.Sand })
		d({ Name = "Marbling", Size = Vector3.new(size.X * 0.5, 0.03, 0.08), CFrame = cf * CFrame.new(0.1, size.Y * 0.94, 0.1) * CFrame.Angles(0, 0.5, 0), Color = Color3.fromRGB(240, 220, 210) })
		d({ Name = "Film", Size = Vector3.new(size.X * 0.92, 0.04, size.Z * 0.92), CFrame = top, Color = Color3.fromRGB(230, 235, 240), Transparency = 0.6 })
		d({ Name = "Sticker", Size = Vector3.new(0.45, 0.05, 0.32), CFrame = top * CFrame.new(size.X * 0.25, 0.02, 0), Color = Color3.fromRGB(240, 200, 60) })
		handle.Color = Color3.fromRGB(236, 236, 232) -- the tray itself is white foam
	elseif shape == "loaf" then
		handle.Transparency = 1 -- the rounded loaf below is the visible bread
		local loaf = d({ Name = "Loaf", Size = Vector3.new(size.X, size.Y, size.Z), CFrame = cf * CFrame.new(0, size.Y / 2, 0), Color = product.color, Material = Enum.Material.Sand })
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Scale = Vector3.new(1, 1.25, 1)
		mesh.Parent = loaf
		d({ Name = "Crust", Size = Vector3.new(size.X * 0.85, size.Y * 0.3, size.Z * 0.85), CFrame = top * CFrame.new(0, -size.Y * 0.12, 0), Color = accent, Material = Enum.Material.Sand })
		d({ Name = "Bag", Size = Vector3.new(size.X * 0.25, size.Y + 0.06, size.Z + 0.06), CFrame = cf * CFrame.new(size.X * 0.42, size.Y / 2, 0), Color = Color3.fromRGB(240, 236, 225), Transparency = 0.3 })
		d({ Name = "Tie", Size = Vector3.new(0.06, size.Y * 0.5, size.Z * 0.5), CFrame = cf * CFrame.new(size.X * 0.55, size.Y / 2, 0), Color = Color3.fromRGB(200, 60, 50) })
	elseif shape == "bunch" then
		for i = -1, 1 do
			local banana = d({ Name = "Banana", Size = Vector3.new(size.X * 0.95, 0.28, 0.28), CFrame = cf * CFrame.new(0, size.Y * 0.5, i * 0.22) * CFrame.Angles(0, i * 0.08, math.rad(i * 8)), Color = product.color })
			local mesh = Instance.new("SpecialMesh")
			mesh.MeshType = Enum.MeshType.Sphere
			mesh.Parent = banana
		end
		d({ Name = "Stem", Size = Vector3.new(0.2, 0.3, 0.3), CFrame = cf * CFrame.new(-size.X / 2, size.Y * 0.6, 0), Color = product.accent })
		handle.Transparency = 1
	elseif shape == "sphere" then
		d({ Name = "Leaf", Size = Vector3.new(0.25, 0.06, 0.15), CFrame = top * CFrame.new(0.05, 0.02, 0) * CFrame.Angles(0, 0, 0.4), Color = product.accent })
		d({ Name = "Stem", Size = Vector3.new(0.05, 0.14, 0.05), CFrame = top * CFrame.new(0, 0.02, 0), Color = Color3.fromRGB(90, 60, 30) })
		if size.X > 1.2 then
			-- watermelon stripes
			for i = 0, 3 do
				d({ Name = "Stripe", Size = Vector3.new(0.12, size.Y * 0.96, size.Z * 1.005), CFrame = cf * CFrame.new(0, size.Y / 2, 0) * CFrame.Angles(0, i * math.pi / 4, 0) * CFrame.new(size.X * 0.45, 0, 0), Color = tint(product.color, -0.3) })
			end
		end
	elseif shape == "block" then
		d({ Name = "Wrap", Size = Vector3.new(size.X * 0.5, size.Y + 0.02, size.Z + 0.02), CFrame = cf * CFrame.new(0, size.Y / 2, 0), Color = accent })
		d({ Name = "WrapEdge", Size = Vector3.new(size.X * 0.04, size.Y + 0.03, size.Z + 0.03), CFrame = cf * CFrame.new(size.X * 0.25, size.Y / 2, 0), Color = Color3.fromRGB(240, 230, 200) })
	end
	model.PrimaryPart = handle
	model:SetAttribute("ProductId", product.id)
	model.Parent = parent
	return model
end

function ProductModels.buildById(id: string, cf: CFrame, parent: Instance?): Model?
	local product = ProductConfig.get(id)
	if not product then
		return nil
	end
	return ProductModels.build(product, cf, parent)
end

function ProductModels.battery(cf: CFrame, parent: Instance?): Model
	local model = Builder.model("Battery", nil)
	local handle = Builder.part({ Name = "Handle", Shape = Enum.PartType.Cylinder, Size = Vector3.new(1.1, 0.55, 0.55), CFrame = cf * CFrame.new(0, 0.3, 0), Color = Color3.fromRGB(30, 30, 30), CanCollide = false, CastShadow = false, Parent = model })
	detail(model, handle, { Name = "Band", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.4, 0.58, 0.58), CFrame = handle.CFrame * CFrame.new(0.25, 0, 0), Color = Color3.fromRGB(230, 170, 30) })
	detail(model, handle, { Name = "Tip", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.1, 0.2, 0.2), CFrame = handle.CFrame * CFrame.new(0.6, 0, 0), Color = Color3.fromRGB(200, 200, 200) })
	local light = Instance.new("PointLight")
	light.Range = 6
	light.Brightness = 0.6
	light.Color = Color3.fromRGB(255, 200, 80)
	light.Parent = handle
	model.PrimaryPart = handle
	model.Parent = parent
	return model
end

return ProductModels
