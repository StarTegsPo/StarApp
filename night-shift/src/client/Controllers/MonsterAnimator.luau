--!strict
-- MonsterAnimator: procedural animation for The Stocker (client-side, visual only).
-- Reads the replicated "State" attribute + root velocity and poses the Motor6D
-- joints every frame:
--   PATROL/RETURN  slow lurching gait, swaying torso, head twitches
--   LISTENING      frozen, head cocked sideways, jittering, jaw ajar
--   INVESTIGATE    faster, head pushed forward
--   SEARCHING      slow, head sweeping, claws feeling the air
--   CHASE          low gallop, arms reaching forward, jaw wide
--   ATTACK         arms raise high and slam down
-- Only animates when within range of the camera (performance).

local RunService = game:GetService("RunService")

local MonsterAnimator = {}

type Rig = {
	model: Model,
	root: BasePart,
	joints: { [string]: Motor6D },
	base: { [string]: CFrame },
	phase: number,
	state: string,
	stateTime: number,
	lean: number,
	reach: number,
	jaw: number,
}

local rigs: { Rig } = {}
local rad = math.rad

local function register(model: Model)
	local root = model:WaitForChild("HumanoidRootPart", 5) :: BasePart?
	if not root then
		return
	end
	task.wait(0.2) -- let all joints replicate
	local joints: { [string]: Motor6D } = {}
	local base: { [string]: CFrame } = {}
	for _, d in model:GetDescendants() do
		if d:IsA("Motor6D") then
			-- some joint names repeat (teeth, claws) - keep the first + index others
			local key = d.Name
			if joints[key] then
				key = key .. "_" .. tostring(#d:GetFullName())
			end
			joints[key] = d
			base[key] = d.C0
		end
	end
	table.insert(rigs, {
		model = model,
		root = root,
		joints = joints,
		base = base,
		phase = 0,
		state = model:GetAttribute("State") or "PATROL",
		stateTime = os.clock(),
		lean = 0,
		reach = 0,
		jaw = 0,
	})
end

local function pose(rig: Rig, name: string, cf: CFrame)
	local joint = rig.joints[name]
	local base = rig.base[name]
	if joint and base then
		joint.C0 = base * cf
	end
end

local function animate(rig: Rig, dt: number)
	local state = rig.model:GetAttribute("State") or "PATROL"
	if state ~= rig.state then
		rig.state = state
		rig.stateTime = os.clock()
	end
	local t = os.clock()
	local since = t - rig.stateTime
	local v = rig.root.AssemblyLinearVelocity
	local speed = Vector3.new(v.X, 0, v.Z).Magnitude
	local moving = math.clamp(speed / 10, 0, 1.6)
	local stride = if state == "CHASE" then 0.42 else 0.55
	rig.phase += dt * speed * stride
	local p = rig.phase
	local swing = math.sin(p)
	local swing2 = math.sin(p + math.pi)

	-- targets per state
	local targetLean, targetReach, targetJaw = 0, 0, 0.05
	if state == "CHASE" then
		targetLean, targetReach, targetJaw = 1, 1, 0.8
	elseif state == "INVESTIGATE" then
		targetLean, targetReach, targetJaw = 0.45, 0.25, 0.2
	elseif state == "SEARCHING" then
		targetLean, targetReach, targetJaw = 0.2, 0.55, 0.25
	elseif state == "LISTENING" then
		targetLean, targetReach, targetJaw = -0.15, 0.1, 0.35
	elseif state == "ATTACK" then
		targetLean, targetReach, targetJaw = 0.7, 0, 1
	end
	local k = math.clamp(dt * 6, 0, 1)
	rig.lean += (targetLean - rig.lean) * k
	rig.reach += (targetReach - rig.reach) * k
	rig.jaw += (targetJaw - rig.jaw) * k

	-- spine / torso
	local sway = math.sin(p * 0.5) * 0.12 * moving
	pose(rig, "Waist", CFrame.Angles(rad(-12) * rig.lean, 0, sway))
	pose(rig, "Spine", CFrame.Angles(rad(-14) * rig.lean + math.sin(p * 2) * 0.04 * moving, sway * 0.5, 0))

	-- head
	local headPitch, headYaw, headRoll = 0, 0, 0
	if state == "LISTENING" then
		headRoll = rad(32) + math.noise(t * 3, 0.5) * 0.35
		headYaw = math.noise(t * 1.5, 1.5) * 0.6
		headPitch = math.noise(t * 8, 2.5) * 0.08 -- jitter
	elseif state == "SEARCHING" then
		headYaw = math.sin(t * 1.6) * 0.9
		headRoll = math.sin(t * 0.8) * 0.3
	else
		-- random twitches
		local twitch = math.noise(t * 2.3, 9.1)
		headRoll = if math.abs(twitch) > 0.35 then twitch * 0.9 else twitch * 0.15
		headPitch = rad(18) * rig.lean
	end
	pose(rig, "Neck", CFrame.Angles(headPitch, headYaw, headRoll))
	pose(rig, "JawJoint", CFrame.Angles(rad(35) * rig.jaw + math.sin(t * 20) * 0.04 * rig.jaw, 0, 0))

	-- arms
	local armSwing = 0.5 * moving * (1 - rig.reach * 0.6)
	local reachPitch = rad(-75) * rig.reach
	local attackPitch = 0
	if state == "ATTACK" then
		-- windup (raise) then slam
		if since < 0.45 then
			attackPitch = rad(-160) * (since / 0.45)
		elseif since < 0.65 then
			attackPitch = rad(-160) + rad(200) * ((since - 0.45) / 0.2)
		else
			attackPitch = rad(40)
		end
	end
	for _, side in { -1, 1 } do
		local prefix = if side < 0 then "Left" else "Right"
		local s = if side < 0 then swing else swing2
		local feel = if state == "SEARCHING" then math.sin(t * 3 + side) * 0.35 else 0
		pose(rig, prefix .. "Shoulder", CFrame.Angles(s * armSwing + reachPitch + attackPitch + feel, 0, side * (rad(8) + rig.reach * rad(10))))
		pose(rig, prefix .. "Elbow", CFrame.Angles(rad(-25) - rig.reach * rad(20) - math.max(0, -s) * 0.4 * moving, 0, 0))
		pose(rig, prefix .. "Wrist", CFrame.Angles(math.sin(t * 6 + side) * 0.12, 0, 0))
	end

	-- legs
	local legSwing = (if state == "CHASE" then 0.85 else 0.55) * math.clamp(moving, 0, 1.2)
	for _, side in { -1, 1 } do
		local prefix = if side < 0 then "Left" else "Right"
		local s = if side < 0 then swing2 else swing
		pose(rig, prefix .. "Hip", CFrame.Angles(s * legSwing - rig.lean * rad(15), 0, 0))
		pose(rig, prefix .. "Knee", CFrame.Angles(math.max(0, -math.cos(p + (if side < 0 then math.pi else 0))) * legSwing * 1.2 + rig.lean * rad(10), 0, 0))
		pose(rig, prefix .. "Ankle", CFrame.Angles(-s * legSwing * 0.4, 0, 0))
	end
end

function MonsterAnimator:Init() end

function MonsterAnimator:Start()
	task.spawn(function()
		local folder = workspace:WaitForChild("Monster", 60)
		if not folder then
			return
		end
		local function onChild(child: Instance)
			if child:IsA("Model") then
				task.spawn(register, child)
			end
		end
		folder.ChildAdded:Connect(onChild)
		for _, child in folder:GetChildren() do
			onChild(child)
		end
	end)
	RunService.PreSimulation:Connect(function(dt)
		local camera = workspace.CurrentCamera
		for i = #rigs, 1, -1 do
			local rig = rigs[i]
			if not rig.model.Parent or not rig.root.Parent then
				table.remove(rigs, i)
			elseif camera and (rig.root.Position - camera.CFrame.Position).Magnitude < 260 then
				animate(rig, dt)
			end
		end
	end)
end

return MonsterAnimator
