--!strict
-- MonsterAnimator: procedural animation for The Stocker (client-side, visual only).
-- Reads the replicated "State" + "FocusPoint" attributes and root velocity and
-- poses the Motor6D joints every frame. Every pose blends smoothly into the next.
--
--   IDLE        slow heavy breathing, ears relaxed, occasional sniff
--   PATROL      lurching gait synced to speed, swaying spine, head twitches
--   LISTENING   frozen mid-step, head cocked toward the sound, ears flared, jaw ajar
--   INVESTIGATE fast stalking walk, neck craned forward toward the sound
--   SEARCHING   slow, head sweeping, claws feeling the air
--   CHASE       low gallop, arms reaching forward, jaw wide
--   ATTACK      rears up, arms raise high and slam down
--   RECOVER     hunched, shaking the head, breathing hard
--   RETURN      calm walk, ears folding back
--   SUSPICIOUS  low, neck stretched toward a faint sound, ears wide
--   (CHASE start) DETECT: rears up, arms spread, jaw wide - the scream
--   + leaning into turns and a lurch when it stops suddenly
-- With ids in MonsterConfig.Animations the real AnimationTracks are played
-- instead (cross-faded per state, speed-matched).
-- The head tracks FocusPoint (the position of the sound it heard - never a player).

local RunService = game:GetService("RunService")
local MonsterConfig = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared").Config.MonsterConfig)

local MonsterAnimator = {}

type Pose = { lean: number, reach: number, jaw: number, ears: number, crane: number, breath: number }
type Rig = {
	model: Model,
	root: BasePart,
	joints: { [string]: Motor6D },
	base: { [string]: CFrame },
	phase: number,
	state: string,
	stateTime: number,
	pose: Pose,
	headYaw: number,
	glow: PointLight?,
	yaw: number, -- for turn leaning
	turnLean: number,
	prevSpeed: number,
	stopLurch: number,
	tracks: { [string]: AnimationTrack }?, -- real animations, when configured
	playing: string?,
}

local rigs: { Rig } = {}
local rad = math.rad

-- target blend values per state
local TARGETS: { [string]: Pose } = {
	IDLE = { lean = 0.1, reach = 0, jaw = 0.1, ears = 0.2, crane = 0, breath = 1 },
	PATROL = { lean = 0.15, reach = 0.05, jaw = 0.05, ears = 0.3, crane = 0.1, breath = 0.4 },
	LISTENING = { lean = -0.1, reach = 0.15, jaw = 0.35, ears = 1, crane = 0.5, breath = 0.1 },
	INVESTIGATE = { lean = 0.45, reach = 0.25, jaw = 0.2, ears = 0.8, crane = 0.8, breath = 0.3 },
	SEARCHING = { lean = 0.25, reach = 0.55, jaw = 0.25, ears = 0.9, crane = 0.4, breath = 0.3 },
	CHASE = { lean = 1, reach = 1, jaw = 0.85, ears = 0.1, crane = 0.6, breath = 0.2 },
	ATTACK = { lean = 0.7, reach = 0, jaw = 1, ears = 0, crane = 0.3, breath = 0 },
	RECOVER = { lean = 0.55, reach = 0, jaw = 0.4, ears = 0.4, crane = -0.2, breath = 1 },
	RETURN = { lean = 0.1, reach = 0, jaw = 0.05, ears = 0.15, crane = 0, breath = 0.5 },
	LOSING_TARGET = { lean = 0.3, reach = 0.4, jaw = 0.3, ears = 1, crane = 0.7, breath = 0.6 },
	SUSPICIOUS = { lean = 0.35, reach = 0.2, jaw = 0.2, ears = 1, crane = 0.9, breath = 0.2 },
	GRAB = { lean = 0.8, reach = 1.2, jaw = 1, ears = 0, crane = 0.9, breath = 0 },
}

