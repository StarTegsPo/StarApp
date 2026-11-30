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

	RoomDressing.funProps(decor, H)
	return decor
end

-- Fun details that give the store character. All decoration (no collision)
-- except two small coin-op machines against the front wall; tagged
-- "FunProp" so the world tests can prove none of it blocks a route.
function RoomDressing.funProps(parent: Instance, H: number)
	local folder = Builder.folder("FunProps", parent)
	local function d(props: any): BasePart
		props.Parent = folder
		local part = Builder.decor(props)
		Builder.tag(part, "FunProp")
		return part
	end
	local function solid(props: any): BasePart
		props.Parent = folder
		local part = Builder.part(props)
		Builder.tag(part, "FunProp")
		return part
	end
	-- security cameras under the ceiling, red LED blinking
	for i, pos in { Vector3.new(-430, H - 2, -190), Vector3.new(250, H - 2, -190), Vector3.new(-430, H - 2, 320), Vector3.new(250, H - 2, 320), Vector3.new(-80, H - 2, -190), Vector3.new(-80, H - 2, 330), Vector3.new(-430, H - 2, 495), Vector3.new(250, H - 2, 495) } do
		local body = d({ Name = "SecurityCamera", Size = Vector3.new(0.9, 0.9, 1.8), CFrame = CFrame.lookAt(pos, Vector3.new(-80, 2, 150)), Color = Color3.fromRGB(225, 225, 228) })
		d({ Name = "CameraLens", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.2, 0.6, 0.6), CFrame = body.CFrame * CFrame.new(0, 0, -0.95) * CFrame.Angles(0, math.rad(90), 0), Color = Color3.fromRGB(20, 20, 25), Material = Enum.Material.Glass })
		d({ Name = "CameraLed", Size = Vector3.new(0.12, 0.12, 0.12), CFrame = body.CFrame * CFrame.new(0.3, 0.35, -0.9), Color = Color3.fromRGB(255, 40, 30), Material = Enum.Material.Neon, Tags = { "FlickerNeon" } })
		d({ Name = "CameraMount", Size = Vector3.new(0.2, 1.6, 0.2), Position = pos + Vector3.new(0, 1.1, 0), Color = Color3.fromRGB(70, 70, 75), Material = Enum.Material.Metal })
		local _ = i
	end
	-- wall clocks on the north wall, all stuck at 3:33
	for _, x in { -380, -160, 60 } do
		local face = d({ Name = "WallClock", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.3, 3, 3), CFrame = CFrame.new(x, 15, -198.7) * CFrame.Angles(0, math.rad(90), 0), Color = Color3.fromRGB(240, 238, 230) })
		d({ Name = "ClockRim", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.25, 3.3, 3.3), CFrame = CFrame.new(x, 15, -198.8) * CFrame.Angles(0, math.rad(90), 0), Color = Color3.fromRGB(30, 30, 32), Material = Enum.Material.Metal })
		d({ Name = "HourHand", Size = Vector3.new(0.12, 0.8, 0.05), CFrame = CFrame.new(x, 15, -198.5) * CFrame.Angles(0, 0, math.rad(-100)) * CFrame.new(0, 0.4, 0), Color = Color3.fromRGB(20, 20, 20) })
		d({ Name = "MinuteHand", Size = Vector3.new(0.08, 1.2, 0.05), CFrame = CFrame.new(x, 15, -198.48) * CFrame.Angles(0, 0, math.rad(-198)) * CFrame.new(0, 0.6, 0), Color = Color3.fromRGB(20, 20, 20) })
		local _ = face
	end
	-- fire extinguishers + signs
	for _, x in { -420, -250, -40, 160 } do
		d({ Name = "Extinguisher", Shape = Enum.PartType.Cylinder, Size = Vector3.new(2, 0.7, 0.7), CFrame = CFrame.new(x, 2.4, -198.5) * CFrame.Angles(0, 0, math.rad(90)), Color = Color3.fromRGB(200, 20, 25), Material = Enum.Material.SmoothPlastic })
		local sign = d({ Name = "ExtinguisherSign", Size = Vector3.new(1.4, 1.4, 0.05), Position = Vector3.new(x, 5.2, -198.9), Color = Color3.fromRGB(200, 20, 25) })
		Builder.surfaceText(sign, Enum.NormalId.Back, "FIRE", { color = Color3.new(1, 1, 1), font = Enum.Font.GothamBlack })
	end
	-- coin-op kiddie ride (a horse) + two gumball machines against the front wall
	solid({ Name = "RideBase", Size = Vector3.new(4, 1, 5), Position = Vector3.new(-200, 0.5, 494), Color = Color3.fromRGB(40, 90, 170), Material = Enum.Material.Plastic })
	d({ Name = "HorseBody", Size = Vector3.new(1.6, 1.8, 3.4), Position = Vector3.new(-200, 3, 494), Color = Color3.fromRGB(245, 235, 220), Material = Enum.Material.Plastic })
	d({ Name = "HorseNeck", Size = Vector3.new(1, 2.2, 1), CFrame = CFrame.new(-200, 4.4, 492.4) * CFrame.Angles(math.rad(-25), 0, 0), Color = Color3.fromRGB(245, 235, 220), Material = Enum.Material.Plastic })
	d({ Name = "HorseHead", Size = Vector3.new(1, 1, 1.8), Position = Vector3.new(-200, 5.4, 491.6), Color = Color3.fromRGB(245, 235, 220), Material = Enum.Material.Plastic })
	d({ Name = "HorseMane", Size = Vector3.new(0.4, 2.4, 0.6), CFrame = CFrame.new(-200, 4.8, 492.9) * CFrame.Angles(math.rad(-25), 0, 0), Color = Color3.fromRGB(150, 40, 40), Material = Enum.Material.Fabric })
	d({ Name = "Saddle", Size = Vector3.new(1.8, 0.3, 1.4), Position = Vector3.new(-200, 4, 494.4), Color = Color3.fromRGB(200, 30, 35), Material = Enum.Material.Plastic })
	for _, side in { -1, 1 } do
		for _, z in { 493, 495.3 } do
			d({ Name = "HorseLeg", Size = Vector3.new(0.4, 1.6, 0.4), Position = Vector3.new(-200 + side * 0.5, 1.6, z), Color = Color3.fromRGB(245, 235, 220), Material = Enum.Material.Plastic })
		end
	end
	local rideSign = d({ Name = "RideSign", Size = Vector3.new(3, 1.2, 0.1), Position = Vector3.new(-200, 7.5, 497), Color = Color3.fromRGB(250, 210, 40) })
	Builder.surfaceText(rideSign, Enum.NormalId.Front, "25¢ RIDE", { color = Color3.fromRGB(150, 20, 20), font = Enum.Font.GothamBlack })
	for i, x in { -186, -182 } do
		solid({ Name = "GumballStand", Size = Vector3.new(1.4, 3, 1.4), Position = Vector3.new(x, 1.5, 496), Color = if i == 1 then Color3.fromRGB(200, 30, 35) else Color3.fromRGB(40, 110, 200), Material = Enum.Material.Metal })
		d({ Name = "GumballGlobe", Shape = Enum.PartType.Ball, Size = Vector3.new(2, 2, 2), Position = Vector3.new(x, 4, 496), Color = Color3.fromRGB(230, 240, 255), Material = Enum.Material.Glass, Transparency = 0.45 })
		for k = 1, 5 do
			d({ Name = "Gumball", Shape = Enum.PartType.Ball, Size = Vector3.new(0.45, 0.45, 0.45), Position = Vector3.new(x + (k % 3 - 1) * 0.4, 3.5 + (k // 3) * 0.4, 496 + (k % 2 - 0.5) * 0.4), Color = ({ Color3.fromRGB(255, 60, 60), Color3.fromRGB(255, 220, 40), Color3.fromRGB(60, 200, 90), Color3.fromRGB(80, 140, 255), Color3.fromRGB(255, 140, 200) })[k] })
		end
	end
	-- balloons at customer service + one escaped to the ceiling
	for k, color in { Color3.fromRGB(255, 70, 70), Color3.fromRGB(255, 210, 50), Color3.fromRGB(80, 170, 255), Color3.fromRGB(120, 220, 120) } do
		local top = Vector3.new(-312 + k * 1.4, 10 + (k % 2) * 0.8, 456)
		d({ Name = "Balloon", Shape = Enum.PartType.Ball, Size = Vector3.new(1.6, 1.6, 1.6), Position = top, Color = color, Material = Enum.Material.SmoothPlastic, Reflectance = 0.1 })
		d({ Name = "BalloonString", Size = Vector3.new(0.04, top.Y - 4.3, 0.04), Position = Vector3.new(top.X, (top.Y + 4.3) / 2, 456), Color = Color3.fromRGB(240, 240, 240) })
	end
	d({ Name = "LostBalloon", Shape = Enum.PartType.Ball, Size = Vector3.new(1.6, 1.6, 1.6), Position = Vector3.new(30, H - 1.2, 120), Color = Color3.fromRGB(255, 70, 70), Material = Enum.Material.SmoothPlastic, Reflectance = 0.1 })
	d({ Name = "LostBalloonString", Size = Vector3.new(0.04, 3, 0.04), Position = Vector3.new(30, H - 3.5, 120), Color = Color3.fromRGB(240, 240, 240) })
	-- inflatable promo shark hanging above the sales floor
	local sharkCF = CFrame.new(-80, H - 5, 100) * CFrame.Angles(0, math.rad(30), 0)
	d({ Name = "SharkBody", Shape = Enum.PartType.Ball, Size = Vector3.new(4, 4, 4), CFrame = sharkCF, Color = Color3.fromRGB(90, 130, 180), Material = Enum.Material.SmoothPlastic })
	d({ Name = "SharkTail", Shape = Enum.PartType.Ball, Size = Vector3.new(2.6, 2.6, 2.6), CFrame = sharkCF * CFrame.new(0, 0, 3), Color = Color3.fromRGB(90, 130, 180) })
	d({ Name = "SharkFin", Size = Vector3.new(0.3, 2.4, 1.6), CFrame = sharkCF * CFrame.new(0, 2.4, 0.4) * CFrame.Angles(math.rad(-20), 0, 0), Color = Color3.fromRGB(90, 130, 180) })
	d({ Name = "SharkTailFin", Size = Vector3.new(0.3, 2.6, 1.2), CFrame = sharkCF * CFrame.new(0, 0, 4.6), Color = Color3.fromRGB(90, 130, 180) })
	d({ Name = "SharkBelly", Shape = Enum.PartType.Ball, Size = Vector3.new(3.4, 3, 3.4), CFrame = sharkCF * CFrame.new(0, -0.7, -0.2), Color = Color3.fromRGB(235, 235, 240) })
	for _, side in { -1, 1 } do
		d({ Name = "SharkEye", Shape = Enum.PartType.Ball, Size = Vector3.new(0.5, 0.5, 0.5), CFrame = sharkCF * CFrame.new(side * 1.5, 0.6, -1.3), Color = Color3.fromRGB(15, 15, 18) })
	end
	d({ Name = "SharkWire", Size = Vector3.new(0.05, 3, 0.05), Position = Vector3.new(-80, H - 1.5, 100), Color = Color3.fromRGB(40, 40, 40) })
	local sharkSign = d({ Name = "SharkSign", Size = Vector3.new(6, 1.4, 0.1), CFrame = sharkCF * CFrame.new(0, -3, 0), Color = Color3.fromRGB(250, 220, 60) })
	Builder.surfaceText(sharkSign, Enum.NormalId.Front, "FISH WEEK!", { color = Color3.fromRGB(30, 60, 140), font = Enum.Font.GothamBlack })
	Builder.surfaceText(sharkSign, Enum.NormalId.Back, "FISH WEEK!", { color = Color3.fromRGB(30, 60, 140), font = Enum.Font.GothamBlack })
	-- pumpkin crate by the entrance
	d({ Name = "PumpkinCrate", Size = Vector3.new(5, 1.6, 3), Position = Vector3.new(-140, 0.8, 494), Color = Color3.fromRGB(140, 100, 60), Material = Enum.Material.WoodPlanks })
	for k = 1, 6 do
		d({ Name = "Pumpkin", Shape = Enum.PartType.Ball, Size = Vector3.new(1.4, 1.4, 1.4) * (0.8 + (k % 3) * 0.15), Position = Vector3.new(-142 + (k % 3) * 1.6, 2.1 + (k // 4) * 0.8, 493.5 + (k % 2) * 1), Color = Color3.fromRGB(235, 120, 25), Material = Enum.Material.SmoothPlastic })
	end
	local pumpkinSign = d({ Name = "PumpkinSign", Size = Vector3.new(4, 1, 0.1), Position = Vector3.new(-140, 3.6, 495.6), Color = Color3.fromRGB(30, 30, 30) })
	Builder.surfaceText(pumpkinSign, Enum.NormalId.Front, "PUMPKINS 2 FOR 1", { color = Color3.fromRGB(255, 150, 40), font = Enum.Font.GothamBlack })
	-- a teddy bear someone dropped in an aisle, a stack of baskets, plants
	local bear = Vector3.new(-122, 0, 40)
	d({ Name = "TeddyBody", Shape = Enum.PartType.Ball, Size = Vector3.new(1.2, 1.2, 1.2), Position = bear + Vector3.new(0, 0.6, 0), Color = Color3.fromRGB(140, 95, 60), Material = Enum.Material.Fabric })
	d({ Name = "TeddyHead", Shape = Enum.PartType.Ball, Size = Vector3.new(0.9, 0.9, 0.9), Position = bear + Vector3.new(0, 1.5, 0.1), Color = Color3.fromRGB(140, 95, 60), Material = Enum.Material.Fabric })
	for _, side in { -1, 1 } do
		d({ Name = "TeddyEar", Shape = Enum.PartType.Ball, Size = Vector3.new(0.35, 0.35, 0.35), Position = bear + Vector3.new(side * 0.35, 1.95, 0.1), Color = Color3.fromRGB(120, 80, 50), Material = Enum.Material.Fabric })
	end
	for k = 0, 5 do
		d({ Name = "Basket", Size = Vector3.new(2.2, 0.6, 1.6), Position = Vector3.new(110, 0.3 + k * 0.35, 494), Color = Color3.fromRGB(200, 30, 35), Material = Enum.Material.Plastic })
	end
	for _, x in { -84, 84 } do
		d({ Name = "PlantPot", Shape = Enum.PartType.Cylinder, Size = Vector3.new(2, 2, 2), CFrame = CFrame.new(x, 1, 494) * CFrame.Angles(0, 0, math.rad(90)), Color = Color3.fromRGB(90, 60, 45), Material = Enum.Material.Slate })
		for k = 1, 5 do
			d({ Name = "PlantLeaf", Size = Vector3.new(0.2, 2.4, 0.9), CFrame = CFrame.new(x, 3, 494) * CFrame.Angles(math.rad(20), math.rad(k * 72), 0) * CFrame.new(0, 0.6, 0), Color = Color3.fromRGB(50, 130, 60), Material = Enum.Material.Grass })
		end
	end
	-- the store mascot: a cardboard standee of SHELBY THE SHOPPING BAG
	local standee = d({ Name = "MascotStandee", Size = Vector3.new(3.4, 6, 0.15), CFrame = CFrame.new(150, 3.2, 405) * CFrame.Angles(0, math.rad(200), 0), Color = Color3.fromRGB(240, 200, 120), Material = Enum.Material.Cardboard })
	Builder.surfaceText(standee, Enum.NormalId.Front, "( ^ ‿ ^ )\n\nHI! I'M\nSHELBY\n\nSHOP LATE,\nSHOP QUIET", { color = Color3.fromRGB(150, 40, 30), font = Enum.Font.GothamBlack })
	d({ Name = "StandeeFoot", Size = Vector3.new(0.15, 2, 1.5), CFrame = standee.CFrame * CFrame.new(0, -2.2, 0.8) * CFrame.Angles(math.rad(-30), 0, 0), Color = Color3.fromRGB(160, 120, 80), Material = Enum.Material.Cardboard })
	return folder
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
