--!strict
-- RoomDressing: identity details for the rooms of the store + the sources of
-- the spatial ambience (parts tagged "AmbientEmitter" with a Sound attribute,
-- played by the client's AmbienceController with a small pool of Sounds).
-- Everything here is decoration: no collision, no queries, placed against
-- walls / under the ceiling so no route, prompt or product spot is blocked.

local Builder = require(script.Parent.Builder)

local RoomDressing = {}

local function emitter(parent: Instance, position: Vector3, sound: string, range: number?)
	local p = Builder.decor({ Name = "Emitter_" .. sound, Size = Vector3.new(0.5, 0.5, 0.5), Position = position, Transparency = 1, Parent = parent })
	p:SetAttribute("Sound", sound)
	p:SetAttribute("Range", range or 60)
	Builder.tag(p, "AmbientEmitter")
	return p
end
RoomDressing.emitter = emitter

local function particles(parent: Instance, part: BasePart, props: { [string]: any })
	local e = Instance.new("ParticleEmitter")
	for k, v in props do
		(e :: any)[k] = v
	end
	e.Parent = part
	Builder.tag(e, "QualityParticles")
	return e
end

function RoomDressing.apply(root: Instance, H: number)
	local decor = Builder.folder("Dressing", root)
	local metal = Color3.fromRGB(120, 124, 128)
	local dark = Color3.fromRGB(45, 47, 52)

	------------------------------------------------------------------
	-- ELECTRICAL ROOM (x 280..380, z -200..-80): conduits, sub-panels,
	-- cable tray, warning signs, the hum of the breaker
	------------------------------------------------------------------
	for i = 0, 3 do
		Builder.decor({ Name = "Conduit", Size = Vector3.new(92, 0.35, 0.35), Position = Vector3.new(330, 13.5 + i * 0.7, -198.9), Color = if i % 2 == 0 then metal else Color3.fromRGB(70, 90, 70), Material = Enum.Material.Metal, Parent = decor })
	end
	Builder.decor({ Name = "CableTray", Size = Vector3.new(4, 0.3, 110), Position = Vector3.new(330, H - 3, -140), Color = dark, Material = Enum.Material.DiamondPlate, Parent = decor })
	for z = -190, -100, 18 do
		local panel = Builder.decor({ Name = "SubPanel", Size = Vector3.new(0.6, 4, 3), Position = Vector3.new(378.7, 5, z), Color = Color3.fromRGB(150, 155, 150), Material = Enum.Material.Metal, Parent = decor })
		Builder.decor({ Name = "PanelLed", Size = Vector3.new(0.1, 0.25, 0.25), Position = panel.Position + Vector3.new(-0.35, 1.4, 1), Color = Color3.fromRGB(255, 70, 40), Material = Enum.Material.Neon, Parent = decor, Tags = { "FlickerNeon" } })
		Builder.decor({ Name = "PanelConduit", Size = Vector3.new(0.3, H - 7, 0.3), Position = panel.Position + Vector3.new(0, (H - 7) / 2 + 2, 0), Color = metal, Material = Enum.Material.Metal, Parent = decor })
	end
	local warn = Builder.decor({ Name = "HighVoltage", Size = Vector3.new(0.1, 2.2, 3.2), Position = Vector3.new(378.85, 9, -160), Color = Color3.fromRGB(240, 200, 30), Parent = decor })
	Builder.surfaceText(warn, Enum.NormalId.Left, "DANGER\nHIGH VOLTAGE", { color = Color3.fromRGB(20, 20, 20), font = Enum.Font.GothamBlack })
	emitter(decor, Vector3.new(330, 6, -196), "ElectricHum", 45)
	emitter(decor, Vector3.new(335, 3, -150), "Machinery", 55) -- the generators

	------------------------------------------------------------------
	-- BREAK ROOM (x 280..380, z 40..180): kitchenette along the south wall
	------------------------------------------------------------------
	Builder.decor({ Name = "Counter", Size = Vector3.new(30, 3.4, 2.6), Position = Vector3.new(305, 1.7, 178.4), Color = Color3.fromRGB(205, 200, 190), Material = Enum.Material.SmoothPlastic, Parent = decor })
	Builder.decor({ Name = "CounterTop", Size = Vector3.new(30.2, 0.2, 2.8), Position = Vector3.new(305, 3.5, 178.4), Color = Color3.fromRGB(70, 70, 75), Material = Enum.Material.Granite, Parent = decor })
	Builder.decor({ Name = "Microwave", Size = Vector3.new(2.6, 1.6, 1.8), Position = Vector3.new(296, 4.4, 178.6), Color = Color3.fromRGB(230, 230, 230), Material = Enum.Material.SmoothPlastic, Parent = decor })
	Builder.decor({ Name = "MicrowaveDoor", Size = Vector3.new(1.6, 1.1, 0.05), Position = Vector3.new(295.6, 4.4, 177.68), Color = Color3.fromRGB(20, 25, 25), Material = Enum.Material.Glass, Parent = decor })
	Builder.decor({ Name = "CoffeeMaker", Size = Vector3.new(1.2, 1.8, 1.2), Position = Vector3.new(302, 4.5, 178.8), Color = Color3.fromRGB(30, 30, 32), Material = Enum.Material.SmoothPlastic, Parent = decor })
	Builder.decor({ Name = "Sink", Size = Vector3.new(4, 0.25, 2), Position = Vector3.new(312, 3.52, 178.4), Color = Color3.fromRGB(190, 195, 200), Material = Enum.Material.Metal, Parent = decor })
	local staffFridge = Builder.decor({ Name = "StaffFridge", Size = Vector3.new(4, 7.5, 3), Position = Vector3.new(325, 3.75, 178), Color = Color3.fromRGB(225, 228, 230), Material = Enum.Material.SmoothPlastic, Parent = decor })
	Builder.decor({ Name = "FridgeHandle", Size = Vector3.new(0.2, 2, 0.2), Position = staffFridge.Position + Vector3.new(1.6, 0.8, -1.6), Color = metal, Material = Enum.Material.Metal, Parent = decor })
	local poster = Builder.decor({ Name = "Poster", Size = Vector3.new(4, 5, 0.05), Position = Vector3.new(340, 9, 179.4), Color = Color3.fromRGB(235, 230, 215), Parent = decor })
	Builder.surfaceText(poster, Enum.NormalId.Front, "EMPLOYEE\nOF THE MONTH\n\n(position\nvacant)", { color = Color3.fromRGB(150, 30, 30), font = Enum.Font.SpecialElite, light = 1 })
	emitter(decor, staffFridge.Position, "FridgeHum", 28)

	------------------------------------------------------------------
	-- SERVER ROOM: fans
	------------------------------------------------------------------
	emitter(decor, Vector3.new(450, 5, 10), "ServerFans", 40)

	------------------------------------------------------------------
	-- SALES FLOOR: ceiling vent grilles with air noise, dust in the air
	------------------------------------------------------------------
	local ventIndex = 0
	for _, x in { -380, -230, -80, 70, 200 } do
		for _, z in { -120, 60, 240 } do
			ventIndex += 1
			local vent = Builder.decor({ Name = "VentGrille", Size = Vector3.new(4, 0.25, 4), Position = Vector3.new(x, H - 0.15, z), Color = Color3.fromRGB(150, 152, 155), Material = Enum.Material.DiamondPlate, Parent = decor })
			if ventIndex % 2 == 1 then -- every other vent is audible (8 of 15)
				emitter(decor, vent.Position - Vector3.new(0, 1, 0), "VentHum", 45)
			end
		end
	end
	local dust = Builder.decor({ Name = "DustVolume", Size = Vector3.new(640, 1, 500), Position = Vector3.new(-90, 9, 60), Transparency = 1, Parent = decor })
	particles(dust, dust, {
		Rate = 25,
		Lifetime = NumberRange.new(8, 14),
		Speed = NumberRange.new(0.1, 0.35),
		SpreadAngle = Vector2.new(180, 180),
		Size = NumberSequence.new(0.08, 0.12),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.4, 0.75), NumberSequenceKeypoint.new(1, 1) }),
		Color = ColorSequence.new(Color3.fromRGB(230, 225, 210)),
		LightEmission = 0.2,
		LightInfluence = 1,
	})

	------------------------------------------------------------------
	-- WAREHOUSE / BACK ROOMS: machinery, the compactor, distant clanks
	------------------------------------------------------------------
	emitter(decor, Vector3.new(460, 6, -250), "Machinery", 70) -- compactor
	emitter(decor, Vector3.new(-200, 10, -380), "WarehouseWind", 120)
	emitter(decor, Vector3.new(100, 10, -330), "WarehouseWind", 120)
	emitter(decor, Vector3.new(230, 5, -370), "ElectricHum", 30) -- ovens

	return decor
end

-- cold air: steam sliding off the freezers / fridges (one emitter each)
function RoomDressing.coldSteam(model: Model)
	local body = model:FindFirstChild("Body") or model:FindFirstChild("Top") or model.PrimaryPart
	if not body or not body:IsA("BasePart") then
		return
	end
	particles(body, body, {
		Rate = 2,
		Lifetime = NumberRange.new(3, 5),
		Speed = NumberRange.new(0.3, 0.8),
		Acceleration = Vector3.new(0, -0.6, 0),
		SpreadAngle = Vector2.new(25, 25),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2), NumberSequenceKeypoint.new(1, 3.5) }),
		Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.3, 0.85), NumberSequenceKeypoint.new(1, 1) }),
		Color = ColorSequence.new(Color3.fromRGB(210, 230, 245)),
		LightInfluence = 0.8,
	})
	emitter(model, body.Position, "FridgeHum", 30)
end

return RoomDressing
