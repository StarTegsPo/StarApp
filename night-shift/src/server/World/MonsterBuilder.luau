--!strict
-- MonsterBuilder: builds "The Stocker" — a gaunt, eyeless, 10 stud tall
-- creature wearing the shredded apron of a former night-shift employee.
-- It is a custom Humanoid rig (Motor6D joints) so PathfindingService +
-- Humanoid:MoveTo drive it, and the client animates the joints procedurally
-- (see client/Controllers/MonsterAnimator).

local Builder = require(script.Parent.Builder)

local MonsterBuilder = {}

local SKIN = Color3.fromRGB(178, 172, 160) -- grey, sickly, slightly translucent-looking
local SKIN_DARK = Color3.fromRGB(120, 112, 104)
local MOUTH = Color3.fromRGB(70, 6, 8)
local APRON = Color3.fromRGB(28, 60, 40)

local function joint(name: string, part0: BasePart, part1: BasePart, c0: CFrame, c1: CFrame): Motor6D
	local motor = Instance.new("Motor6D")
	motor.Name = name
	motor.Part0 = part0
	motor.Part1 = part1
	motor.C0 = c0
	motor.C1 = c1
	motor.Parent = part0
	return motor
end

local function limb(model: Model, name: string, size: Vector3, color: Color3?): Part
	return Builder.part({
		Name = name,
		Size = size,
		Color = color or SKIN,
		Material = Enum.Material.Rubber, -- matte, damp skin instead of toy-like plastic
		Anchored = false,
		CanCollide = false,
		CanQuery = false,
		Massless = true,
		CastShadow = true,
		Parent = model,
	})
end