local function register(model: Model)
	local root = model:WaitForChild("HumanoidRootPart", 5) :: BasePart?
	if not root then
		return
	end
	task.wait(0.2) -- let all joints replicate
	local joints: { [string]: Motor6D } = {}
	local base: { [string]: CFrame } = {}
	for _, d in model:GetDescendants() do
		if d:IsA("Motor6D") and not joints[d.Name] then
			joints[d.Name] = d
			base[d.Name] = d.C0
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
		pose = table.clone(TARGETS.PATROL),
		headYaw = 0,
		glow = model:FindFirstChild("MouthGlow", true) :: PointLight?,
		yaw = 0,
		turnLean = 0,
		prevSpeed = 0,
		stopLurch = 0,
		tracks = nil,
		playing = nil,
	})
	-- real animations (MonsterConfig.Animations) take over from the
	-- procedural poses as soon as at least one id is configured
	local configured = false
	for _, id in MonsterConfig.Animations do
		if id ~= "" then
			configured = true
		end
	end
	if configured then
		local humanoid = model:FindFirstChildOfClass("Humanoid")
		local animator = humanoid and (humanoid:FindFirstChildOfClass("Animator") or Instance.new("Animator", humanoid))
		if animator then
			local tracks = {}
			for slot, id in MonsterConfig.Animations do
				if id ~= "" then
					local animation = Instance.new("Animation")
					animation.AnimationId = id
					local ok, track = pcall(function()
						return (animator :: Animator):LoadAnimation(animation)
					end)
					if ok and track then
						track.Looped = slot ~= "Attack" and slot ~= "Detect" and slot ~= "Stop" and slot ~= "Turn"
						tracks[slot] = track
					else
						warn("[MonsterAnimator] could not load animation " .. slot .. " (" .. id .. ")")
					end
				end
			end
			rigs[#rigs].tracks = tracks
		end
	end
end

local function pose(rig: Rig, name: string, cf: CFrame)
	local joint = rig.joints[name]
	local base = rig.base[name]
	if joint and base then
		joint.C0 = base * cf
	end
end

-- real AnimationTracks: cross-fade to the slot of the current state
local function animateTracks(rig: Rig, state: string)
	local tracks = rig.tracks :: { [string]: AnimationTrack }
	local slot = MonsterConfig.AnimationForState[state] or "Walk"
	if not tracks[slot] then
		slot = "Walk"
	end
	if rig.playing ~= slot then
		if rig.playing and tracks[rig.playing] then
			tracks[rig.playing]:Stop(0.3)
		end
		if tracks[slot] then
			tracks[slot]:Play(0.3)
		end
		rig.playing = slot
	end
	-- walk / run tracks follow the real speed so feet don't skate
	local v = rig.root.AssemblyLinearVelocity
	local speed = Vector3.new(v.X, 0, v.Z).Magnitude
	local track = tracks[slot]
	if track and (slot == "Walk" or slot == "FastWalk" or slot == "Run") then
		track:AdjustSpeed(math.clamp(speed / (if slot == "Run" then 20 else 12), 0.4, 1.6))
	end
end

local function animate(rig: Rig, dt: number)
	local state = rig.model:GetAttribute("State") or "PATROL"
	if rig.tracks and next(rig.tracks) ~= nil then
		if state ~= rig.state then
			rig.state = state
			rig.stateTime = os.clock()
		end
		animateTracks(rig, state)
		local signal = MonsterConfig.Signals[state]
		if signal and rig.glow then
			rig.glow.Brightness += (signal.glow - rig.glow.Brightness) * math.clamp(dt * 4, 0, 1)
		end
		return
	end
	if state ~= rig.state then
		rig.state = state
		rig.stateTime = os.clock()
	end
	local t = os.clock()
	-- state-bound moments (attack swing, grab) use the SERVER clock so every
	-- client shows the swing at the same time; fallback: local state change
	local serverStart = rig.model:GetAttribute("StateStarted")
	local since = if typeof(serverStart) == "number" then math.max(0, workspace:GetServerTimeNow() - serverStart) else t - rig.stateTime
	local v = rig.root.AssemblyLinearVelocity
	local speed = Vector3.new(v.X, 0, v.Z).Magnitude
	local moving = math.clamp(speed / 10, 0, 1.6)
	local stride = if state == "CHASE" then MonsterConfig.Gait.chaseStride else MonsterConfig.Gait.walkStride
	rig.phase += dt * speed * stride
	local p = rig.phase
	local swing = math.sin(p)
	local swing2 = math.sin(p + math.pi)

	-- warning signal: the mouth glow brightens / reddens with the threat level
	local signal = MonsterConfig.Signals[state]
	local glow = rig.glow
	if signal and glow then
		local a = math.clamp(dt * 4, 0, 1)
		glow.Brightness += (signal.glow - glow.Brightness) * a
		glow.Color = glow.Color:Lerp(signal.color, a)
	end

	-- blend toward the state's target pose
	local target = TARGETS[state] or TARGETS.PATROL
	local k = math.clamp(dt * 5, 0, 1)
	local pz = rig.pose
	for key, value in target do
		(pz :: any)[key] += (value - (pz :: any)[key]) * k
	end

	-- turning: the body leans into the turn; stopping: a lurch forward
	local _, yaw, _ = rig.root.CFrame:ToOrientation()
	local yawRate = math.atan2(math.sin(yaw - rig.yaw), math.cos(yaw - rig.yaw)) / math.max(dt, 1 / 240)
	rig.yaw = yaw
	rig.turnLean += (math.clamp(yawRate * 0.06, -0.35, 0.35) - rig.turnLean) * math.clamp(dt * 6, 0, 1)
	if rig.prevSpeed - speed > 6 then
		rig.stopLurch = 1
	end
	rig.prevSpeed = speed
	rig.stopLurch = math.max(0, rig.stopLurch - dt * 2.5)
	-- DETECT: the first moment of a chase - it rears up and screams
	local detect = if state == "CHASE" and since < 0.7 then math.sin(math.clamp(since / 0.7, 0, 1) * math.pi) else 0

	-- breathing: chest expands, shoulders rise
	local breathRate = if state == "RECOVER" then 3.2 else 1.3
	local breath = math.sin(t * breathRate) * 0.06 * pz.breath

	-- whole body: drops onto each footfall and rises between them; the
	-- dragging right leg makes every second step heavier (lurching rhythm)
	local limp = MonsterConfig.Gait.limp * (if state == "CHASE" then 0.4 else 1)
	local footfall = math.abs(math.sin(p))
	local heavySide = if math.sin(p) > 0 then 1 else 1 - limp
	local bob = (footfall * 0.45 - 0.22) * math.clamp(moving, 0, 1.2) * heavySide
	local hipSway = math.sin(p) * rad(6) * math.clamp(moving, 0, 1)
	pose(rig, "Root", CFrame.new(0, bob, 0) * CFrame.Angles(0, hipSway * 0.5, hipSway + math.sin(p) * limp * rad(5) * math.clamp(moving, 0, 1)))

	-- spine / torso
	local sway = math.sin(p * 0.5) * 0.12 * moving
	local rear = if state == "ATTACK" and since < 0.45 then -rad(25) * (since / 0.45) elseif state == "ATTACK" and since < 0.7 then -rad(25) + rad(45) * ((since - 0.45) / 0.25) else 0
	pose(rig, "Waist", CFrame.Angles(rad(-12) * pz.lean + rear + rad(18) * detect - rad(10) * rig.stopLurch, 0, sway - rig.turnLean))
	pose(rig, "Spine", CFrame.Angles(rad(-14) * pz.lean + breath + math.sin(p * 2) * 0.04 * moving, sway * 0.5, 0))

	-- head: track the focus point (the SOUND it heard), plus state flavour
	local focus = rig.model:GetAttribute("FocusPoint")
	local desiredYaw = 0
	if typeof(focus) == "Vector3" and (state == "LISTENING" or state == "INVESTIGATE" or state == "SEARCHING" or state == "CHASE" or state == "IDLE") then
		local localDir = rig.root.CFrame:PointToObjectSpace(focus)
		desiredYaw = math.clamp(math.atan2(-localDir.X, -localDir.Z), -1.1, 1.1)
	end
	-- the head turns FIRST, the body follows: look into the turn
	desiredYaw = math.clamp(desiredYaw + math.clamp(yawRate * 0.25, -0.6, 0.6), -1.2, 1.2)
	rig.headYaw += (desiredYaw - rig.headYaw) * math.clamp(dt * 3, 0, 1)
	local headPitch, headYaw, headRoll = 0, rig.headYaw, 0
	if state == "LISTENING" then
		headRoll = rad(30) + math.noise(t * 3, 0.5) * 0.3
		headPitch = math.noise(t * 8, 2.5) * 0.08 -- jitter
	elseif state == "SEARCHING" then
		headYaw += math.sin(t * 1.6) * 0.7
		headRoll = math.sin(t * 0.8) * 0.3
	elseif state == "RECOVER" then
		headYaw += math.sin(t * 14) * 0.35 * math.max(0, 1 - since) -- violent head shake
		headPitch = rad(20)
	elseif state == "IDLE" then
		-- sniff: short upward jerks
		local sniff = math.max(0, math.sin(t * 2.2)) ^ 8
		headPitch = -sniff * 0.25
		headRoll = math.noise(t * 0.7, 4) * 0.25
	else
		local twitch = math.noise(t * 2.3, 9.1)
		headRoll = if math.abs(twitch) > 0.35 then twitch * 0.9 else twitch * 0.15
		headPitch = rad(18) * pz.lean
	end
	pose(rig, "Neck", CFrame.Angles(rad(-20) * pz.crane, headYaw * 0.4, 0))
	pose(rig, "Skull", CFrame.Angles(headPitch + rad(15) * pz.crane - rad(35) * detect, headYaw * 0.6, headRoll))
	pose(rig, "JawJoint", CFrame.Angles(rad(35) * math.max(pz.jaw, detect) + math.sin(t * 20) * 0.04 * pz.jaw, 0, 0))
	-- ears flare open when it focuses on sounds, fold back when it runs
	local flutter = math.sin(t * 11) * 0.06 * pz.ears
	pose(rig, "LeftEarJoint", CFrame.Angles(0, -rad(55) * pz.ears - flutter, 0))
	pose(rig, "RightEarJoint", CFrame.Angles(0, rad(55) * pz.ears + flutter, 0))

	-- arms
	local armSwing = 0.5 * moving * (1 - pz.reach * 0.6)
	local reachPitch = rad(-75) * pz.reach
	local attackPitch = 0
	if state == "ATTACK" then
		if since < 0.45 then
			attackPitch = rad(-160) * (since / 0.45)
		elseif since < 0.65 then
			attackPitch = rad(-160) + rad(200) * ((since - 0.45) / 0.2)
		else
			attackPitch = rad(40)
		end
	end
	local dangle = if state == "IDLE" or state == "RECOVER" then math.sin(t * 1.3) * 0.08 else 0
	for _, side in { -1, 1 } do
		local prefix = if side < 0 then "Left" else "Right"
		local s = if side < 0 then swing else swing2
		local feel = if state == "SEARCHING" then math.sin(t * 3 + side) * 0.35 else 0
		pose(rig, prefix .. "Shoulder", CFrame.Angles(s * armSwing + reachPitch + attackPitch + feel + dangle - rad(40) * detect, 0, side * (rad(8) + pz.reach * rad(10) + breath + rad(35) * detect)))
		pose(rig, prefix .. "Elbow", CFrame.Angles(rad(-25) - pz.reach * rad(20) - math.max(0, -s) * 0.4 * moving, 0, 0))
		pose(rig, prefix .. "Wrist", CFrame.Angles(math.sin(t * 6 + side) * 0.12, 0, 0))
	end

	-- legs: gait amplitude follows real speed so feet don't skate
	local legSwing = (if state == "CHASE" then 0.85 else 0.55) * math.clamp(moving, 0, 1.2)
	local crouch = if state == "LISTENING" or state == "RECOVER" then rad(12) else 0
	for _, side in { -1, 1 } do
		local prefix = if side < 0 then "Left" else "Right"
		local s = if side < 0 then swing2 else swing
		local legAmp = if side > 0 then 1 - limp * 0.5 else 1 -- the dragging leg swings less
		pose(rig, prefix .. "Hip", CFrame.Angles(s * legSwing * legAmp - pz.lean * rad(15) - crouch, 0, if side > 0 then rad(4) * limp else 0))
		pose(rig, prefix .. "Knee", CFrame.Angles(math.max(0, -math.cos(p + (if side < 0 then math.pi else 0))) * legSwing * 1.2 + pz.lean * rad(10) + crouch * 1.6, 0, 0))
		pose(rig, prefix .. "Ankle", CFrame.Angles(-s * legSwing * 0.4 - crouch * 0.6, 0, 0))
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
