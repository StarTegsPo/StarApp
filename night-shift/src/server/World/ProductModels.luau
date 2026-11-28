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

-- `cf` is where the bottom center of the product should rest.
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
	local handle = Builder.part({
		Name = "Handle",
		Shape = handleShape,
		Size = handleSize,
		CFrame = handleCF,
		Color = product.color,
		Material = if shape == "can" then Enum.Material.Foil elseif shape == "bottle" then Enum.Material.Glass else Enum.Material.SmoothPlastic,
		Transparency = if shape == "bottle" then 0.25 else 0,
		CanCollide = false,
		CanQuery = true,
		CastShadow = false,
		Parent = model,
	})
	handle.CollisionGroup = "Product"
	local top = cf * CFrame.new(0, size.Y, 0)
	if shape == "jug" then
		-- gallon jug: body + neck + cap + handle loop
		detail(model, handle, { Name = "Neck", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.35, size.X * 0.4, size.X * 0.4), CFrame = top * CFrame.new(size.X * 0.2, 0.12, 0) * CFrame.Angles(0, 0, math.pi / 2), Color = product.color })
		detail(model, handle, { Name = "Cap", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.15, size.X * 0.45, size.X * 0.45), CFrame = top * CFrame.new(size.X * 0.2, 0.33, 0) * CFrame.Angles(0, 0, math.pi / 2), Color = product.accent })
		detail(model, handle, { Name = "Handle", Size = Vector3.new(0.12, size.Y * 0.45, 0.35), CFrame = cf * CFrame.new(-size.X * 0.48, size.Y * 0.7, 0), Color = product.color })
		detail(model, handle, { Name = "Label", Size = Vector3.new(size.X + 0.02, size.Y * 0.3, size.Z * 0.7), CFrame = cf * CFrame.new(0, size.Y * 0.4, 0), Color = product.accent })
	elseif shape == "eggbox" then
		for row = 0, 1 do
			for col = 0, 5 do
				detail(model, handle, { Name = "EggCup", Shape = Enum.PartType.Ball, Size = Vector3.one * 0.3, CFrame = top * CFrame.new(-size.X / 2 + 0.15 + col * (size.X - 0.3) / 5, 0.02, (row - 0.5) * 0.38), Color = product.accent })
			end
		end
		detail(model, handle, { Name = "Lid", Size = Vector3.new(size.X * 0.98, 0.06, size.Z * 0.96), CFrame = top * CFrame.new(0, 0.16, 0), Color = product.color, Transparency = 0.5 })
	elseif shape == "flatcan" then
		detail(model, handle, { Name = "Ring", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.04, size.X * 0.6, size.X * 0.6), CFrame = top * CFrame.new(0, 0.02, 0) * CFrame.Angles(0, 0, math.pi / 2), Color = product.accent })
	elseif shape == "baguette" then
		detail(model, handle, { Name = "Bag", Size = Vector3.new(size.X * 0.6, size.Y + 0.05, size.Z + 0.05), CFrame = cf * CFrame.new(size.X * 0.15, size.Y / 2, 0), Color = product.accent, Transparency = 0.2 })
		for i = -1, 1 do
			detail(model, handle, { Name = "Score", Size = Vector3.new(0.35, 0.04, 0.1), CFrame = top * CFrame.new(i * 0.6 - 0.3, -0.01, 0) * CFrame.Angles(0, 0.6, 0), Color = Color3.fromRGB(240, 210, 150) })
		end
	elseif shape == "carton" then
		detail(model, handle, { Name = "Roof", Size = Vector3.new(size.X, size.X * 0.45, size.Z * 0.98), CFrame = top * CFrame.new(0, size.X * 0.22, 0), Color = product.color })
		detail(model, handle, { Name = "Label", Size = Vector3.new(size.X + 0.02, size.Y * 0.4, size.Z + 0.02), CFrame = cf * CFrame.new(0, size.Y * 0.45, 0), Color = product.accent })
	elseif shape == "bottle" then
		detail(model, handle, { Name = "Cap", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.25, size.X * 0.5, size.X * 0.5), CFrame = top * CFrame.new(0, 0.12, 0) * CFrame.Angles(0, 0, math.pi / 2), Color = product.accent })
		detail(model, handle, { Name = "Label", Shape = Enum.PartType.Cylinder, Size = Vector3.new(size.Y * 0.35, size.X + 0.04, size.Z + 0.04), CFrame = cf * CFrame.new(0, size.Y * 0.45, 0) * CFrame.Angles(0, 0, math.pi / 2), Color = product.accent })
	elseif shape == "can" then
		detail(model, handle, { Name = "Label", Shape = Enum.PartType.Cylinder, Size = Vector3.new(size.Y * 0.6, size.X + 0.03, size.Z + 0.03), CFrame = cf * CFrame.new(0, size.Y * 0.5, 0) * CFrame.Angles(0, 0, math.pi / 2), Color = product.accent })
	elseif shape == "jar" then
		detail(model, handle, { Name = "Lid", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.18, size.X + 0.06, size.Z + 0.06), CFrame = top * CFrame.new(0, 0.05, 0) * CFrame.Angles(0, 0, math.pi / 2), Color = product.accent })
	elseif shape == "box" or shape == "bag" then
		detail(model, handle, { Name = "Label", Size = Vector3.new(size.X * 0.7, size.Y * 0.45, size.Z + 0.03), CFrame = cf * CFrame.new(0, size.Y * 0.55, 0), Color = product.accent })
		if shape == "bag" then
			detail(model, handle, { Name = "Seal", Size = Vector3.new(size.X + 0.02, 0.12, size.Z * 0.6), CFrame = top * CFrame.new(0, -0.06, 0), Color = product.accent })
		end
	elseif shape == "tray" then
		detail(model, handle, { Name = "Film", Size = Vector3.new(size.X * 0.92, 0.06, size.Z * 0.92), CFrame = top, Color = Color3.fromRGB(230, 235, 240), Transparency = 0.5 })
		detail(model, handle, { Name = "Sticker", Size = Vector3.new(0.4, 0.07, 0.3), CFrame = top * CFrame.new(size.X * 0.25, 0.01, 0), Color = Color3.fromRGB(240, 200, 60) })
	elseif shape == "loaf" then
		detail(model, handle, { Name = "Crust", Size = Vector3.new(size.X * 0.95, size.Y * 0.35, size.Z * 0.9), CFrame = top * CFrame.new(0, size.Y * 0.1, 0), Color = product.accent })
	elseif shape == "bunch" then
		for i = -1, 1 do
			detail(model, handle, { Name = "Banana", Size = Vector3.new(size.X * 0.95, 0.25, 0.25), CFrame = cf * CFrame.new(0, size.Y * 0.5, i * 0.22) * CFrame.Angles(0, 0, math.rad(i * 8)), Color = product.color })
		end
		detail(model, handle, { Name = "Stem", Size = Vector3.new(0.2, 0.3, 0.3), CFrame = cf * CFrame.new(-size.X / 2, size.Y * 0.6, 0), Color = product.accent })
		handle.Transparency = 1
	elseif shape == "sphere" then
		detail(model, handle, { Name = "Leaf", Size = Vector3.new(0.25, 0.06, 0.15), CFrame = top * CFrame.new(0.05, 0.02, 0), Color = product.accent })
	elseif shape == "block" then
		detail(model, handle, { Name = "Wrap", Size = Vector3.new(size.X * 0.5, size.Y + 0.02, size.Z + 0.02), CFrame = cf * CFrame.new(0, size.Y / 2, 0), Color = product.accent })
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