function MonsterBuilder.build(parent: Instance, cf: CFrame): Model
	local model = Builder.model("Stocker", parent)
	local hipHeight = 6.2

	local root = Builder.part({
		Name = "HumanoidRootPart",
		Size = Vector3.new(2.6, 2.6, 1.6),
		CFrame = cf,
		Transparency = 1,
		Anchored = false,
		CanCollide = true,
		CanQuery = false,
		CastShadow = false,
		Parent = model,
	})
	root.CustomPhysicalProperties = PhysicalProperties.new(1, 0.3, 0, 1, 1)

	local pelvis = limb(model, "Pelvis", Vector3.new(2.4, 1.4, 1.3), SKIN_DARK)
	local torso = limb(model, "Torso", Vector3.new(2.6, 3.6, 1.4))
	local chest = limb(model, "Chest", Vector3.new(3.4, 2.4, 1.9))
	local head = limb(model, "Head", Vector3.new(1.5, 2.2, 2.6))
	local neckPart = limb(model, "NeckSegment", Vector3.new(0.9, 1.6, 0.9), SKIN_DARK)
	local jaw = limb(model, "Jaw", Vector3.new(1.4, 0.5, 2.0), SKIN_DARK)

	joint("Root", root, pelvis, CFrame.new(0, 0, 0), CFrame.new(0, 0, 0))
	joint("Waist", pelvis, torso, CFrame.new(0, 0.6, 0) * CFrame.Angles(math.rad(-18), 0, 0), CFrame.new(0, -1.8, 0))
	joint("Spine", torso, chest, CFrame.new(0, 1.7, 0) * CFrame.Angles(math.rad(-14), 0, 0), CFrame.new(0, -1.0, 0))
	-- two-segment neck: the head can crane forward and twist independently
	joint("Neck", chest, neckPart, CFrame.new(0, 1.0, -0.6) * CFrame.Angles(math.rad(-25), 0, 0), CFrame.new(0, -0.7, 0))
	joint("Skull", neckPart, head, CFrame.new(0, 0.7, 0) * CFrame.Angles(math.rad(30), 0, 0), CFrame.new(0, -0.9, 0.5))
	-- hearing organs: big membranous "ears" that flare when it listens
	for _, side in { -1, 1 } do
		local ear = Builder.wedge({ Name = if side < 0 then "LeftEar" else "RightEar", Size = Vector3.new(0.08, 2.2, 1.6), Color = Color3.fromRGB(190, 120, 120), Anchored = false, Massless = true, Parent = model })
		ear.Material = Enum.Material.SmoothPlastic
		ear.Transparency = 0.25
		joint(if side < 0 then "LeftEarJoint" else "RightEarJoint", head, ear, CFrame.new(side * 0.8, 0.3, 0.4) * CFrame.Angles(0, side * math.rad(25), 0), CFrame.new(0, -0.6, 0.5))
	end
	-- vertebrae ridge along the hunched back
	for i = 1, 5 do
		local ridge = Builder.wedge({ Name = "Ridge", Size = Vector3.new(0.3, 0.45, 0.6), Color = SKIN_DARK, Anchored = false, Massless = true, Parent = model })
		local host = if i <= 2 then chest else torso
		joint("RidgeJoint", host, ridge, CFrame.new(0, (if i <= 2 then 0.9 - i * 0.6 else 1.6 - (i - 2) * 0.9), 0.75) * CFrame.Angles(0, math.pi, 0), CFrame.identity)
	end
	joint("JawJoint", head, jaw, CFrame.new(0, -1.1, 0.5), CFrame.new(0, 0.2, 0.8))

	-- elongated cranium: the skull stretches back like something that never stopped growing
	local cranium = limb(model, "Cranium", Vector3.new(1.3, 1.6, 2.4), SKIN_DARK)
	joint("CraniumJoint", head, cranium, CFrame.new(0, 0.6, 1.1) * CFrame.Angles(math.rad(-22), 0, 0), CFrame.identity)
	-- face: no eyes, a vertical slit of teeth, dark wet mouth
	local mouth = limb(model, "Mouth", Vector3.new(0.5, 1.6, 0.2), MOUTH)
	mouth.Material = Enum.Material.Neon
	mouth.Transparency = 0.15
	mouth.CFrame = head.CFrame
	joint("MouthJoint", head, mouth, CFrame.new(0, -0.2, -1.13), CFrame.identity)
	-- a faint red glow inside the mouth: readable in the dark (fair), never bright
	local glow = Instance.new("PointLight")
	glow.Name = "MouthGlow"
	glow.Range = 7
	glow.Brightness = 0.7
	glow.Color = Color3.fromRGB(255, 60, 50)
	glow.Shadows = false
	glow.Parent = mouth
	-- second, inner row of teeth
	for i = 1, 5 do
		local inner = Builder.wedge({ Name = "InnerTooth", Size = Vector3.new(0.04, 0.16, 0.14), Color = Color3.fromRGB(210, 200, 170), Anchored = false, Massless = true, Parent = model })
		inner.CFrame = head.CFrame * CFrame.new(0, -0.85 + i * 0.26, -1.05) * CFrame.Angles(0, math.pi, 0)
		joint("InnerToothJoint", head, inner, head.CFrame:ToObjectSpace(inner.CFrame), CFrame.identity)
	end
	for i = 1, 6 do
		for _, side in { -1, 1 } do
			local tooth = Builder.wedge({ Name = "Tooth", Size = Vector3.new(0.05, 0.22, 0.18), Color = Color3.fromRGB(235, 230, 205), Anchored = false, Massless = true, Parent = model })
			tooth.CFrame = head.CFrame * CFrame.new(side * 0.22, -0.95 + i * 0.25, -1.2) * CFrame.Angles(0, 0, side * math.rad(90))
			joint("ToothJoint", head, tooth, head.CFrame:ToObjectSpace(tooth.CFrame), CFrame.identity)
		end
	end
	-- skin folds where eyes should be
	for _, side in { -1, 1 } do
		local fold = limb(model, "Fold", Vector3.new(0.5, 0.12, 0.1), SKIN_DARK)
		joint("FoldJoint", head, fold, CFrame.new(side * 0.4, 0.55, -1.16) * CFrame.Angles(0, 0, side * math.rad(12)), CFrame.identity)
	end
	-- ribs
	for i = 1, 4 do
		local rib = limb(model, "Rib", Vector3.new(2.8, 0.14, 0.12), SKIN_DARK)
		joint("RibJoint", torso, rib, CFrame.new(0, 1.4 - i * 0.45, -0.72), CFrame.identity)
	end
	-- apron + name tag
	local apron = limb(model, "Apron", Vector3.new(2.8, 3.8, 0.15), APRON)
	apron.Material = Enum.Material.Fabric
	joint("ApronJoint", torso, apron, CFrame.new(0, -0.6, -0.78) * CFrame.Angles(math.rad(4), 0, 0), CFrame.identity)
	-- stains and torn strips hanging from the apron (they sway with the body)
	for i, data in { { -0.8, -0.9, 0.8 }, { 0.5, 0.3, 0.6 } } do
		local stain = limb(model, "Stain", Vector3.new(data[3], data[3] * 0.8, 0.02), Color3.fromRGB(60, 25, 20))
		stain.Material = Enum.Material.Fabric
		joint("StainJoint" .. i, apron, stain, CFrame.new(data[1], data[2], -0.09), CFrame.identity)
	end
	for i = -1, 1 do
		local strip = limb(model, "ApronStrip", Vector3.new(0.55, 1.6, 0.06), APRON)
		strip.Material = Enum.Material.Fabric
		joint("StripJoint", apron, strip, CFrame.new(i * 0.85, -1.9, 0) * CFrame.Angles(math.rad(4), 0, math.rad(i * 6)), CFrame.new(0, 0.8, 0))
	end
	local tag = limb(model, "NameTag", Vector3.new(0.9, 0.35, 0.05), Color3.fromRGB(220, 220, 210))
	joint("TagJoint", apron, tag, CFrame.new(0.7, 1.4, -0.1), CFrame.identity)
	Builder.surfaceText(tag, Enum.NormalId.Front, "HI! I'M HERE TO HELP", { color = Color3.fromRGB(20, 20, 20), font = Enum.Font.GothamBold, pixelsPerStud = 60, light = 1 })

	-- arms: very long, with three claw fingers
	for _, side in { -1, 1 } do
		local prefix = if side < 0 then "Left" else "Right"
		local upper = limb(model, prefix .. "UpperArm", Vector3.new(0.7, 4.2, 0.7))
		local lower = limb(model, prefix .. "LowerArm", Vector3.new(0.55, 5.0, 0.55))
		local hand = limb(model, prefix .. "Hand", Vector3.new(0.8, 0.9, 0.5), SKIN_DARK)
		joint(prefix .. "Shoulder", chest, upper, CFrame.new(side * 2.0, 0.8, 0), CFrame.new(0, 2.0, 0))
		joint(prefix .. "Elbow", upper, lower, CFrame.new(0, -2.0, 0), CFrame.new(0, 2.4, 0))
		joint(prefix .. "Wrist", lower, hand, CFrame.new(0, -2.5, 0), CFrame.new(0, 0.4, 0))
		for f = -1, 1 do
			local finger = limb(model, prefix .. "Claw", Vector3.new(0.12, 2.4, 0.12), Color3.fromRGB(45, 40, 36))
			joint(prefix .. "ClawJoint", hand, finger, CFrame.new(f * 0.28, -0.4, -0.1) * CFrame.Angles(math.rad(-15), 0, f * math.rad(8)), CFrame.new(0, 1.2, 0))
		end
	end
	-- legs: digitigrade-ish
	for _, side in { -1, 1 } do
		local prefix = if side < 0 then "Left" else "Right"
		local thigh = limb(model, prefix .. "Thigh", Vector3.new(0.9, 3.4, 0.9))
		local shin = limb(model, prefix .. "Shin", Vector3.new(0.7, 3.4, 0.7))
		local foot = limb(model, prefix .. "Foot", Vector3.new(0.9, 0.4, 1.8), SKIN_DARK)
		joint(prefix .. "Hip", pelvis, thigh, CFrame.new(side * 0.8, -0.5, 0) * CFrame.Angles(math.rad(-10), 0, 0), CFrame.new(0, 1.6, 0))
		joint(prefix .. "Knee", thigh, shin, CFrame.new(0, -1.6, 0) * CFrame.Angles(math.rad(20), 0, 0), CFrame.new(0, 1.6, 0))
		joint(prefix .. "Ankle", shin, foot, CFrame.new(0, -1.65, 0) * CFrame.Angles(math.rad(-10), 0, 0), CFrame.new(0, 0, -0.4))
	end

	-- position all limbs once (joints solve on first physics step, this avoids a pop)
	for _, d in model:GetDescendants() do
		if d:IsA("Motor6D") and d.Part0 and d.Part1 then
			d.Part1.CFrame = d.Part0.CFrame * d.C0 * d.C1:Inverse()
		end
	end

	-- Humanoid
	local humanoid = Instance.new("Humanoid")
	humanoid.RigType = Enum.HumanoidRigType.R15
	humanoid.HipHeight = hipHeight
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

	-- sound emitters
	local voice = Instance.new("Attachment")
	voice.Name = "Voice"
	voice.Parent = head
	model.PrimaryPart = root
	model:SetAttribute("State", "PATROL")
	model:SetAttribute("Day", 1)
	Builder.tag(model, "Monster")
	model:PivotTo(cf)
	return model
end

return MonsterBuilder
