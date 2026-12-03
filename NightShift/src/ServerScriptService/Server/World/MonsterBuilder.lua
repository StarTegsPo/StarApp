--!strict
-- MonsterBuilder: "The Stocker" (Грузчик), V12 design - NIGHT SHIFT's own
-- creature. A very tall pterosaur-like quadruped (long folded wing-arms it
-- walks on, a long segmented neck, a huge spear-shaped beak) built like a
-- heavy industrial machine: exposed hinges, hydraulic rams, cable bundles,
-- bolted armour plates, worn and oxidised. A few dark organic parts (muscle
-- between plates, a leathery membrane) keep it from reading as a plain robot.
-- One cold palette: oxidised gunmetal; the only light is a dim amber sensor
-- strip and a faint glow inside the throat.
--
-- Rig: Humanoid + Motor6D joints. Every joint pivot is built AXIS-ALIGNED
-- with the root (C0/C1 come from the pivot), so the client animator rotates
-- in one consistent frame: +X pitch = up/back, -X pitch = forward/down.
-- Physical body = the HumanoidRootPart only (pathfinding agent 4.4 wide,
-- 9 tall: fits every 10-stud doorway). Everything else is visual, massless,
-- non-colliding; the head stands ~19-20 studs above the floor and the client
-- animator lowers the neck under signs / door lintels (MonsterAnimator).
--
-- Joint names used by MonsterAnimator: Root, Waist, Neck1, Neck2, Neck3,
-- Skull, JawJoint, CrestJoint, Left/Right Shoulder, Elbow, Wrist, Finger,
-- Left/Right Hip, Knee, Ankle. Server-side names kept: "Head" (hearing and
-- sounds attach here), attachment "Voice", PointLight "MouthGlow".

local Builder = require(script.Parent.Builder)

local MonsterBuilder = {}

-- palette (one family: cold oxidised steel)
local STEEL = Color3.fromRGB(56, 61, 63)
local STEEL_DARK = Color3.fromRGB(34, 37, 40)
local STEEL_WORN = Color3.fromRGB(86, 91, 92)
local OXIDE = Color3.fromRGB(62, 72, 69)
local CABLE = Color3.fromRGB(22, 23, 25)
local FLESH = Color3.fromRGB(66, 50, 49) -- desaturated, almost grey muscle
local MEMBRANE = Color3.fromRGB(40, 34, 34)
local SENSOR = Color3.fromRGB(255, 150, 60)

-- body metrics (studs). Floor is at y = -(HIP_HEIGHT + ROOT_SIZE.Y / 2) in root space.
local HIP_HEIGHT = 4.8
local ROOT_SIZE = Vector3.new(2.6, 2.6, 2.6)
local FLOOR = -(HIP_HEIGHT + ROOT_SIZE.Y / 2)

MonsterBuilder.Metrics = {
	HipHeight = HIP_HEIGHT,
	FloorOffset = FLOOR, -- root.Y + this = floor height
	StandingHeadTop = 19.5, -- above the floor, neck fully raised
	DuckedHeadTop = 8.8, -- neck lowered all the way (door lintels are at 10)
}

type Ctx = { model: Model, root: BasePart, rootCF: CFrame }

local function part(ctx: Ctx, name: string, size: Vector3, localCF: CFrame, color: Color3, material: Enum.Material?, shape: Enum.PartType?): Part
	return Builder.part({
		Name = name,
		Shape = shape,
		Size = size,
		CFrame = ctx.rootCF * localCF,
		Color = color,
		Material = material or Enum.Material.Metal,
		Anchored = false,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		Massless = true,
		CastShadow = true,
		Parent = ctx.model,
	})
end

