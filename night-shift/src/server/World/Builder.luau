--!strict
-- Builder: small helpers to construct anchored geometry from code.
-- The whole world (lobby + supermarket) is generated at server start so the
-- project stays 100% text (Rojo friendly) and every layout value is visible.

local CollectionService = game:GetService("CollectionService")

local Builder = {}

export type PartProps = {
	Name: string?,
	Size: Vector3,
	CFrame: CFrame?,
	Position: Vector3?,
	Color: Color3?,
	Material: Enum.Material?,
	Transparency: number?,
	Reflectance: number?,
	Anchored: boolean?,
	CanCollide: boolean?,
	CanQuery: boolean?,
	CanTouch: boolean?,
	CastShadow: boolean?,
	Shape: Enum.PartType?,
	Parent: Instance?,
	Tags: { string }?,
	Attributes: { [string]: any }?,
	Massless: boolean?,
}

local partCount = 0

function Builder.part(props: PartProps): Part
	local p = Instance.new("Part")
	p.Name = props.Name or "Part"
	if props.Shape then
		p.Shape = props.Shape
	end
	p.Size = props.Size
	if props.CFrame then
		p.CFrame = props.CFrame
	elseif props.Position then
		p.Position = props.Position
	end
	p.Color = props.Color or Color3.fromRGB(120, 120, 120)
	p.Material = props.Material or Enum.Material.SmoothPlastic
	p.Transparency = props.Transparency or 0
	p.Reflectance = props.Reflectance or 0
	p.Anchored = if props.Anchored == nil then true else props.Anchored
	p.CanCollide = if props.CanCollide == nil then true else props.CanCollide
	p.CanQuery = if props.CanQuery == nil then true else props.CanQuery
	p.CanTouch = if props.CanTouch == nil then false else props.CanTouch
	p.CastShadow = if props.CastShadow == nil then true else props.CastShadow
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if props.Massless then
		p.Massless = true
	end
	if props.Attributes then
		for k, v in props.Attributes do
			p:SetAttribute(k, v)
		end
	end
	if props.Tags then
		for _, tag in props.Tags do
			CollectionService:AddTag(p, tag)
		end
	end
	p.Parent = props.Parent
	partCount += 1
	return p
end

-- Decorative part: no collision, no queries, no shadow. Cheapest possible.
function Builder.decor(props: PartProps): Part
	props.CanCollide = false
	props.CanQuery = false
	props.CanTouch = false
	if props.CastShadow == nil then
		props.CastShadow = false
	end
	return Builder.part(props)
end

function Builder.wedge(props: PartProps): WedgePart
	local p = Instance.new("WedgePart")
	p.Name = props.Name or "Wedge"
	p.Size = props.Size
	p.CFrame = props.CFrame or CFrame.new(props.Position or Vector3.zero)
	p.Color = props.Color or Color3.fromRGB(120, 120, 120)
	p.Material = props.Material or Enum.Material.SmoothPlastic
	p.Transparency = props.Transparency or 0
	p.Anchored = if props.Anchored == nil then true else props.Anchored
	p.CanCollide = if props.CanCollide == nil then false else props.CanCollide
	p.CanQuery = if props.CanQuery == nil then false else props.CanQuery
	p.CanTouch = false
	p.CastShadow = false
	if props.Massless then
		p.Massless = true
	end
	p.Parent = props.Parent
	partCount += 1
	return p
end

function Builder.model(name: string, parent: Instance?): Model
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = parent
	return m
end

function Builder.folder(name: string, parent: Instance?): Folder
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

function Builder.tag(instance: Instance, ...: string)
	for _, tag in { ... } do
		CollectionService:AddTag(instance, tag)
	end
end

function Builder.count(): number
	return partCount
end

-- SurfaceGui text on one face of a part.
export type TextOptions = {
	color: Color3?,
	background: Color3?,
	backgroundTransparency: number?,
	font: Enum.Font?,
	pixelsPerStud: number?,
	light: number?,
	strokeTransparency: number?,
	strokeColor: Color3?,
}

function Builder.surfaceText(part: BasePart, face: Enum.NormalId, text: string, opts: TextOptions?): SurfaceGui
	local o = opts or {}
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Text_" .. face.Name
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = o.pixelsPerStud or 24
	gui.LightInfluence = if o.light ~= nil then o.light else 0
	gui.MaxDistance = 220
	gui.Brightness = 1.4
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundColor3 = o.background or Color3.new(0, 0, 0)
	label.BackgroundTransparency = if o.backgroundTransparency ~= nil then o.backgroundTransparency else 1
	label.TextColor3 = o.color or Color3.new(1, 1, 1)
	label.Font = o.font or Enum.Font.GothamBlack
	label.TextScaled = true
	label.Text = text
	label.TextStrokeTransparency = if o.strokeTransparency ~= nil then o.strokeTransparency else 1
	label.TextStrokeColor3 = o.strokeColor or Color3.new(0, 0, 0)
	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0.04, 0)
	padding.PaddingRight = UDim.new(0.04, 0)
	padding.PaddingTop = UDim.new(0.08, 0)
	padding.PaddingBottom = UDim.new(0.08, 0)
	padding.Parent = label
	label.Parent = gui
	gui.Parent = part
	return gui
end

function Builder.pointLight(parent: Instance, range: number, brightness: number, color: Color3, shadows: boolean?): PointLight
	local light = Instance.new("PointLight")
	light.Range = range
	light.Brightness = brightness
	light.Color = color
	light.Shadows = shadows == true
	light.Parent = parent
	return light
end

function Builder.spotLight(parent: Instance, face: Enum.NormalId, range: number, angle: number, brightness: number, color: Color3, shadows: boolean?): SpotLight
	local light = Instance.new("SpotLight")
	light.Face = face
	light.Range = range
	light.Angle = angle
	light.Brightness = brightness
	light.Color = color
	light.Shadows = shadows == true
	light.Parent = parent
	return light
end

----------------------------------------------------------------------
-- Walls with door openings
----------------------------------------------------------------------
export type Opening = { at: number, width: number, height: number? }

export type WallOptions = {
	height: number,
	thickness: number?,
	baseY: number?,
	color: Color3?,
	material: Enum.Material?,
	parent: Instance,
	openings: { Opening }?,
	lintel: boolean?, -- fill the area above openings (default true)
	name: string?,
}

-- Axis-aligned wall from (x1,z) to (x2,z) when axis == "X", or (x,z1)->(x,z2) when axis == "Z".
-- `fixed` is the constant coordinate, `from`/`to` the range along the axis.
function Builder.wall(axis: string, fixed: number, from: number, to: number, opts: WallOptions): { Part }
	local thickness = opts.thickness or 2
	local baseY = opts.baseY or 0
	local height = opts.height
	local a, b = math.min(from, to), math.max(from, to)
	local openings = table.clone(opts.openings or {})
	table.sort(openings, function(o1, o2)
		return o1.at < o2.at
	end)
	local parts = {}
	local function segment(s: number, e: number, y0: number, h: number, name: string)
		if e - s < 0.05 or h <= 0.05 then
			return
		end
		local center = (s + e) / 2
		local length = e - s
		local size, position
		if axis == "X" then
			size = Vector3.new(length, h, thickness)
			position = Vector3.new(center, y0 + h / 2, fixed)
		else
			size = Vector3.new(thickness, h, length)
			position = Vector3.new(fixed, y0 + h / 2, center)
		end
		table.insert(
			parts,
			Builder.part({
				Name = name,
				Size = size,
				Position = position,
				Color = opts.color or Color3.fromRGB(150, 150, 145),
				Material = opts.material or Enum.Material.Plaster,
				Parent = opts.parent,
			})
		)
	end
	local cursor = a
	for _, opening in openings do
		local s = opening.at - opening.width / 2
		local e = opening.at + opening.width / 2
		segment(cursor, s, baseY, height, opts.name or "Wall")
		local doorHeight = opening.height or 12
		if opts.lintel ~= false then
			segment(s, e, baseY + doorHeight, height - doorHeight, "Lintel")
		end
		cursor = e
	end
	segment(cursor, b, baseY, height, opts.name or "Wall")
	return parts
end

-- Floor slab whose TOP surface sits at y.
function Builder.floor(x1: number, z1: number, x2: number, z2: number, y: number, color: Color3, material: Enum.Material, parent: Instance, name: string?): Part
	local sx, sz = math.abs(x2 - x1), math.abs(z2 - z1)
	return Builder.part({
		Name = name or "Floor",
		Size = Vector3.new(sx, 1, sz),
		Position = Vector3.new((x1 + x2) / 2, y - 0.5, (z1 + z2) / 2),
		Color = color,
		Material = material,
		Parent = parent,
		CastShadow = false,
	})
end

-- Random helpers bound to a seed so a server builds a coherent but varied store
local rng = Random.new()
function Builder.random(): Random
	return rng
end

function Builder.pick<T>(list: { T }): T
	return list[rng:NextInteger(1, #list)]
end

return Builder