-- a cylinder / block running from a to b (root space)
local function segment(ctx: Ctx, name: string, a: Vector3, b: Vector3, thickness: number, color: Color3, material: Enum.Material?, round: boolean?): Part
	local mid = (a + b) / 2
	local dir = b - a
	if math.abs(dir.Unit.Y) > 0.999 then
		b += Vector3.new(0, 0, 0.001) -- lookAt can't face straight up
	end
	local cf = CFrame.lookAt(mid, b)
	if round ~= false then
		return part(ctx, name, Vector3.new(dir.Magnitude, thickness, thickness), cf * CFrame.Angles(0, math.pi / 2, 0), color, material, Enum.PartType.Cylinder)
	end
	return part(ctx, name, Vector3.new(thickness, thickness, dir.Magnitude), cf, color, material)
end

local function weld(a: BasePart, b: BasePart)
	local w = Instance.new("WeldConstraint")
	w.Part0 = a
	w.Part1 = b
	w.Parent = b
end

-- Motor6D whose pivot is an AXIS-ALIGNED frame at `pivot` (root space)
local function joint(ctx: Ctx, name: string, part0: BasePart, part1: BasePart, pivot: Vector3): Motor6D
	local pivotWorld = ctx.rootCF * CFrame.new(pivot)
	local motor = Instance.new("Motor6D")
	motor.Name = name
	motor.Part0 = part0
	motor.Part1 = part1
	motor.C0 = part0.CFrame:ToObjectSpace(pivotWorld)
	motor.C1 = part1.CFrame:ToObjectSpace(pivotWorld)
	motor.Parent = part0
	return motor
end

-- decorative detail welded to a host part
local function detail(ctx: Ctx, host: BasePart, name: string, size: Vector3, localCF: CFrame, color: Color3, material: Enum.Material?, shape: Enum.PartType?): Part
	local p = part(ctx, name, size, localCF, color, material, shape)
	weld(host, p)
	return p
end

local function detailSegment(ctx: Ctx, host: BasePart, name: string, a: Vector3, b: Vector3, thickness: number, color: Color3, material: Enum.Material?, round: boolean?): Part
	local p = segment(ctx, name, a, b, thickness, color, material, round)
	weld(host, p)
	return p
end

local function hingeCap(ctx: Ctx, host: BasePart, at: Vector3, size: number)
	detail(ctx, host, "Hinge", Vector3.one * size, CFrame.new(at), STEEL_WORN, Enum.Material.Metal, Enum.PartType.Ball)
end

-- a hydraulic ram between two hosts' points (cylinder + rod), welded to host A
local function ram(ctx: Ctx, host: BasePart, a: Vector3, b: Vector3)
	local mid = a:Lerp(b, 0.55)
	detailSegment(ctx, host, "RamBody", a, mid, 0.34, STEEL_DARK, Enum.Material.Metal)
	detailSegment(ctx, host, "RamRod", mid, b, 0.18, STEEL_WORN, Enum.Material.Metal)
end

function MonsterBuilder.build(parent: Instance, cf: CFrame): Model
	local model = Builder.model("Stocker", parent)
	local root = Builder.part({
		Name = "HumanoidRootPart",
		Size = ROOT_SIZE,
		CFrame = cf,
		Transparency = 1,
		Anchored = false,
		CanCollide = true,
		CanQuery = false,
		CastShadow = false,
		Parent = model,
	})
	root.CustomPhysicalProperties = PhysicalProperties.new(1, 0.3, 0, 1, 1)
	local ctx: Ctx = { model = model, root = root, rootCF = cf }

	------------------------------------------------------------------
	-- pelvis + hind legs
	------------------------------------------------------------------
	local pelvis = part(ctx, "Pelvis", Vector3.new(2.4, 1.8, 2.4), CFrame.new(0, 0, 1.2), STEEL, Enum.Material.Metal)
	joint(ctx, "Root", root, pelvis, Vector3.new(0, 0, 0))
	detail(ctx, pelvis, "HipPlate", Vector3.new(2.8, 0.35, 2.6), CFrame.new(0, 1.0, 1.25) * CFrame.Angles(math.rad(-8), 0, 0), OXIDE, Enum.Material.CorrodedMetal)
	-- short segmented tail stub
	detailSegment(ctx, pelvis, "Tail", Vector3.new(0, 0.2, 2.3), Vector3.new(0, -0.6, 4.3), 0.7, STEEL_DARK, Enum.Material.Metal)
	detailSegment(ctx, pelvis, "TailTip", Vector3.new(0, -0.6, 4.3), Vector3.new(0, -1.4, 5.6), 0.35, STEEL, Enum.Material.Metal)

	for _, side in { -1, 1 } do
		local prefix = if side < 0 then "Left" else "Right"
		local hip = Vector3.new(side * 1.15, -0.3, 1.3)
		local knee = Vector3.new(side * 1.25, -3.1, 0.5)
		local ankle = Vector3.new(side * 1.25, FLOOR + 0.75, 1.5)
		local thigh = segment(ctx, prefix .. "Thigh", hip, knee, 1.05, STEEL, Enum.Material.Metal)
		local shin = segment(ctx, prefix .. "Shin", knee, ankle, 0.75, STEEL_DARK, Enum.Material.Metal)
		local foot = part(ctx, prefix .. "Foot", Vector3.new(1.5, 0.5, 2.3), CFrame.new(side * 1.25, FLOOR + 0.25, 0.9), STEEL_DARK, Enum.Material.DiamondPlate)
		joint(ctx, prefix .. "Hip", pelvis, thigh, hip)
		joint(ctx, prefix .. "Knee", thigh, shin, knee)
		joint(ctx, prefix .. "Ankle", shin, foot, ankle)
		hingeCap(ctx, thigh, hip, 1.25)
		hingeCap(ctx, shin, knee, 0.95)
		hingeCap(ctx, foot, ankle, 0.7)
		-- muscle between the plates + an armour shell on the thigh
		detailSegment(ctx, thigh, "Muscle", hip:Lerp(knee, 0.15) + Vector3.new(side * 0.1, 0, 0.3), hip:Lerp(knee, 0.85) + Vector3.new(0, 0, 0.3), 0.8, FLESH, Enum.Material.SmoothPlastic)
		detailSegment(ctx, thigh, "ThighPlate", hip:Lerp(knee, 0.1) + Vector3.new(side * 0.45, 0, 0), hip:Lerp(knee, 0.8) + Vector3.new(side * 0.45, 0, 0), 0.9, OXIDE, Enum.Material.CorrodedMetal, false)
		ram(ctx, thigh, hip:Lerp(knee, 0.3) + Vector3.new(side * 0.15, 0, -0.55), knee:Lerp(ankle, 0.35) + Vector3.new(0, 0, -0.35))
		-- heavy three-toed foot with steel claws (the metallic footfall)
		for t = -1, 1 do
			detailSegment(ctx, foot, "Toe", Vector3.new(side * 1.25 + t * 0.45, FLOOR + 0.3, 0.0), Vector3.new(side * 1.25 + t * 0.6, FLOOR + 0.12, -1.0), 0.3, STEEL_WORN, Enum.Material.Metal)
		end
		detail(ctx, foot, "HeelSpur", Vector3.new(0.3, 0.3, 0.9), CFrame.new(side * 1.25, FLOOR + 0.35, 2.3) * CFrame.Angles(math.rad(25), 0, 0), STEEL_WORN, Enum.Material.Metal)
	end

	------------------------------------------------------------------
	-- torso: a tilted ribcage frame with armour, spine plates, cables
	------------------------------------------------------------------
	local torsoCF = CFrame.new(0, 1.2, -1.3) * CFrame.Angles(math.rad(26), 0, 0)
	local torso = part(ctx, "Torso", Vector3.new(2.7, 2.4, 4.6), torsoCF, STEEL_DARK, Enum.Material.Metal)
	joint(ctx, "Waist", pelvis, torso, Vector3.new(0, 0.5, 0.4))
	-- breast plate + keel (pterosaur chest) and back armour
	detail(ctx, torso, "Keel", Vector3.new(0.5, 1.6, 3.6), torsoCF * CFrame.new(0, -1.3, -0.3), OXIDE, Enum.Material.CorrodedMetal)
	detail(ctx, torso, "BackPlate", Vector3.new(3.0, 0.3, 4.0), torsoCF * CFrame.new(0, 1.3, 0.1), STEEL, Enum.Material.Metal)
	for i = 0, 3 do
		local w = Builder.wedge({ Name = "SpinePlate", Size = Vector3.new(0.3, 0.7 - i * 0.08, 0.9), CFrame = ctx.rootCF * torsoCF * CFrame.new(0, 1.75, -1.6 + i * 1.1) * CFrame.Angles(0, math.pi, 0), Color = STEEL_WORN, Material = Enum.Material.Metal, Anchored = false, Massless = true, Parent = model })
		weld(torso, w)
	end
	-- exposed ribs (struts) with muscle showing between them
	for i = 0, 3 do
		for _, side in { -1, 1 } do
			local z = -1.6 + i * 1.0
			detailSegment(ctx, torso, "Rib", (torsoCF * CFrame.new(side * 0.4, 1.1, z)).Position, (torsoCF * CFrame.new(side * 1.45, -0.9, z - 0.2)).Position, 0.22, STEEL_WORN, Enum.Material.Metal)
		end
	end
	detail(ctx, torso, "Gut", Vector3.new(2.3, 1.6, 3.4), torsoCF * CFrame.new(0, -0.4, 0.3), FLESH, Enum.Material.SmoothPlastic, Enum.PartType.Ball)
	-- cable bundle running along the spine into the neck
	for k = -1, 1, 2 do
		detailSegment(ctx, torso, "Cable", (torsoCF * CFrame.new(k * 0.6, 1.5, 2.0)).Position, (torsoCF * CFrame.new(k * 0.45, 1.6, -2.4)).Position, 0.26, CABLE, Enum.Material.Rubber)
	end
	-- the only "eye" on the body: a dim amber status strip on the back
	local status = detail(ctx, torso, "StatusStrip", Vector3.new(0.12, 0.12, 1.6), torsoCF * CFrame.new(0, 1.5, 0.6), SENSOR, Enum.Material.Neon)
	status.Transparency = 0.35

	------------------------------------------------------------------
	-- forelimbs: long folded wing-arms it walks on (knuckle pads)
	------------------------------------------------------------------
	for _, side in { -1, 1 } do
		local prefix = if side < 0 then "Left" else "Right"
		local shoulder = Vector3.new(side * 1.5, 2.15, -2.9)
		local elbow = Vector3.new(side * 1.95, -1.6, -3.7)
		local wrist = Vector3.new(side * 1.85, FLOOR + 0.9, -3.0)
		local upper = segment(ctx, prefix .. "UpperArm", shoulder, elbow, 0.95, STEEL, Enum.Material.Metal)
		local fore = segment(ctx, prefix .. "LowerArm", elbow, wrist, 0.72, STEEL_DARK, Enum.Material.Metal)
		local hand = part(ctx, prefix .. "Hand", Vector3.new(1.0, 0.8, 1.3), CFrame.new(side * 1.85, FLOOR + 0.4, -3.2), STEEL_DARK, Enum.Material.DiamondPlate)
		-- the folded wing finger: a long strut rising back along the arm
		local fingerTip = Vector3.new(side * 2.3, 3.4, -0.2)
		local finger = segment(ctx, prefix .. "WingFinger", wrist + Vector3.new(side * 0.25, 0.3, 0.1), fingerTip, 0.32, STEEL_WORN, Enum.Material.Metal)
		joint(ctx, prefix .. "Shoulder", torso, upper, shoulder)
		joint(ctx, prefix .. "Elbow", upper, fore, elbow)
		joint(ctx, prefix .. "Wrist", fore, hand, wrist)
		joint(ctx, prefix .. "Finger", hand, finger, wrist + Vector3.new(side * 0.25, 0.3, 0.1))
		hingeCap(ctx, upper, shoulder, 1.3)
		hingeCap(ctx, fore, elbow, 1.0)
		hingeCap(ctx, hand, wrist, 0.75)
		ram(ctx, upper, shoulder:Lerp(elbow, 0.25) + Vector3.new(0, 0, 0.5), elbow:Lerp(wrist, 0.3) + Vector3.new(0, 0, 0.35))
		detailSegment(ctx, upper, "Muscle", shoulder:Lerp(elbow, 0.12) + Vector3.new(0, 0, -0.3), shoulder:Lerp(elbow, 0.8) + Vector3.new(0, 0, -0.3), 0.72, FLESH, Enum.Material.SmoothPlastic)
		detailSegment(ctx, fore, "ArmCable", elbow + Vector3.new(side * 0.3, 0, 0.2), wrist + Vector3.new(side * 0.3, 0.4, 0.1), 0.18, CABLE, Enum.Material.Rubber)
		-- leathery membrane folded between forearm and wing finger
		local membraneA = (elbow + wrist) / 2
		local membrane = Builder.wedge({ Name = "Membrane", Size = Vector3.new(0.06, 5.4, 2.6), CFrame = ctx.rootCF * CFrame.lookAt(membraneA:Lerp(fingerTip, 0.45), fingerTip) * CFrame.Angles(0, if side < 0 then 0 else math.pi, 0), Color = MEMBRANE, Material = Enum.Material.Fabric, Anchored = false, Massless = true, Parent = model })
		membrane.Transparency = 0.08
		weld(finger, membrane)
		-- knuckle claws
		for c = -1, 1, 2 do
			detailSegment(ctx, hand, "Claw", Vector3.new(side * 1.85 + c * 0.3, FLOOR + 0.35, -3.75), Vector3.new(side * 1.85 + c * 0.35, FLOOR + 0.08, -4.5), 0.22, STEEL_WORN, Enum.Material.Metal)
		end
	end

	------------------------------------------------------------------
	-- neck: three armoured segments with collars and a cable loom
	------------------------------------------------------------------
	local neckBase = Vector3.new(0, 2.9, -3.6)
	local dir = Vector3.new(0, 0.86, -0.51).Unit
	local segLength = 3.1
	local n1 = neckBase + dir * segLength
	local n2 = n1 + dir * segLength
	local n3 = n2 + dir * (segLength * 0.95)
	local neckA = segment(ctx, "NeckA", neckBase, n1, 1.05, STEEL, Enum.Material.Metal)
	local neckB = segment(ctx, "NeckB", n1, n2, 0.92, STEEL, Enum.Material.Metal)
	local neckC = segment(ctx, "NeckC", n2, n3, 0.8, STEEL, Enum.Material.Metal)
	joint(ctx, "Neck1", torso, neckA, neckBase)
	joint(ctx, "Neck2", neckA, neckB, n1)
	joint(ctx, "Neck3", neckB, neckC, n2)
	for i, seg in { neckA, neckB, neckC } do
		local a = if i == 1 then neckBase elseif i == 2 then n1 else n2
		local b = if i == 1 then n1 elseif i == 2 then n2 else n3
		-- collar rings + a back plate + two cables + a flash of muscle
		for _, t in { 0.12, 0.88 } do
			detailSegment(ctx, seg, "Collar", a:Lerp(b, t) - dir * 0.12, a:Lerp(b, t) + dir * 0.12, 1.25 - i * 0.12, STEEL_WORN, Enum.Material.Metal)
		end
		detailSegment(ctx, seg, "NeckPlate", a:Lerp(b, 0.2) + Vector3.new(0, 0.35, 0.45), a:Lerp(b, 0.8) + Vector3.new(0, 0.35, 0.45), 0.45, OXIDE, Enum.Material.CorrodedMetal, false)
		for k = -1, 1, 2 do
			detailSegment(ctx, seg, "NeckCable", a + Vector3.new(k * 0.48, -0.1, -0.1), b + Vector3.new(k * 0.42, -0.1, -0.1), 0.15, CABLE, Enum.Material.Rubber)
		end
		detailSegment(ctx, seg, "Throat", a:Lerp(b, 0.25) + Vector3.new(0, -0.25, -0.3), a:Lerp(b, 0.75) + Vector3.new(0, -0.25, -0.3), 0.55, FLESH, Enum.Material.SmoothPlastic)
	end

	------------------------------------------------------------------
	-- head: long skull, spear beak, crest blade, sensor strip
	------------------------------------------------------------------
	local headCF = CFrame.new(n3 + Vector3.new(0, 0.35, -0.9)) -- level, facing forward (-Z)
	local head = part(ctx, "Head", Vector3.new(1.25, 1.35, 2.6), headCF, STEEL, Enum.Material.Metal)
	joint(ctx, "Skull", neckC, head, n3)
	-- upper beak: two tapering pieces + a ridge
	detail(ctx, head, "BeakBase", Vector3.new(0.95, 0.75, 2.4), headCF * CFrame.new(0, 0.05, -2.3), STEEL_DARK, Enum.Material.Metal)
	local beakTip = Builder.wedge({ Name = "BeakTip", Size = Vector3.new(0.7, 0.55, 2.6), CFrame = ctx.rootCF * headCF * CFrame.new(0, -0.05, -4.7) * CFrame.Angles(math.pi, math.pi, 0), Color = STEEL_WORN, Material = Enum.Material.Metal, Anchored = false, Massless = true, Parent = model })
	weld(head, beakTip)
	detail(ctx, head, "BeakRidge", Vector3.new(0.18, 0.2, 4.2), headCF * CFrame.new(0, 0.48, -2.9), OXIDE, Enum.Material.CorrodedMetal)
	-- lower beak on its own hinge (opens for the scream / attack)
	local jaw = part(ctx, "Jaw", Vector3.new(0.8, 0.45, 4.0), headCF * CFrame.new(0, -0.55, -2.6), STEEL_DARK, Enum.Material.Metal)
	joint(ctx, "JawJoint", head, jaw, (headCF * CFrame.new(0, -0.45, -0.4)).Position)
	local jawTip = Builder.wedge({ Name = "JawTip", Size = Vector3.new(0.6, 0.4, 1.6), CFrame = ctx.rootCF * headCF * CFrame.new(0, -0.62, -5.3) * CFrame.Angles(0, math.pi, 0), Color = STEEL_WORN, Material = Enum.Material.Metal, Anchored = false, Massless = true, Parent = model })
	weld(jaw, jawTip)
	-- serrated inner edge (steel teeth) and the throat glow
	for i = 0, 6 do
		for _, side in { -1, 1 } do
			local tooth = Builder.wedge({ Name = "Tooth", Size = Vector3.new(0.06, 0.22, 0.2), CFrame = ctx.rootCF * headCF * CFrame.new(side * 0.33, -0.38, -1.3 - i * 0.48) * CFrame.Angles(math.pi, 0, 0), Color = Color3.fromRGB(150, 150, 145), Material = Enum.Material.Metal, Anchored = false, Massless = true, Parent = model })
			weld(head, tooth)
		end
	end
	local throat = detail(ctx, jaw, "Mouth", Vector3.new(0.5, 0.1, 2.4), headCF * CFrame.new(0, -0.38, -1.8), Color3.fromRGB(90, 30, 18), Enum.Material.Neon)
	throat.Transparency = 0.25
	local glow = Instance.new("PointLight")
	glow.Name = "MouthGlow"
	glow.Range = 7
	glow.Brightness = 0.6
	glow.Color = SENSOR
	glow.Shadows = false
	glow.Parent = throat
	-- jaw hinge rams
	for _, side in { -1, 1 } do
		ram(ctx, head, (headCF * CFrame.new(side * 0.6, 0.3, 0.6)).Position, (headCF * CFrame.new(side * 0.5, -0.5, -1.0)).Position)
	end
	-- crest: a tall swept-back blade on its own joint (it flares when listening)
	local crest = Builder.wedge({ Name = "Crest", Size = Vector3.new(0.16, 2.6, 3.0), CFrame = ctx.rootCF * headCF * CFrame.new(0, 1.7, 1.0) * CFrame.Angles(0, math.pi, 0), Color = OXIDE, Material = Enum.Material.CorrodedMetal, Anchored = false, Massless = true, Parent = model })
	joint(ctx, "CrestJoint", head, crest, (headCF * CFrame.new(0, 0.6, 0.2)).Position)
	detail(ctx, head, "CrestBolt", Vector3.one * 0.35, headCF * CFrame.new(0, 0.7, 0.2), STEEL_WORN, Enum.Material.Metal, Enum.PartType.Ball)
	-- sensor slits instead of eyes: thin, dim amber, one each side
	for _, side in { -1, 1 } do
		local sensor = detail(ctx, head, "Sensor", Vector3.new(0.05, 0.1, 0.7), headCF * CFrame.new(side * 0.64, 0.25, -0.5), SENSOR, Enum.Material.Neon)
		sensor.Transparency = 0.2
		-- listening "ear" grilles at the back of the skull
		detail(ctx, head, "Grille", Vector3.new(0.08, 0.6, 0.6), headCF * CFrame.new(side * 0.64, -0.05, 0.6), STEEL_DARK, Enum.Material.DiamondPlate)
	end
	-- drool of black hydraulic fluid from the beak
	local drool = Instance.new("ParticleEmitter")
	drool.Name = "Drool"
	drool.Rate = 4
	drool.Lifetime = NumberRange.new(0.6, 1.1)
	drool.Speed = NumberRange.new(0.2, 0.5)
	drool.Acceleration = Vector3.new(0, -24, 0)
	drool.Size = NumberSequence.new(0.1, 0.03)
	drool.Color = ColorSequence.new(Color3.fromRGB(18, 16, 14))
	drool.LightInfluence = 1
	drool.Transparency = NumberSequence.new(0.1, 0.6)
	drool.EmissionDirection = Enum.NormalId.Bottom
	drool.Parent = jaw

	------------------------------------------------------------------
	-- Humanoid
	------------------------------------------------------------------
	local humanoid = Instance.new("Humanoid")
	humanoid.RigType = Enum.HumanoidRigType.R15
	humanoid.HipHeight = HIP_HEIGHT
	humanoid.WalkSpeed = 8
	humanoid.MaxHealth = math.huge
	humanoid.Health = math.huge
	humanoid.RequiresNeck = false
	humanoid.BreakJointsOnDeath = false
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	humanoid.AutoJumpEnabled = false
	humanoid.UseJumpPower = true
	humanoid.JumpPower = 0
	humanoid.Parent = model
	for _, state in { Enum.HumanoidStateType.Dead, Enum.HumanoidStateType.FallingDown, Enum.HumanoidStateType.Ragdoll, Enum.HumanoidStateType.Climbing, Enum.HumanoidStateType.Swimming, Enum.HumanoidStateType.Seated, Enum.HumanoidStateType.Jumping } do
		humanoid:SetStateEnabled(state, false)
	end

	-- sound emitter at the head (server sounds: steps play at the root)
	local voice = Instance.new("Attachment")
	voice.Name = "Voice"
	voice.Parent = head
	model.PrimaryPart = root
	model:SetAttribute("State", "PATROL")
	model:SetAttribute("Day", 1)
	model:SetAttribute("Design", "PteroRig")
	model:SetAttribute("StandingHeadTop", MonsterBuilder.Metrics.StandingHeadTop)
	model:SetAttribute("FloorOffset", FLOOR)
	Builder.tag(model, "Monster")
	model:PivotTo(cf)
	return model
end

return MonsterBuilder
